import XCTest
@testable import SchulpultContract

final class GradeSyncTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func utc(_ day: Int, _ hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func exam(_ id: Int, date: Int, end: Int = 945, subject: String = "dbi", name: String = "Schularbeit 1", mark: String = "") -> UntisModuleItem {
        var item = UntisModuleItem(id: "\(id)-0", title: name, date: date, details: [], subject: subject, startTime: 845)
        item.rawID = id; item.endTime = end; item.name = name; item.mark = mark
        return item
    }

    func testMarksAndCollectedGrades() throws {
        XCTAssertEqual(UntisGradeParser.parseMark("2+"), 1.75)
        XCTAssertEqual(UntisGradeParser.parseMark("3-"), 3.25)
        XCTAssertEqual(UntisGradeParser.parseMark("2,5"), 2.5)
        XCTAssertNil(UntisGradeParser.parseMark("7"))
        XCTAssertNil(UntisGradeParser.parseMark(""))
        let json = #"{"data":{"lessons":[{"lesson":{"subjects":"DBI, POS"},"grades":[{"date":"2026-12-10","text":"Test","mark":{"markDisplayValue":2},"examType":{"name":"Test"}},{"date":20261211,"mark":{"name":"1,5"}},{"date":20261212,"mark":{"markDisplayValue":9}}]}]}}"#
        let grades = try UntisGradeParser.collect(Data(json.utf8))
        XCTAssertEqual(grades, [UntisGrade(subject: "DBI", date: 20261210, grade: 2, text: "Test", examType: "Test"),
                                UntisGrade(subject: "DBI", date: 20261211, grade: 1.5)])
        XCTAssertEqual(UntisModuleParser.examMark(["mark": ["name": " 2 "]]), "2")
        XCTAssertEqual(UntisModuleParser.examMark(["name": "3"]), "3")
    }

    func testFinishedExamsBecomeEntriesOnce() {
        let book = GradeBook().syncingExams([exam(7, date: 20261210), exam(8, date: 20261230), exam(0, date: 20261210)], now: utc(14), calendar: calendar)
        XCTAssertEqual(book.entries.count, 1)
        XCTAssertEqual(book.entries[0].id, "exam-7")
        XCTAssertEqual(book.entries[0].subject, "DBI")
        XCTAssertEqual(book.entries[0].category, .schoolwork)
        XCTAssertEqual(book.entries[0].status, "awaitingEstimate")
        XCTAssertEqual(book.syncingExams([exam(7, date: 20261210)], now: utc(14), calendar: calendar), book)
        let removed = book.removing(ids: ["exam-7"])
        XCTAssertTrue(removed.entries.isEmpty)
        XCTAssertEqual(removed.dismissedExamIds, [7])
        XCTAssertTrue(removed.syncingExams([exam(7, date: 20261210)], now: utc(14), calendar: calendar).entries.isEmpty)
    }

    func testReleasedGradeFillsMatchingEntryOrCreatesOne() {
        var book = GradeBook().syncingExams([exam(7, date: 20261210)], now: utc(14), calendar: calendar)
        let filled = book.applyingUntisGrades([UntisGrade(subject: "DBI", date: 20261210, grade: 2)], calendar: calendar)
        XCTAssertEqual(filled.entries.count, 1)
        XCTAssertEqual(filled.entries[0].actualGrade, 2)
        XCTAssertEqual(filled.entries[0].status, "done")
        let kept = filled.applyingUntisGrades([UntisGrade(subject: "DBI", date: 20261210, grade: 5)], calendar: calendar)
        XCTAssertEqual(kept.entries[0].actualGrade, 2)
        book = filled.applyingUntisGrades([UntisGrade(subject: "pos", date: 20261205, grade: 1.5, text: "Mitarbeit heute")], calendar: calendar)
        XCTAssertEqual(book.entries.count, 2)
        XCTAssertEqual(book.entries[1].source, "webuntis")
        XCTAssertEqual(book.entries[1].category, .participation)
        XCTAssertEqual(book.applyingUntisGrades([UntisGrade(subject: "POS", date: 20261205, grade: 1.5, text: "Mitarbeit heute")], calendar: calendar), book)
        XCTAssertEqual(UntisGradeParser.fromExam(exam(9, date: 20261210, mark: "2+"))?.grade, 1.75)
        XCTAssertNil(UntisGradeParser.fromExam(exam(9, date: 20261210)))
    }

    func testPromptsFollowEstimateThenLessonAfterwards() {
        var book = GradeBook().syncingExams([exam(7, date: 20261210)], now: utc(14), calendar: calendar)
        XCTAssertEqual(book.prompts(lessons: [], now: utc(14), calendar: calendar).map(\.kind), [.estimate])
        book.entries[0].status = "awaitingResult"
        func lesson(_ date: Int, subject: String = "DBI", code: String? = nil) -> SchoolLesson {
            SchoolLesson(id: date, date: date, startTime: 1000, endTime: 1050, subject: subject, room: "", teacher: "", code: code)
        }
        XCTAssertTrue(book.prompts(lessons: [lesson(20261209), lesson(20261211, subject: "POS"), lesson(20261211, code: "cancelled"), lesson(20261220)], now: utc(14, 12), calendar: calendar).isEmpty)
        XCTAssertEqual(book.prompts(lessons: [lesson(20261211)], now: utc(14, 12), calendar: calendar).map(\.kind), [.result])
        book.entries[0].lastResultPromptDate = 20261211
        XCTAssertTrue(book.prompts(lessons: [lesson(20261211)], now: utc(14, 12), calendar: calendar).isEmpty)
        XCTAssertEqual(book.prompts(lessons: [lesson(20261212)], now: utc(14, 12), calendar: calendar).count, 1)
    }
}

final class PromptRangeTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    func testChunksCoverRangeWithoutGaps() {
        let chunks = DayRange.chunks(from: 20261201, through: 20261215, days: 7, calendar: calendar)
        XCTAssertEqual(chunks.map { "\($0.from)-\($0.through)" }, ["20261201-20261207", "20261208-20261214", "20261215-20261215"])
        XCTAssertTrue(DayRange.chunks(from: 20261215, through: 20261201, calendar: calendar).isEmpty)
        XCTAssertEqual(DayRange.chunks(from: 20261228, through: 20270103, days: 35, calendar: calendar).count, 1)
    }

    func testResultRangeStartsAtEarliestWaitingEntry() {
        var waiting = GradeEntry(); waiting.status = "awaitingResult"; waiting.date = "2026-10-05T08:00:00Z"
        var done = GradeEntry(); done.status = "done"; done.date = "2026-01-05T08:00:00Z"
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 12))!
        var book = GradeBook(); book.entries = [done, waiting]
        let range = book.resultPromptRange(now: now, calendar: calendar)
        XCTAssertEqual(range?.from, 20261005)
        XCTAssertEqual(range?.through, 20261215)
        book.entries = [done]
        XCTAssertNil(book.resultPromptRange(now: now, calendar: calendar))
        waiting.date = "2024-01-01T08:00:00Z"; book.entries = [waiting]
        XCTAssertEqual(book.resultPromptRange(now: now, calendar: calendar)?.from, 20251215)
    }
}
