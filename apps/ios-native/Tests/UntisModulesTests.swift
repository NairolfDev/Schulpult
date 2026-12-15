import Foundation
import XCTest
@testable import SchulpultContract

final class UntisModulesTests: XCTestCase {
    func testHomeworkFixtureResolvesLessonSubject() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("spec/fixtures/webuntis.json"))
        let fixture = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let response = try JSONSerialization.data(withJSONObject: XCTUnwrap(fixture["homeworks_response"]))
        let items = try UntisModuleParser.parse(response, module: .homeworks)
        XCTAssertEqual(items.first?.title, "DBI")
        XCTAssertEqual(items.first?.date, 20261128)
        XCTAssertEqual(items.first?.details, ["Übung 1"])
    }
    func testExamGradeAndAbsenceStatus() throws {
        let exams = try UntisModuleParser.parse(Data(#"{"data":{"exams":[{"id":1,"subject":{"name":"DBI"},"examDate":20261125,"grade":{"mark":{"name":"2"}}}]}}"#.utf8), module: .exams)
        XCTAssertEqual(exams.first?.details, ["2"])
        let absences = try UntisModuleParser.parse(Data(#"{"absences":[{"id":2,"startDate":20261125,"excuseStatus":{"name":"offen"}}]}"#.utf8), module: .absences)
        XCTAssertEqual(absences.first?.details, ["offen"])
        XCTAssertThrowsError(try UntisModuleParser.parse(Data(#"{"error":"no right"}"#.utf8), module: .exams))
    }

    func testWatchExamUsesUpcomingDateAndTimeWithoutTransferringGrades() throws {
        let data = Data(#"{"exams":[{"id":1,"name":"Past","date":20261213},{"id":2,"name":"Later","date":20261214,"startTime":1025},{"id":3,"name":"Networks","subject":"NVS","date":20261214,"startTime":845,"grade":"1"}]}"#.utf8)
        let exam = UntisModuleParser.nextWatchExam(try UntisModuleParser.parse(data, module: .exams), from: 20261214)
        XCTAssertEqual(exam, WatchExam(date: "2026-12-14", sub: "NVS", title: "Networks"))
    }
}
