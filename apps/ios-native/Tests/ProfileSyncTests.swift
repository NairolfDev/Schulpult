import Foundation
import XCTest
@testable import SchulpultContract

final class ProfileSyncTests: XCTestCase {
    func testIdentityAndMergeState() throws {
        XCTAssertEqual(ProfileSync.profileId(server: " HTTPS://Example.com/path ", school: " School ", user: " USER "), "p_b29ddcf26572a1ffd3b1")
        var state = ProfileSync.State()
        let first = state.prepare(["n:a": "\"old\""], now: 100)
        XCTAssertEqual(first["n:a"]?.timestamp, 0)
        let remote = ["n:a": ProfileSync.Entry(timestamp: 0, value: "\"remote\"")]
        let merged = ProfileSync.merge(local: first, remote: remote)
        XCTAssertEqual(state.finish(merged)["n:a"], "\"remote\"")
        let pending = state.prepare([:], now: 200)
        XCTAssertEqual(pending["n:a"], .init(timestamp: 200, value: nil))
        XCTAssertEqual(state.prepare([:], now: 300), pending)
        let restored = try JSONDecoder().decode(ProfileSync.State.self, from: JSONEncoder().encode(state))
        var retry = restored
        XCTAssertEqual(retry.prepare([:], now: 400), pending)
    }
    func testChangedFieldsAndPreconditions() throws {
        let old = ProfileSync.Entry(timestamp: 3, value: "true")
        let deleted = ProfileSync.Entry(timestamp: 4, value: nil)
        let doc: [String: Any] = ["updateTime": "time", "fields": [
            "h:1": ["mapValue": ["fields": ["t": ["integerValue": "3"], "v": ["stringValue": "true"]]]],
            "future": ["stringValue": "preserve"]
        ]]
        XCTAssertEqual(ProfileSync.read(document: doc), ["h:1": old])
        let request = try XCTUnwrap(ProfileSync.commit(name: "profile", document: doc, merged: ["h:1": deleted], remote: ["h:1": old]))
        let write = try XCTUnwrap((request["writes"] as? [[String: Any]])?.first)
        XCTAssertEqual((write["updateMask"] as? [String: [String]])?["fieldPaths"], ["`h:1`"])
        XCTAssertEqual((write["currentDocument"] as? [String: String])?["updateTime"], "time")
        XCTAssertNil(ProfileSync.commit(name: "profile", document: doc, merged: ["h:1": old], remote: ["h:1": old]))
        let create = try XCTUnwrap(ProfileSync.commit(name: "profile", document: [:], merged: ["n:a`b": old], remote: [:]))
        let first = try XCTUnwrap((create["writes"] as? [[String: Any]])?.first)
        XCTAssertEqual((first["currentDocument"] as? [String: Bool])?["exists"], false)
        XCTAssertEqual((first["updateMask"] as? [String: [String]])?["fieldPaths"], ["`n:a\\`b`"])
    }
    func testShapeAndDefaults() throws {
        var book = GradeBook(); book.targetGrades = ["Math": 2]; book.dismissedExamIds = [42]
        var grade = GradeEntry(); grade.id = "grade"; grade.subject = "Math"; book.entries = [grade]
        var task = PlannerTask(); task.id = "task"; task.title = "Read"
        let planner = PlannerData(todos: [task], notes: ["lesson": "hello"], homeworkDone: [7])
        let flat = try ProfileSync.values(book: book, planner: planner)
        let result = try ProfileSync.apply(flat, currentBook: GradeBook())
        XCTAssertEqual(result.book, book); XCTAssertEqual(result.planner, planner)
        let old = try ProfileSync.apply(["t:one": "{\"id\":\"one\",\"title\":\"Old\"}"], currentBook: book)
        XCTAssertEqual(old.planner.todos.first?.title, "Old")
        XCTAssertEqual(old.book.gradeKey, book.gradeKey)
        XCTAssertThrowsError(try ProfileSync.apply(["n:a": "broken"], currentBook: book))
    }

    func testPersistsEditAndDeletionTimesWhileReadingLegacyStores() throws {
        let legacy = Data(#"{"todos":[],"notes":{"S:AM":"alt"},"homeworkDone":[]}"#.utf8)
        let original = try ProfileSyncSnapshot<PlannerData>.decode(legacy)
        XCTAssertEqual(original.value.notes["S:AM"], "alt")
        let old = try ProfileSync.values(book: GradeBook(), planner: original.value)
        let updated = try ProfileSync.values(book: GradeBook(), planner: PlannerData())
        let edits = ProfileSync.recordChanges(before: old, after: updated, into: [:], now: 20)
        XCTAssertEqual(edits, ["n:S:AM": 20])
        var state = ProfileSync.State()
        _ = state.finish(["n:S:AM": .init(timestamp: 5, value: "\"alt\"")])
        let pending = state.prepare(updated, now: 100, editedAt: edits)
        XCTAssertEqual(pending["n:S:AM"], .init(timestamp: 20, value: nil))
        XCTAssertEqual(ProfileSync.merge(local: pending, remote: ["n:S:AM": .init(timestamp: 30, value: "\"new\"")])["n:S:AM"]?.value, "\"new\"")
    }
}
