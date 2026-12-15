import XCTest
@testable import SchulpultContract

final class GradeBookTests: XCTestCase {
    func testPercentWeightsAndStrictTargetCutoff() throws {
        var book = GradeBook()
        var first = GradeEntry()
        first.subject = "AM"
        first.category = .schoolwork
        first.actualPercent = 90
        var second = GradeEntry()
        second.subject = "AM"
        second.category = .test
        second.actualGrade = 4
        book.entries = [first, second]
        XCTAssertEqual(book.result(first), 1)
        XCTAssertEqual(try XCTUnwrap(book.average(subject: "AM")), 130 / 70.0, accuracy: 1e-10)

        book.entries = [second]
        XCTAssertNil(book.requiredGrade(subject: "AM", target: 2, category: .test))
        let attainable = try XCTUnwrap(book.requiredGrade(subject: "AM", target: 3, category: .test))
        XCTAssertLessThan(attainable.grade, 3)
        XCTAssertEqual(attainable.grade, 3, accuracy: 1e-6)
        XCTAssertEqual(attainable.percent, 75)
        XCTAssertTrue(try XCTUnwrap(book.requiredGrade(subject: "AM", target: 5, category: .test)).alreadySafe)
    }

    func testStoredResultsRemainScopedToTheirSchoolProfile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = GradeBookStore(directory: directory)
        var book = GradeBook()
        var entry = GradeEntry()
        entry.subject = "AM"
        entry.actualGrade = 2
        entry.estimatePercent = 90
        book.entries = [entry]
        book.targetGrades["AM"] = 2
        try store.save(book, server: "untis.example", school: "A", username: "test")
        XCTAssertEqual(try store.load(server: "Untis.Example", school: "A", username: "test"), book)
        XCTAssertTrue(try store.load(server: "untis.example", school: "B", username: "test").entries.isEmpty)
    }
}

final class GradeBookExportTests: XCTestCase {
    private func entry(_ subject: String, _ date: String, grade: Double?, status: String = "done") -> GradeEntry {
        var entry = GradeEntry()
        entry.subject = subject
        entry.date = date
        entry.actualGrade = grade
        entry.status = status
        return entry
    }

    func testTrendIsSortedAndSkipsPendingAndSkipped() {
        var book = GradeBook()
        book.entries = [entry("AM", "2026-12-10T10:00:00Z", grade: 3), entry("AM", "2026-12-01T10:00:00Z", grade: 1),
                        entry("AM", "2026-12-05T10:00:00Z", grade: nil), entry("D", "2026-12-06T10:00:00Z", grade: 5, status: "skipped")]
        XCTAssertEqual(book.trend().map(\.grade), [1, 3])
    }

    func testCsvMatchesFlutterFormat() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        var book = GradeBook()
        var first = entry("AM", "2026-12-10T10:00:00Z", grade: 2)
        first.title = "Test; \"1\""
        first.subjectLongName = "Mathe"
        first.estimatePercent = 80
        book.entries = [first, entry("D", "2026-12-01T10:00:00Z", grade: nil)]
        let german = book.csv(language: "de", calendar: calendar).components(separatedBy: "\n")
        XCTAssertEqual(german[0], "\u{FEFF}Datum;Fach;Kategorie;Titel;Einschätzung;Ergebnis;Status")
        XCTAssertEqual(german[1], "2026-12-01;D;Test;;;;1 offen")
        XCTAssertEqual(german[2], "2026-12-10;Mathe (AM);Test;\"Test; \"\"1\"\"\";2,00;2,00;")
        XCTAssertTrue(book.csv(language: "en", calendar: calendar).contains(";2.00;2.00;"))
    }
}
