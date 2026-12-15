import Foundation
import XCTest
@testable import SchulpultContract

final class AbsenceStatsTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func entry(_ start: Int, _ end: Int, from: Int = 0, until: Int = 1440, status: AbsenceEntry.Status = .open, deadline: Int? = nil) -> AbsenceEntry {
        AbsenceEntry(start: start, end: end, from: from, until: until, status: status, reason: "", deadline: deadline)
    }

    func testUnitsWithoutTimegrid() {
        XCTAssertEqual(AbsenceStats.units(entry(20261214, 20261214), calendar: calendar), 11)
        XCTAssertEqual(AbsenceStats.units(entry(20261214, 20261214, from: 480, until: 530), calendar: calendar), 1)
        XCTAssertEqual(AbsenceStats.units(entry(20261219, 20261220), calendar: calendar), 0)
        XCTAssertEqual(AbsenceStats.units(entry(20261211, 20261214), calendar: calendar), 22)
        XCTAssertEqual(AbsenceStats.units(entry(20261345, 20261345), calendar: calendar), 0)
    }

    func testParsesStatusTimesAndOrder() throws {
        let json = #"{"data":{"absences":[{"startDate":20261210,"startTime":800,"endTime":850,"isExcused":true},{"startDate":20261214,"endDate":20261214,"startTime":800,"endTime":850,"isExcused":false,"reason":"Krank","deadline":20261218},{"startDate":"2026-12-01","excused":"1"},{"startDate":20261101}]}}"#
        let rows = try AbsenceStats.entries(from: Data(json.utf8))
        XCTAssertEqual(rows.map(\.start), [20261214, 20261210, 20261201, 20261101])
        XCTAssertEqual(rows[0].status, .open)
        XCTAssertEqual(rows[0].from, 480)
        XCTAssertEqual(rows[0].until, 530)
        XCTAssertEqual(rows[0].reason, "Krank")
        XCTAssertEqual(rows[0].deadline, 20261218)
        XCTAssertEqual(rows[1].status, .excused)
        XCTAssertEqual(rows[2].status, .excused)
        XCTAssertEqual(rows[3].status, .unknown)
        XCTAssertEqual(rows[3].until, 1440)
        XCTAssertThrowsError(try AbsenceStats.entries(from: Data(#"{"error":"x"}"#.utf8)))
    }

    func testSummaryCountsOnlyTheSchoolYear() {
        let rows = [entry(20261214, 20261214, from: 480, until: 530),
                    entry(20261210, 20261210, from: 480, until: 530, status: .excused),
                    entry(20261211, 20261211, from: 480, until: 530, status: .unknown),
                    entry(20260610, 20260610, from: 480, until: 530)]
        let year = AbsenceStats.schoolYear(containing: calendar.date(from: DateComponents(year: 2026, month: 12, day: 14))!, calendar: calendar)
        XCTAssertEqual(year, 20260901...20270715)
        XCTAssertEqual(AbsenceStats.summary(rows, year: year, calendar: calendar),
                       AbsenceSummary(excusedHours: 1, openHours: 1, unknownHours: 1, openEntries: 1))
        let spring = AbsenceStats.schoolYear(containing: calendar.date(from: DateComponents(year: 2027, month: 3, day: 1))!, calendar: calendar)
        XCTAssertEqual(spring, 20260901...20270715)
        XCTAssertEqual(SchoolCalendar(year: 20260907...20270703).schoolYear(containing: calendar.date(from: DateComponents(year: 2026, month: 12, day: 14))!, calendar: calendar), 20260907...20270703)
        XCTAssertEqual(AbsenceStats.schoolYear(from: ["id": 3, "startDate": 20260907, "endDate": 20270703]), 20260907...20270703)
        XCTAssertEqual(AbsenceStats.schoolYear(from: ["startDate": "2026-09-07", "endDate": "2027-07-03"]), 20260907...20270703)
        XCTAssertNil(AbsenceStats.schoolYear(from: ["startDate": 20270703, "endDate": 20260907]))
        XCTAssertNil(AbsenceStats.schoolYear(from: nil))
    }

    func testDeadlines() {
        XCTAssertEqual(AbsenceStats.deadline(entry(20261214, 20261214), defaultDays: 7, calendar: calendar), 20261221)
        XCTAssertEqual(AbsenceStats.deadline(entry(20261214, 20261214, deadline: 20261218), defaultDays: 7, calendar: calendar), 20261218)
        let rows = [entry(20261201, 20261201), entry(20261210, 20261210), entry(20261211, 20261211, status: .excused, deadline: 20261215)]
        XCTAssertEqual(AbsenceStats.nextDeadline(rows, today: 20261214, defaultDays: 7, calendar: calendar), 20261217)
        XCTAssertNil(AbsenceStats.nextDeadline(rows, today: 20270101, defaultDays: 7, calendar: calendar))
    }
}

final class SchoolCalendarTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func entry(_ start: Int, _ end: Int, from: Int = 0, until: Int = 1440, reason: String = "") -> AbsenceEntry {
        AbsenceEntry(start: start, end: end, from: from, until: until, status: .open, reason: reason, deadline: nil)
    }

    private let grid = [TimegridSlot(start: 480, end: 530), TimegridSlot(start: 530, end: 580), TimegridSlot(start: 600, end: 650)]

    func testParsesTimegridAndHolidays() {
        let result: [[String: Any]] = [
            ["day": 2, "timeUnits": [["name": "1", "startTime": 800, "endTime": 850], ["name": "2", "startTime": 850, "endTime": 940]]],
            ["day": 3, "timeUnits": [["name": "1", "startTime": 800, "endTime": 850], ["name": "bad", "startTime": 900, "endTime": 800], ["name": "x", "startTime": 2460, "endTime": 2500]]],
            ["name": "3", "startTime": "950", "endTime": 1040],
        ]
        XCTAssertEqual(AbsenceStats.timegrid(from: result), [TimegridSlot(start: 480, end: 530), TimegridSlot(start: 530, end: 580), TimegridSlot(start: 590, end: 640)])
        XCTAssertEqual(AbsenceStats.timegrid(from: nil), [])
        XCTAssertEqual(AbsenceStats.holidays(from: [["startDate": 20261224, "endDate": 20270106], ["startDate": 20270201, "endDate": 20270101], ["startDate": "x"]]),
                       [SchoolHoliday(start: 20261224, end: 20270106)])
    }

    func testGridCountsAHourOnlyWhenHalfWasMissed() {
        let school = SchoolCalendar(grid: grid)
        XCTAssertEqual(AbsenceStats.units(entry(20261214, 20261214, from: 480, until: 530), calendar: calendar, school: school), 1)
        XCTAssertEqual(AbsenceStats.units(entry(20261214, 20261214, from: 505, until: 600), calendar: calendar, school: school), 2, "genau die Hälfte zählt")
        XCTAssertEqual(AbsenceStats.units(entry(20261214, 20261214, from: 506, until: 530), calendar: calendar, school: school), 0, "weniger als die Hälfte")
        XCTAssertEqual(AbsenceStats.units(entry(20261214, 20261214), calendar: calendar, school: school), 3)
        XCTAssertEqual(AbsenceStats.units(entry(20261214, 20261214, from: 700, until: 900), calendar: calendar, school: school), 0, "nach dem Unterricht")
        XCTAssertEqual(AbsenceStats.units(entry(20261211, 20261214), calendar: calendar, school: school), 6)
    }

    func testHolidaysAreSkippedWithAndWithoutGrid() {
        let holidays = [SchoolHoliday(start: 20261222, end: 20261224)]
        let week = entry(20261221, 20261225)
        XCTAssertEqual(AbsenceStats.units(week, calendar: calendar), 55)
        XCTAssertEqual(AbsenceStats.units(week, calendar: calendar, school: SchoolCalendar(holidays: holidays)), 22)
        XCTAssertEqual(AbsenceStats.units(week, calendar: calendar, school: SchoolCalendar(grid: grid, holidays: holidays)), 6)
        let summary = AbsenceStats.summary([week], year: 20260901...20270715, calendar: calendar, school: SchoolCalendar(grid: grid, holidays: holidays))
        XCTAssertEqual(summary.openHours, 6)
    }

    func testExcuseNoteGroupsByDayAndSkipsFreeDays() {
        let school = SchoolCalendar(grid: grid, holidays: [SchoolHoliday(start: 20261222, end: 20261222)])
        let rows = [entry(20261221, 20261223, from: 500, until: 650, reason: "Krank"), entry(20261221, 20261221, from: 600, until: 650, reason: "Arzt"), entry(20261219, 20261220)]
        let note = ExcuseNote.make(entries: rows, calendar: calendar, school: school)
        XCTAssertEqual(note.rows.map(\.date), [20261221, 20261223])
        XCTAssertEqual(note.rows[0], ExcuseNote.Row(date: 20261221, units: 4, minutes: 30 + 50 + 50 + 50, reason: "Krank, Arzt"))
        XCTAssertEqual(note.rows[1].units, 3)
        XCTAssertEqual(note.totalUnits, 7)
        XCTAssertEqual(ExcuseNote.make(entries: rows, calendar: calendar, school: school, customReason: " Termin ").rows.map(\.reason), ["Termin", "Termin"])
        XCTAssertEqual(ExcuseNote.make(entries: [], calendar: calendar).rows, [])
    }

    func testExcuseFormatting() {
        XCTAssertEqual(ExcuseNote.duration(125), "2:05")
        XCTAssertEqual(ExcuseNote.date(20261204), "04.12.2026")
        XCTAssertEqual(ExcuseNote.fileName(school: "HTBLA Grieskirchen", day: 20261204), "Entschuldigung_HTBLA_Grieskirchen_2026-12-04.pdf")
        XCTAssertEqual(ExcuseNote.fileName(school: " Über-Schule!! ", day: 20261204), "Entschuldigung_Über_Schule_2026-12-04.pdf")
        XCTAssertEqual(ExcuseNote.fileName(school: "", day: 20261204), "Entschuldigung_2026-12-04.pdf")
    }
}

final class AbsenceSettingsSyncTests: XCTestCase {
    private let local = AbsenceSettings(thresholdHours: 40, excuseDays: 5, remindExcuse: false)

    func testFirstRunWritesAtZeroAndRemoteWinsTies() {
        var state = AbsenceSettingsSync.State()
        let mine = state.prepare(local, now: 500)
        XCTAssertEqual(mine["absenceThresholdHours"], .init(timestamp: 0, value: "40"))
        XCTAssertEqual(mine["excuseDeadlineDays"], .init(timestamp: 0, value: "5"))
        XCTAssertEqual(mine["remindExcuse"], .init(timestamp: 0, value: "false"))
        let remote: [String: LanguageSync.Entry] = ["absenceThresholdHours": .init(timestamp: 0, value: "32")]
        let merged = AbsenceSettingsSync.merge(local: mine, remote: remote)
        XCTAssertEqual(merged["absenceThresholdHours"]?.value, "32")
        XCTAssertEqual(merged["remindExcuse"]?.value, "false")
        let result = state.finish(merged, fallback: local)
        XCTAssertEqual(result, AbsenceSettings(thresholdHours: 32, excuseDays: 5, remindExcuse: false))
    }

    func testOnlyChangedFieldsGetANewTimestamp() {
        var state = AbsenceSettingsSync.State()
        _ = state.prepare(local, now: 1)
        _ = state.finish(["absenceThresholdHours": .init(timestamp: 10, value: "40"), "excuseDeadlineDays": .init(timestamp: 10, value: "5"), "remindExcuse": .init(timestamp: 10, value: "false")], fallback: local)
        var edited = local
        edited.excuseDays = 9
        let mine = state.prepare(edited, now: 100)
        XCTAssertEqual(mine["excuseDeadlineDays"], .init(timestamp: 100, value: "9"))
        XCTAssertEqual(mine["absenceThresholdHours"]?.timestamp, 10)
        // Ein Fehlschlag ruft finish nicht auf: der Zeitstempel der Änderung bleibt.
        XCTAssertEqual(state.prepare(edited, now: 900)["excuseDeadlineDays"]?.timestamp, 100)
    }

    func testInvalidRemoteValuesKeepLocalAndClamp() {
        let entries: [String: LanguageSync.Entry] = ["absenceThresholdHours": .init(timestamp: 9, value: "9999"), "excuseDeadlineDays": .init(timestamp: 9, value: "abc"), "remindExcuse": .init(timestamp: 9, value: nil)]
        XCTAssertEqual(AbsenceSettingsSync.settings(from: entries, fallback: local), local)
        XCTAssertEqual(AbsenceSettings(thresholdHours: 9999, excuseDays: 0, remindExcuse: true).clamped(), AbsenceSettings(thresholdHours: 500, excuseDays: 1, remindExcuse: true))
        XCTAssertEqual(AbsenceSettingsSync.wire(AbsenceSettings(thresholdHours: 0, excuseDays: 99, remindExcuse: true)),
                       ["absenceThresholdHours": "1", "excuseDeadlineDays": "60", "remindExcuse": "true"])
    }

    func testWireFormatMatchesFlutterAndMasksOnlyChangedFields() throws {
        let document: [String: Any] = ["updateTime": "2026-12-01T10:00:00Z", "fields": [
            "absenceThresholdHours": ["mapValue": ["fields": ["t": ["integerValue": "100"], "v": ["stringValue": "32"]]]],
            "themeMode": ["stringValue": "untouched"],
        ]]
        let remote = AbsenceSettingsSync.read(document: document)
        XCTAssertEqual(remote, ["absenceThresholdHours": .init(timestamp: 100, value: "32")])
        let merged = AbsenceSettingsSync.merge(local: ["absenceThresholdHours": .init(timestamp: 200, value: "40"), "remindExcuse": .init(timestamp: 200, value: "true")], remote: remote)
        let changes = AbsenceSettingsSync.changes(merged: merged, remote: remote)
        let request = try XCTUnwrap(SettingsWire.commit(name: "settings", document: document, changes: changes))
        let write = try XCTUnwrap((request["writes"] as? [[String: Any]])?.first)
        let fields = try XCTUnwrap((write["update"] as? [String: Any])?["fields"] as? [String: Any])
        XCTAssertEqual(Set(fields.keys), ["absenceThresholdHours", "remindExcuse"])
        XCTAssertEqual((write["updateMask"] as? [String: [String]])?["fieldPaths"], ["`absenceThresholdHours`", "`remindExcuse`"])
        XCTAssertEqual((write["currentDocument"] as? [String: String])?["updateTime"], "2026-12-01T10:00:00Z")
        let remoteOnly = AbsenceSettingsSync.merge(local: ["absenceThresholdHours": .init(timestamp: 50, value: "40")], remote: remote)
        XCTAssertEqual(remoteOnly["absenceThresholdHours"]?.value, "32")
        XCTAssertNil(SettingsWire.commit(name: "settings", document: document, changes: AbsenceSettingsSync.changes(merged: remoteOnly, remote: remote)))
        let create = try XCTUnwrap(SettingsWire.commit(name: "settings", document: [:], changes: changes))
        XCTAssertEqual(((create["writes"] as? [[String: Any]])?.first?["currentDocument"] as? [String: Bool])?["exists"], false)
    }
}
