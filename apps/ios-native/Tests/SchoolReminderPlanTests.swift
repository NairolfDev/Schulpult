import Foundation
import XCTest
@testable import SchulpultContract

final class SchoolReminderPlanTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func utc(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func item(_ id: String, title: String = "", date: Int, subject: String = "", details: [String] = [], startTime: Int = 0, completed: Bool = false) -> UntisModuleItem {
        UntisModuleItem(id: id, title: title, date: date, details: details, subject: subject, startTime: startTime, completed: completed)
    }

    private func plan(exams: [UntisModuleItem] = [], homework: [UntisModuleItem] = [], absences: [AbsenceEntry] = [],
                      deadlines: [EduvidualDeadline] = [], settings: SchoolReminderSettings = .init(), language: String = "de") -> [TimetableReminder] {
        SchoolReminderPlan.plan(exams: exams, homework: homework, absences: absences, deadlines: deadlines, settings: settings,
                                after: utc(14, 8), calendar: calendar, language: language)
    }

    func testExamReminderTheEveningBefore() {
        let result = plan(exams: [item("1-0", title: "Test 1", date: 20261216, subject: "DBI", startTime: 845), item("2-1", date: 20261213, subject: "Past")])
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].id, "exam.1-0.20261216")
        XCTAssertEqual(result[0].at, utc(15, 18))
        XCTAssertEqual(result[0].title, "DBI morgen")
        XCTAssertTrue(result[0].detail.hasPrefix("Test 1 · "))
        XCTAssertTrue(result[0].detail.hasSuffix("08:45"))
        var settings = SchoolReminderSettings()
        settings.examDays = 3
        settings.eveningMinute = 1200
        let english = plan(exams: [item("1-0", date: 20261218, subject: "DBI")], settings: settings, language: "en")
        XCTAssertEqual(english.first?.title, "DBI in 3 days")
        XCTAssertEqual(english.first?.at, utc(15, 20))
        settings.exams = false
        XCTAssertTrue(plan(exams: [item("1-0", date: 20261218, subject: "DBI")], settings: settings).isEmpty)
    }

    func testHomeworkGroupedPerDayAndSkipsDone() {
        let rows = [item("1", title: "DBI", date: 20261216, details: ["Übung 1"]), item("2", title: "NVS", date: 20261216),
                    item("3", title: "POS", date: 20261216, completed: true), item("4", title: "Alt", date: 20261201)]
        let result = plan(homework: rows)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].id, "homework.20261216")
        XCTAssertEqual(result[0].at, utc(15, 18))
        XCTAssertEqual(result[0].title, "Hausaufgaben: DBI, NVS")
        XCTAssertEqual(result[0].detail, "DBI: Übung 1\nNVS")
    }

    func testHomeworkTickedInPlannerSuppressesReminder() {
        var one = item("1", title: "DBI", date: 20261216); one.rawID = 11
        var two = item("2", title: "NVS", date: 20261216); two.rawID = 12
        let some = SchoolReminderPlan.plan(exams: [], homework: [one, two], absences: [], deadlines: [], settings: .init(),
                                           homeworkDone: [11], after: utc(14, 8), calendar: calendar, language: "de")
        XCTAssertEqual(some.first?.title, "Hausaufgaben: NVS")
        let none = SchoolReminderPlan.plan(exams: [], homework: [one, two], absences: [], deadlines: [], settings: .init(),
                                           homeworkDone: [11, 12], after: utc(14, 8), calendar: calendar, language: "de")
        XCTAssertTrue(none.isEmpty)
    }

    func testExcuseDeadlineUsesOpenEntriesOnly() {
        let rows = [AbsenceEntry(start: 20261214, end: 20261214, from: 0, until: 1440, status: .open, reason: "", deadline: nil),
                    AbsenceEntry(start: 20261215, end: 20261215, from: 0, until: 1440, status: .open, reason: "", deadline: 20261221),
                    AbsenceEntry(start: 20261210, end: 20261210, from: 0, until: 1440, status: .excused, reason: "", deadline: nil),
                    AbsenceEntry(start: 20261101, end: 20261101, from: 0, until: 1440, status: .open, reason: "", deadline: nil)]
        let result = plan(absences: rows)
        XCTAssertEqual(result.map(\.id), ["excuse.20261221"])
        XCTAssertEqual(result[0].at, utc(20, 18))
        XCTAssertEqual(result[0].title, "Entschuldigungsfrist morgen")
        var settings = SchoolReminderSettings()
        settings.excuse = false
        XCTAssertTrue(plan(absences: rows, settings: settings).isEmpty)
    }

    func testEduvidualDeadlinesEveningAndTwoHoursBefore() {
        let open = EduvidualDeadline(id: 5, course: "DBI", name: "Abgabe 1", due: utc(17, 10), cutoff: nil)
        let closed = EduvidualDeadline(id: 6, course: "DBI", name: "Alt", due: utc(1, 10), cutoff: utc(2, 10))
        let result = plan(deadlines: [open, closed])
        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result[0].at, utc(16, 18))
        XCTAssertEqual(result[0].title, "Abgabe morgen: Abgabe 1")
        XCTAssertEqual(result[1].at, utc(17, 8))
        XCTAssertEqual(result[1].title, "Abgabe in 2 Stunden: Abgabe 1")
        XCTAssertTrue(result[1].detail.hasPrefix("DBI · "))
        let near = EduvidualDeadline(id: 7, course: "", name: "Bald", due: utc(14, 19), cutoff: nil)
        XCTAssertEqual(plan(deadlines: [near]).map(\.at), [utc(14, 17)])
    }

    func testDeadlineParsingAndWatchDue() throws {
        let json = #"{"courses":[{"id":3,"assignments":[{"id":1,"name":"A","duedate":1797501600,"cutoffdate":0},{"id":2,"name":"B","duedate":0},{"id":4,"name":"C","duedate":1797328800}]},{"id":9,"assignments":[{"id":8,"name":"X","duedate":1797328800}]}]}"#
        let rows = try EduvidualDeadline.parse(Data(json.utf8), courseID: 3, course: "DBI")
        XCTAssertEqual(rows.map(\.id), [1, 4])
        XCTAssertNil(rows[0].cutoff)
        let now = Date(timeIntervalSince1970: 1797235200)
        let due = EduvidualDeadline.nextWatchDue(rows, at: now, calendar: calendar)
        XCTAssertEqual(due, WatchExam(date: "2026-12-15", sub: "DBI", title: "C"))
        XCTAssertNil(EduvidualDeadline.nextWatchDue([], at: now, calendar: calendar))
        XCTAssertThrowsError(try EduvidualDeadline.parse(Data(#"{"exception":"x"}"#.utf8), courseID: 3, course: ""))
    }
}
