import XCTest
@testable import SchulpultContract

final class CourseMaterialsTests: XCTestCase {
    private func temp() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("materials-" + UUID().uuidString, isDirectory: true) }

    func testParsesCompletionAndFiles() throws {
        let json = #"""
        [{"id":1,"name":"Woche 1","modules":[
          {"id":10,"name":"Skript","completion":1,"completiondata":{"state":1},
           "contents":[{"type":"file","filename":"skript.pdf","filesize":1200,"fileurl":"https://www.eduvidual.at/pluginfile.php/1/a/skript.pdf"},
                       {"type":"url","filename":"link","fileurl":"https://example.org"}]},
          {"id":11,"name":"Test","completion":2,"completiondata":{"state":0}},
          {"id":12,"name":"Info","completion":0}]}]
        """#
        let sections = try SchoolModels.courseContents(from: Data(json.utf8))
        let activities = sections[0].activities
        XCTAssertEqual(activities[0].files, [SchoolCourseFile(name: "skript.pdf", size: 1200, url: "https://www.eduvidual.at/pluginfile.php/1/a/skript.pdf")])
        XCTAssertNil(activities[1].files)
        XCTAssertEqual(CourseProgress(sections), CourseProgress(done: 1, total: 2))
        XCTAssertEqual(CourseProgress(sections).fraction, 0.5)
        XCTAssertEqual(CourseProgress(done: 0, total: 0).fraction, 0)
    }

    func testOldCacheStillDecodes() throws {
        let old = #"{"id":1,"name":"A","activities":[{"id":2,"name":"B"}]}"#
        let section = try JSONDecoder().decode(SchoolCourseSection.self, from: Data(old.utf8))
        XCTAssertNil(section.activities[0].files)
    }

    func testSafeName() {
        XCTAssertEqual(MaterialStore.safeName("../../etc/passwd"), "passwd")
        XCTAssertEqual(MaterialStore.safeName("a\\b\\c.pdf"), "c.pdf")
        XCTAssertEqual(MaterialStore.safeName(".."), "")
        XCTAssertEqual(MaterialStore.safeName("Skript 1.pdf"), "Skript 1.pdf")
    }

    func testSaveSizeAndClear() throws {
        let dir = temp()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = MaterialStore(directory: dir)
        XCTAssertFalse(store.exists(profile: "p1", key: "u1", name: "a.txt"))
        let url = try store.save(Data(repeating: 1, count: 100), profile: "p1", key: "u1", name: "a.txt")
        XCTAssertEqual(try Data(contentsOf: url).count, 100)
        XCTAssertTrue(store.exists(profile: "p1", key: "u1", name: "a.txt"))
        _ = try store.save(Data(repeating: 1, count: 50), profile: "p2", key: "u1", name: "a.txt")
        XCTAssertEqual(store.totalBytes(), 150)
        XCTAssertEqual(store.totalBytes(profile: "p1"), 100)
        // Gleicher Name, andere Adresse überschreibt nicht.
        _ = try store.save(Data(repeating: 1, count: 10), profile: "p1", key: "u2", name: "a.txt")
        XCTAssertEqual(store.totalBytes(profile: "p1"), 110)
        XCTAssertThrowsError(try store.save(Data(count: MaterialStore.maxFileBytes + 1), profile: "p1", key: "u3", name: "big.bin")) {
            XCTAssertEqual($0 as? MaterialStore.StoreError, .tooLarge)
        }
        XCTAssertThrowsError(try store.save(Data(), profile: "p1", key: "u3", name: "..")) {
            XCTAssertEqual($0 as? MaterialStore.StoreError, .invalidName)
        }
        try store.clear(profile: "p1")
        XCTAssertEqual(store.totalBytes(), 50)
        try store.clear()
        XCTAssertEqual(store.totalBytes(), 0)
        try store.clear()
    }

    func testChangedFileIsNotCurrent() throws {
        let dir = temp()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = MaterialStore(directory: dir)
        XCTAssertFalse(store.isCurrent(profile: "p", key: "u", name: "a.txt", modified: 10))
        _ = try store.save(Data([1]), profile: "p", key: "u", name: "a.txt", modified: 1_700_000_000)
        XCTAssertTrue(store.isCurrent(profile: "p", key: "u", name: "a.txt", modified: 1_700_000_000))
        XCTAssertTrue(store.isCurrent(profile: "p", key: "u", name: "a.txt", modified: nil))
        XCTAssertFalse(store.isCurrent(profile: "p", key: "u", name: "a.txt", modified: 1_700_000_001))
        XCTAssertThrowsError(try store.save(Data(count: 1024 * 1024), profile: "p", key: "v", name: "b.txt", limitMb: 1)) {
            XCTAssertEqual($0 as? MaterialStore.StoreError, .quotaExceeded)
        }
    }

    func testCacheByteCountAndClear() throws {
        let dir = temp()
        defer { try? FileManager.default.removeItem(at: dir) }
        let cache = EduvidualCache(directory: dir)
        XCTAssertEqual(cache.byteCount(), 0)
        cache.save(["a", "b"], profile: "p", account: "x", resource: "r")
        XCTAssertGreaterThan(cache.byteCount(), 0)
        XCTAssertEqual(cache.byteCount(profile: "q"), 0)
        try cache.clearAll()
        XCTAssertEqual(cache.byteCount(), 0)
    }
}
