import Foundation
import XCTest
@testable import SchulpultContract

final class EduvidualCacheTests: XCTestCase {
    func testAccountAndProfileIsolationAndIdempotentClear() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = EduvidualCache(directory: directory)
        let alice = EduvidualCache.profileKey(server: "Untis.Example", school: "School", username: "alice")
        let bob = EduvidualCache.profileKey(server: "untis.example", school: "School", username: "bob")
        let savedAt = Date(timeIntervalSince1970: 1234)
        let original = EduvidualCache.Scope(profile: alice, account: "account-a", cache: cache)
        let replacement = EduvidualCache.Scope(profile: alice, account: "account-b", cache: cache)
        let otherProfile = EduvidualCache.Scope(profile: bob, account: "account-a", cache: cache)

        original.save([SchoolCourse(id: 1, title: "Test course")], resource: "courses", at: savedAt)
        otherProfile.save([SchoolCourse](), resource: "courses", at: savedAt)
        XCTAssertEqual(original.load([SchoolCourse].self, resource: "courses")?.value.first?.title, "Test course")
        XCTAssertEqual(original.load([SchoolCourse].self, resource: "courses")?.savedAt, savedAt)
        XCTAssertNil(replacement.load([SchoolCourse].self, resource: "courses"))
        XCTAssertEqual(otherProfile.load([SchoolCourse].self, resource: "courses")?.value.count, 0)
        XCTAssertEqual(alice, EduvidualCache.profileKey(server: " untis.example ", school: "School", username: "alice"))

        original.invalidate()
        try cache.clear(profile: alice)
        try cache.clear(profile: alice)
        original.save([SchoolCourse(id: 2, title: "Stale request")], resource: "courses")
        let reopened = EduvidualCache.Scope(profile: alice, account: "account-a", cache: cache)
        XCTAssertNil(reopened.load([SchoolCourse].self, resource: "courses"))
        XCTAssertNotNil(otherProfile.load([SchoolCourse].self, resource: "courses"))
    }

    func testEvictionKeepsOverviewAndLimitsDetailStorage() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let key = EduvidualCache.profileKey(server: "untis.example", school: "School", username: "alice")
        let scope = EduvidualCache.Scope(profile: key, account: "account-a", cache: EduvidualCache(directory: directory))
        scope.save([SchoolCourse](), resource: "courses")
        for index in 0..<55 {
            scope.save([MoodleItem(id: index, title: "Fixture", detail: "", kind: "assignment")], resource: "detail-\(index)")
        }

        let paths = try FileManager.default.contentsOfDirectory(atPath: directory.appendingPathComponent(key).path)
        XCTAssertEqual(paths.count, 51)
        XCTAssertNotNil(scope.load([SchoolCourse].self, resource: "courses"))
        scope.save(String(repeating: "a", count: 2_000_001), resource: "oversized")
        XCTAssertNil(scope.load(String.self, resource: "oversized"))
    }

    func testPreviouslyStoredSnapshotDecodesWithoutAdditionalFields() throws {
        let bytes = Data(#"{"value":[{"id":10,"name":"Section","activities":[{"id":123,"name":"Activity"}]}],"savedAt":0}"#.utf8)
        let snapshot = try JSONDecoder().decode(EduvidualCache.Snapshot<[SchoolCourseSection]>.self, from: bytes)
        XCTAssertEqual(snapshot.value.first?.activities.first?.id, 123)
        XCTAssertEqual(snapshot.savedAt, Date(timeIntervalSinceReferenceDate: 0))
    }
}
