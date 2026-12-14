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
}
