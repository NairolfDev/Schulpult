import Foundation
import XCTest
@testable import SchulpultContract

final class CalendarSyncTests: XCTestCase {
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Vienna")!; return c }
    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: day / 10000, month: day / 100 % 100, day: day % 100, hour: hour, minute: minute))!
    }
    private func lesson(_ id: Int, _ day: Int, _ start: Int, _ end: Int, _ subject: String, code: String? = nil) -> SchoolLesson {
        SchoolLesson(id: id, date: day, startTime: start, endTime: end, subject: subject, room: "R1", teacher: "XY", code: code)
    }

    func testDesiredEntriesFromAllSources() {
        let now = date(20261214, 7)
        let lessons = [lesson(1, 20261214, 800, 850, "DBI"), lesson(2, 20261215, 800, 850, "DBI", code: "cancelled"),
                       lesson(3, 20261216, 800, 850, "AM", code: "irregular"), lesson(4, 20261217, 1000, 1050, "AM")]
        let exam = UntisModuleItem(id: "5-0", title: "SA", date: 20261218, details: [], subject: "DBI", startTime: 0, rawID: 5, name: "Schularbeit", examType: "SA")
        let timed = UntisModuleItem(id: "6-0", title: "Test", date: 20261219, details: ["geheim"], subject: "AM", startTime: 900, rawID: 6, endTime: 950, name: "Test", mark: "1")
        let homework = UntisModuleItem(id: "7-0", title: "DBI", date: 20261220, details: ["Übung 1\nzweite Zeile"], subject: "DBI", startTime: 0, rawID: 7)
        let deadline = EduvidualDeadline(id: 9, course: "SJ 26/27 5B DBI", name: "Abgabe 1", due: date(20261221, 23, 59), cutoff: nil)
        let old = UntisModuleItem(id: "8-0", title: "Alt", date: 20261201, details: [], subject: "X", startTime: 0, rawID: 8)
        let entries = CalendarSync.desired(now: now, german: true, lessons: lessons, exams: [exam, timed, old], homework: [homework], deadlines: [deadline],
                                           subjectNames: ["DBI": "Datenbanken"], calendar: calendar)
        let byKey = Dictionary(uniqueKeysWithValues: entries.map { ($0.key, $0) })
        XCTAssertEqual(byKey["untis-cancel-20261215-800-DBI"]?.title, "Entfall: Datenbanken")
        XCTAssertEqual(byKey["untis-cancel-20261215-800-DBI"]?.location, "R1")
        XCTAssertEqual(byKey["untis-subst-20261216-800-AM"]?.title, "Änderung: AM")
        XCTAssertEqual(byKey["untis-late-20261217"]?.title, "Später Schule")
        XCTAssertEqual(byKey["untis-late-20261217"]?.start, date(20261217, 8))
        XCTAssertEqual(byKey["untis-late-20261217"]?.end, date(20261217, 10))
        XCTAssertEqual(byKey["untis-late-20261217"]?.alarmMinutes, 60)
        XCTAssertNil(byKey["untis-late-20261215"], "ein Tag ohne gehaltene Stunde ist frei, nicht später")
        XCTAssertEqual(byKey["untis-exam-5-20261218"]?.title, "SA: Schularbeit")
        XCTAssertEqual(byKey["untis-exam-5-20261218"]?.allDay, true)
        XCTAssertEqual(byKey["untis-exam-6-20261219"]?.allDay, false)
        XCTAssertEqual(byKey["untis-exam-6-20261219"]?.end, date(20261219, 9, 50))
        XCTAssertFalse(entries.contains { $0.details.contains("geheim") || $0.details.contains("Note") }, "keine Noten im Kalender")
        XCTAssertEqual(byKey["untis-hw-7"]?.title, "Abgabe: Datenbanken – Übung 1")
        XCTAssertEqual(byKey["edu-9"]?.title, "Abgabe: Abgabe 1")
        XCTAssertNil(byKey["untis-exam-8-20261201"])
    }

    private func entry(_ key: String, _ title: String = "T", day: Int = 20261220) -> CalendarEntry {
        CalendarEntry(key: key, title: title, start: date(day, 8), end: date(day, 9))
    }

    func testSyncCreatesUpdatesAndSkipsUnchanged() async {
        let now = date(20261214)
        var calls: [(String, String?)] = []
        let upsert: (CalendarEntry, String?) async throws -> String? = { entry, id in calls.append((entry.title, id)); return id ?? "id-\(entry.key)" }
        let first = await CalendarSync.sync(desired: [entry("edu-1")], tracked: [:], now: now, german: true, upsert: upsert)
        XCTAssertEqual(first["edu-1"]?.id, "id-edu-1")
        _ = await CalendarSync.sync(desired: [entry("edu-1")], tracked: first, now: now, german: true, upsert: upsert)
        XCTAssertEqual(calls.count, 1, "unverändert wird nicht neu geschrieben")
        let changed = await CalendarSync.sync(desired: [entry("edu-1", "Neu")], tracked: first, now: now, german: true, upsert: upsert)
        XCTAssertEqual(calls.last?.0, "Neu")
        XCTAssertEqual(calls.last?.1, "id-edu-1")
        XCTAssertEqual(changed["edu-1"]?.entry.title, "Neu")
    }

    func testUserDeletedEntryStaysDeletedAndFailureRetries() async {
        let now = date(20261214)
        let gone = TrackedCalendarEntry(id: nil, hash: "x", entry: entry("edu-1"))
        var created = 0
        let next = await CalendarSync.sync(desired: [entry("edu-1", "Anders"), entry("edu-2")], tracked: ["edu-1": gone], now: now, german: true) { entry, id in
            if entry.key == "edu-2" { throw NSError(domain: "x", code: 1) }
            created += 1; return "n"
        }
        XCTAssertEqual(created, 0)
        XCTAssertNil(next["edu-1"]?.id)
        XCTAssertNil(next["edu-2"], "fehlgeschlagen und nie geschrieben: beim nächsten Mal erneut")
    }

    /// Fristen kommen seit 5.1 mit der Kennung des Termins statt der Aufgabe: nichts doppelt, nichts „abgesagt“.
    func testDeadlineWithNewIdKeepsItsCalendarEntry() async {
        let old = entry("edu-9", "Abgabe: Aufsatz"), deleted = entry("edu-8", "Abgabe: Weg")
        let tracked = ["edu-9": TrackedCalendarEntry(id: "k1", hash: old.hash, entry: old), "edu-8": TrackedCalendarEntry(id: nil, hash: deleted.hash, entry: deleted)]
        var written: [String] = []
        let next = await CalendarSync.sync(desired: [entry("edu-512", "Abgabe: Aufsatz"), entry("edu-513", "Abgabe: Weg")], tracked: tracked, now: date(20261214), german: true) { entry, id in
            written.append(entry.title); return id
        }
        XCTAssertEqual(written, [])
        XCTAssertEqual(Set(next.keys), ["edu-512", "edu-513"])
        XCTAssertEqual(next["edu-512"]?.id, "k1")
        XCTAssertNil(next["edu-513"]?.id)
    }

    func testWithdrawnEntriesBecomeCancelledOnlyForKnownSources() async {
        let now = date(20261214)
        let exam = entry("untis-exam-1-20261220", "Prüfung")
        let hw = entry("untis-hw-2", "Abgabe")
        let late = entry("untis-late-20261220", "Später")
        let edu = entry("edu-3", "Frist")
        let past = entry("untis-hw-4", "Alt", day: 20261201)
        let tracked = Dictionary(uniqueKeysWithValues: [exam, hw, late, edu, past].map { ($0.key, TrackedCalendarEntry(id: "id-\($0.key)", hash: $0.hash, entry: $0)) })
        var written: [String] = []
        let upsert: (CalendarEntry, String?) async throws -> String? = { entry, id in written.append(entry.title); return id }
        // Nur WebUntis lieferte etwas (ein anderer Eintrag), Eduvidual nicht; Tag 20261220 ist nicht im Stundenplan.
        let next = await CalendarSync.sync(desired: [entry("untis-exam-9-20261221")], tracked: tracked, now: now, german: false, lessonDays: [], upsert: upsert)
        XCTAssertEqual(Set(written), ["T", "Cancelled: Prüfung", "Cancelled: Abgabe"])
        XCTAssertEqual(next["untis-exam-1-20261220"]?.cancelled, true)
        XCTAssertEqual(next["untis-hw-2"]?.cancelled, true)
        XCTAssertEqual(next["untis-late-20261220"]?.cancelled, false, "Tag nicht abgedeckt")
        XCTAssertEqual(next["edu-3"]?.cancelled, false, "Quelle lieferte nichts")
        XCTAssertNil(next["untis-hw-4"], "Vergangenes wird nicht mehr verfolgt")
        let again = await CalendarSync.sync(desired: [entry("untis-exam-9-20261221")], tracked: next, now: now, german: false, lessonDays: [20261220], upsert: upsert)
        XCTAssertEqual(again["untis-late-20261220"]?.cancelled, true)
        XCTAssertEqual(written.filter { $0 == "Cancelled: Prüfung" }.count, 1, "schon abgesagte nicht erneut schreiben")
    }
}
