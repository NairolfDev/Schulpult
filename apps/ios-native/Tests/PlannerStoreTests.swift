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
}
