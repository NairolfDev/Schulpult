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
