import XCTest
@testable import SchulpultContract

final class PlannerStoreTests: XCTestCase {
    func testProfilesRoundTripAndIsolation() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PlannerStore(directory: directory)
        var task = PlannerTask()
        task.title = "Read"
        task.checklist = [PlannerChecklistItem(text: "Chapter 1", done: true)]
        let data = PlannerData(todos: [task], notes: ["S:M": "Formula"], homeworkDone: [7])
        try store.save(data, server: "example.org", school: "A", username: "pupil")
        XCTAssertEqual(try store.load(server: "example.org", school: "A", username: "pupil"), data)
        XCTAssertEqual(try store.load(server: "example.org", school: "B", username: "pupil"), PlannerData())
        try store.clear(server: "example.org", school: "A", username: "pupil")
        XCTAssertEqual(try store.load(server: "example.org", school: "A", username: "pupil"), PlannerData())
    }
    func testFlutterDateFormats() {
        XCTAssertNotNil(PlannerDates.date("2026-12-13T10:30:00.000"))
        XCTAssertNotNil(PlannerDates.date("2026-12-13T10:30:00Z"))
    }

    func testSchedulesOnlyEarliestFutureOpenTasksWithUniqueIDs() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func task(_ id: String, after seconds: TimeInterval, done: Bool = false) -> PlannerTask {
            var task = PlannerTask()
            task.id = id
            task.title = "Reminder \(id)"
            task.remindAt = PlannerDates.string(now.addingTimeInterval(seconds))
            task.done = done
            return task
        }
        let tasks = [task("third", after: 300), task("first", after: 60), task("past", after: -1),
                     task("done", after: 20, done: true), task("second", after: 120), task("first", after: 90)]
        XCTAssertEqual(PlannerReminder.plan(tasks, after: now, limit: 2).map(\.taskID), ["first", "second"])
        XCTAssertEqual(PlannerReminder.plan(tasks, after: now).first?.at, now.addingTimeInterval(60))
    }

    func testTimetableRemindersMergeAdjacentLessonsAndSkipCancelledLessons() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Vienna"))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-03-29T04:00:00Z"))
        let lessons = [
            SchoolLesson(id: 1, date: 20260329, startTime: 800, endTime: 850, subject: "DBI", room: "R1", teacher: "T", code: nil),
            SchoolLesson(id: 2, date: 20260329, startTime: 900, endTime: 950, subject: "DBI", room: "R1", teacher: "T", code: nil),
            SchoolLesson(id: 3, date: 20260329, startTime: 1000, endTime: 1050, subject: "AM", room: "R2", teacher: "S", code: "cancelled")
        ]
        let result = TimetableReminder.plan(lessons, after: now, calendar: calendar, language: "en", briefingMinute: 405, lead: 5)
        XCTAssertEqual(result.map(\.title), ["Morning briefing", "Next lesson"])
        XCTAssertEqual(result.last?.at, ISO8601DateFormatter().date(from: "2026-03-29T05:55:00Z"))
        XCTAssertEqual(result.last?.detail, "DBI · R1")
    }
}

final class PlannerLogicTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Vienna")!
        return calendar
    }
    private func day(_ y: Int, _ m: Int, _ d: Int) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d))! }

    func testNoteKeysMatchFlutter() {
        XCTAssertEqual(PlannerLogic.lessonNoteKey(date: 20261214, subject: "dbi", start: 800), "L:20261214:DBI:800")
        XCTAssertEqual(PlannerLogic.subjectNoteKey("pos"), "S:POS")
    }

    func testNotesAreTrimmedAndEmptyRemoves() {
        var data = PlannerLogic.settingNote(PlannerData(), key: "S:M", text: "  Formel \n")
        XCTAssertEqual(data.notes["S:M"], "Formel")
        data = PlannerLogic.settingNote(data, key: "S:M", text: "  ")
        XCTAssertTrue(data.notes.isEmpty)
    }

    func testHomeworkTickIsIdempotentAndUntisCompletionWins() {
        var data = PlannerLogic.settingHomework(PlannerData(), id: 5, done: true)
        data = PlannerLogic.settingHomework(data, id: 5, done: true)
        XCTAssertEqual(data.homeworkDone, [5])
        XCTAssertTrue(PlannerLogic.isHomeworkDone(data, id: 5, completedInUntis: false))
        XCTAssertTrue(PlannerLogic.isHomeworkDone(PlannerData(), id: 9, completedInUntis: true))
        data = PlannerLogic.settingHomework(data, id: 5, done: false)
        XCTAssertFalse(PlannerLogic.isHomeworkDone(data, id: 5, completedInUntis: false))
    }

    func testStudyDaysSpreadEvenlyEndingDayBeforeExam() {
        let days = PlannerLogic.studyDays(today: day(2026, 12, 1), exam: day(2026, 12, 9), calendar: calendar)
        XCTAssertEqual(days, [day(2026, 12, 2), day(2026, 12, 4), day(2026, 12, 6), day(2026, 12, 8)])
        XCTAssertEqual(PlannerLogic.studyDays(today: day(2026, 12, 1), exam: day(2026, 12, 3), calendar: calendar), [day(2026, 12, 1), day(2026, 12, 2)])
        XCTAssertTrue(PlannerLogic.studyDays(today: day(2026, 12, 1), exam: day(2026, 12, 1), calendar: calendar).isEmpty)
    }

    func testStudyPlanCreatesLinkedTodosAndCanBeRemoved() {
        var counter = 0
        let tasks = PlannerLogic.studyPlan(examID: 42, subject: "AM", text: "Kap. 3", examDate: 20261209, today: day(2026, 12, 1),
                                           calendar: calendar, language: "de", newID: { counter += 1; return "id\(counter)" })
        XCTAssertEqual(tasks.map(\.title), ["AM: lernen (1/4)", "AM: lernen (2/4)", "AM: lernen (3/4)", "AM: wiederholen"])
        XCTAssertTrue(tasks.allSatisfy { $0.examId == 42 && $0.note == "Kap. 3" })
        let data = PlannerData(todos: tasks + [PlannerTask()])
        XCTAssertTrue(PlannerLogic.hasStudyPlan(data, examID: 42))
        XCTAssertEqual(PlannerLogic.removingStudyPlan(data, examID: 42).todos.count, 1)
        XCTAssertTrue(PlannerLogic.studyPlan(examID: 1, subject: "", text: "", examDate: 20261201, today: day(2026, 12, 1), calendar: calendar, language: "en").isEmpty)
    }
}
