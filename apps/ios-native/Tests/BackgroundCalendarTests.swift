import Foundation
import XCTest
@testable import SchulpultContract

final class BackgroundCalendarTests: XCTestCase {
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Vienna")!; return c }
    private func date(_ day: Int, _ hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: day / 10000, month: day / 100 % 100, day: day % 100, hour: hour))!
    }

    func testSpansCoverThisAndNextWeekMondayToSundayAndFortyFiveDays() {
        let plan = BackgroundCalendar.spans(now: date(20261216, 9), calendar: calendar) // Mittwoch
        XCTAssertEqual(plan.weeks, [.init(from: 20261214, through: 20261220), .init(from: 20261221, through: 20261227)])
        XCTAssertEqual(plan.ahead, .init(from: 20261216, through: 20270130))
        let sunday = BackgroundCalendar.spans(now: date(20261220, 9), calendar: calendar)
        XCTAssertEqual(sunday.weeks.first, .init(from: 20261214, through: 20261220))
    }

    func testNothingIsWrittenWhenAWebUntisAreaIsMissing() {
        let now = date(20261214, 7)
        let exam = UntisModuleItem(id: "5-0", title: "SA", date: 20261218, details: [], subject: "DBI", startTime: 0, rawID: 5, name: "Schularbeit", examType: "SA")
        let lesson = SchoolLesson(id: 1, date: 20261215, startTime: 800, endTime: 850, subject: "DBI", room: "R1", teacher: "", code: "cancelled")
        func entries(lessons: [SchoolLesson]? = [lesson], exams: [UntisModuleItem]? = [exam], homework: [UntisModuleItem]? = [],
                     deadlines: [EduvidualDeadline]? = nil) -> [CalendarEntry]? {
            BackgroundCalendar.entries(now: now, german: true, lessons: lessons, exams: exams, homework: homework, deadlines: deadlines, subjectNames: [:], calendar: calendar)
        }
        XCTAssertNil(entries(lessons: nil))
        XCTAssertNil(entries(exams: nil))
        XCTAssertNil(entries(homework: nil))
        let full = entries()
        XCTAssertEqual(Set(full?.map(\.key) ?? []), ["untis-cancel-20261215-800-DBI", "untis-exam-5-20261218"])
        let deadline = EduvidualDeadline(id: 9, course: "K", name: "Abgabe", due: date(20261221, 23), cutoff: nil)
        XCTAssertTrue(entries(deadlines: [deadline])?.contains { $0.key == "edu-9" } == true)
        XCTAssertFalse(full?.contains { $0.key.hasPrefix("edu-") } == true, "fehlende Fristen erzeugen nichts")
    }

    func testPastLessonsAreIgnored() {
        let lesson = SchoolLesson(id: 1, date: 20261213, startTime: 800, endTime: 850, subject: "DBI", room: "", teacher: "", code: "cancelled")
        let result = BackgroundCalendar.entries(now: date(20261214, 7), german: true, lessons: [lesson], exams: [], homework: [], deadlines: nil, subjectNames: [:], calendar: calendar)
        XCTAssertEqual(result, [])
    }

    func testLanguageFollowsSettingOrDevice() {
        XCTAssertTrue(BackgroundCalendar.isGerman("de", preferred: ["en-US"]))
        XCTAssertFalse(BackgroundCalendar.isGerman("en", preferred: ["de-AT"]))
        XCTAssertFalse(BackgroundCalendar.isGerman("system", preferred: ["en-GB"]))
        XCTAssertFalse(BackgroundCalendar.isGerman(nil, preferred: ["en"]))
        XCTAssertTrue(BackgroundCalendar.isGerman(nil, preferred: ["de-AT"]))
        XCTAssertTrue(BackgroundCalendar.isGerman("system", preferred: []))
    }

    func testIdentifierIsPermittedInProjectConfiguration() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("project.yml")
        let text = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(text.contains("BGTaskSchedulerPermittedIdentifiers: [\(BackgroundCalendar.identifier)]"))
        XCTAssertTrue(text.contains("UIBackgroundModes: [fetch]"))
    }
}
