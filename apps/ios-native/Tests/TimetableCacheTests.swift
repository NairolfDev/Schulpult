import Foundation
import XCTest
@testable import SchulpultContract

final class TimetableCacheTests: XCTestCase {
    func testWeeksProfilesEmptySnapshotsAndClear() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = TimetableCache(directory: directory)
        let lesson = SchoolLesson(id: 1, date: 20261123, startTime: 800, endTime: 850, subject: "DBI", room: "R1", teacher: "T", code: nil)
        let saved = Date(timeIntervalSince1970: 100)
        cache.save([lesson], server: "server.example", school: "School", username: "alice", week: 20261123, at: saved)
        cache.save([], server: "server.example", school: "School", username: "alice", week: 20261130, at: saved)
        cache.save([lesson], server: "server.example", school: "School", username: "bob", week: 20261123)
        let reopened = TimetableCache(directory: directory)
        XCTAssertEqual(reopened.load(server: "server.example", school: "School", username: "alice", week: 20261123)?.lessons.first?.subject, "DBI")
        XCTAssertEqual(reopened.load(server: "server.example", school: "School", username: "alice", week: 20261123)?.savedAt, saved)
        XCTAssertEqual(reopened.load(server: "server.example", school: "School", username: "alice", week: 20261130)?.lessons.count, 0)
        XCTAssertNil(reopened.load(server: "server.example", school: "Other", username: "alice", week: 20261123))
        XCTAssertNil(reopened.load(server: "other.example", school: "School", username: "alice", week: 20261123))
        cache.clear(server: "server.example", school: "School", username: "alice")
        XCTAssertNil(reopened.load(server: "server.example", school: "School", username: "alice", week: 20261123))
        XCTAssertNotNil(reopened.load(server: "server.example", school: "School", username: "bob", week: 20261123))
    }
}
