import Foundation
import XCTest
@testable import SchulpultContract

/// Zählt Abrufe und hält sie auf Wunsch an, damit sich zwei Aufrufe nachweislich überschneiden.
private actor Probe {
    private(set) var calls = 0
    private(set) var active = 0
    private(set) var peak = 0
    private var gate: [CheckedContinuation<Void, Never>] = []
    private var open = false

    func enter(wait: Bool = false) async {
        calls += 1; active += 1; peak = max(peak, active)
        if wait, !open { await withCheckedContinuation { gate.append($0) } }
        active -= 1
    }
    func release() { open = true; gate.forEach { $0.resume() }; gate = [] }
}

/// Verstellbare Uhr.
private final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var value = Date(timeIntervalSince1970: 1_790_000_000)
    var now: Date {
        get { lock.lock(); defer { lock.unlock() }; return value }
        set { lock.lock(); defer { lock.unlock() }; value = newValue }
    }
}

final class CachePolicyTests: XCTestCase {
    private func fixture() throws -> [String: Any] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("spec/fixtures/cache_policy.json"))
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testTableAndConstants() throws {
        let fixture = try self.fixture()
        XCTAssertEqual(fixture["maxParallel"] as? Int, CachePolicy.maxParallel)
        XCTAssertEqual(fixture["timetableWeeksBefore"] as? Int, CachePolicy.weeksBefore)
        XCTAssertEqual(fixture["timetableWeeksAfter"] as? Int, CachePolicy.weeksAfter)
        XCTAssertEqual(fixture["keepWeeks"] as? Int, CachePolicy.keepWeeks)
        let table = try XCTUnwrap(fixture["policies"] as? [String: [String: Any]])
        XCTAssertEqual(Set(table.keys), Set(CachePolicy.allCases.map(\.rawValue)))
        for policy in CachePolicy.allCases {
            let row = try XCTUnwrap(table[policy.rawValue])
            XCTAssertEqual(row["freshMinutes"] as? Int, policy.freshMinutes, policy.rawValue)
            XCTAssertEqual(row["prefetchMinutes"] as? Int, policy.prefetchMinutes, policy.rawValue)
        }
    }

    func testFreshCases() throws {
        let cases = try XCTUnwrap(try fixture()["freshCases"] as? [[String: Any]])
        XCTAssertFalse(cases.isEmpty)
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        for row in cases {
            let policy = try XCTUnwrap(CachePolicy(rawValue: try XCTUnwrap(row["policy"] as? String)))
            let age = try XCTUnwrap(row["ageSeconds"] as? Int)
            XCTAssertEqual(policy.isFresh(savedAt: now.addingTimeInterval(-Double(age)), now: now), row["fresh"] as? Bool, "\(policy) \(age)")
        }
    }

    func testStateCases() throws {
        let cases = try XCTUnwrap(try fixture()["stateCases"] as? [[String: Any]])
        XCTAssertFalse(cases.isEmpty)
        for row in cases {
            let failure = (row["failure"] as? String).flatMap(LoadFailure.init(rawValue:))
            let state = LoadState.of(saved: try XCTUnwrap(row["saved"] as? Bool), loading: try XCTUnwrap(row["loading"] as? Bool), failure: failure)
            XCTAssertEqual("\(state)", row["state"] as? String, "\(row)")
        }
    }

    func testFilePrefetch() throws {
        let rules = try XCTUnwrap(try fixture()["filePrefetch"] as? [String: Any])
        XCTAssertEqual(rules["values"] as? [String], FilePrefetch.allCases.map(\.rawValue))
        XCTAssertEqual(rules["defaultMobile"] as? String, FilePrefetch.standard.rawValue)
        XCTAssertEqual(rules["limitMb"] as? Int, FilePrefetch.standardLimitMb)
        for row in try XCTUnwrap(rules["cases"] as? [[String: Any]]) {
            let setting = try XCTUnwrap(FilePrefetch(rawValue: try XCTUnwrap(row["setting"] as? String)))
            XCTAssertEqual(setting.allows(metered: try XCTUnwrap(row["metered"] as? Bool)), row["allowed"] as? Bool, "\(row)")
        }
    }
}

final class SchoolStoreTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/")
    private let clock = Clock()

    override func setUp() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("store-" + UUID().uuidString, isDirectory: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: directory) }

    private func store() -> SchoolStore {
        let clock = self.clock
        return SchoolStore(directory: directory, now: { clock.now })
    }

    /// Wartet, bis `probe` die erwartete Zahl an Abrufen gesehen hat.
    private func wait(for probe: Probe, calls: Int) async throws {
        for _ in 0..<500 {
            if await probe.calls >= calls { return }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTFail("Abruf kam nicht")
    }

    func testSavedValueSurvivesRestartAndIsNotFetchedWhileFresh() async {
        let probe = Probe(), first = self.store()
        let entry = await first.refresh([String].self, scope: "a", key: "exams", policy: .school) { await probe.enter(); return ["Mathe"] }
        XCTAssertEqual(entry.value, ["Mathe"])
        XCTAssertEqual(entry.state, .content)
        XCTAssertEqual(entry.savedAt, clock.now)

        let reopened = self.store()
        let saved = await reopened.peek([String].self, scope: "a", key: "exams")
        XCTAssertEqual(saved?.value, ["Mathe"])
        clock.now += 299
        _ = await reopened.refresh([String].self, scope: "a", key: "exams", policy: .school) { await probe.enter(); return ["Neu"] }
        var calls = await probe.calls
        XCTAssertEqual(calls, 1)
        clock.now += 1
        let renewed = await reopened.refresh([String].self, scope: "a", key: "exams", policy: .school) { await probe.enter(); return ["Neu"] }
        calls = await probe.calls
        XCTAssertEqual(calls, 2)
        XCTAssertEqual(renewed.value, ["Neu"])
    }

    func testForceIgnoresFreshnessAndFutureEntriesAreNotFresh() async {
        let probe = Probe(), store = self.store()
        for force in [false, true] {
            _ = await store.refresh(Int.self, scope: "a", key: "k", policy: .master, force: force) { await probe.enter(); return 1 }
        }
        clock.now -= 3600 // Geräteuhr zurückgestellt: der Eintrag liegt in der Zukunft.
        _ = await store.refresh(Int.self, scope: "a", key: "k", policy: .master) { await probe.enter(); return 2 }
        let calls = await probe.calls
        XCTAssertEqual(calls, 3)
    }

    func testConcurrentCallsShareOneFetch() async throws {
        let probe = Probe(), store = self.store()
        let fetch: @Sendable () async throws -> Int = { await probe.enter(wait: true); return 7 }
        async let one = store.refresh(Int.self, scope: "a", key: "k", policy: .school, fetch: fetch)
        async let two = store.refresh(Int.self, scope: "a", key: "k", policy: .school, force: true, fetch: fetch)
        try await wait(for: probe, calls: 1)
        try await Task.sleep(nanoseconds: 50_000_000)
        await probe.release()
        let values = await [one.value, two.value]
        XCTAssertEqual(values, [7, 7])
        let calls = await probe.calls
        XCTAssertEqual(calls, 1)
    }

    func testAtMostFourRequestsAtOnce() async throws {
        let probe = Probe(), store = self.store()
        let all = Task {
            await withTaskGroup(of: Void.self) { group in
                for index in 0..<10 {
                    group.addTask { _ = await store.refresh(Int.self, scope: "a", key: "k\(index)", policy: .school) { await probe.enter(wait: true); return index } }
                }
            }
        }
        try await wait(for: probe, calls: 4)
        try await Task.sleep(nanoseconds: 50_000_000)
        await probe.release()
        await all.value
        let calls = await probe.calls, peak = await probe.peak
        XCTAssertEqual(calls, 10)
        XCTAssertEqual(peak, CachePolicy.maxParallel)
    }

    func testErrorKeepsSavedState() async {
        let store = self.store()
        let none = await store.refresh([Int].self, scope: "a", key: "k", policy: .school) { throw URLError(.notConnectedToInternet) }
        XCTAssertNil(none.value)
        XCTAssertEqual(none.state, .failed)
        _ = await store.refresh([Int].self, scope: "a", key: "k", policy: .school) { [1] }
        let savedAt = clock.now
        clock.now += 1000
        let failed = await store.refresh([Int].self, scope: "a", key: "k", policy: .school) { throw URLError(.timedOut) }
        XCTAssertEqual(failed.value, [1])
        XCTAssertEqual(failed.savedAt, savedAt)
        XCTAssertEqual(failed.state, .contentStale)
        let denied = await store.refresh([Int].self, scope: "a", key: "k", policy: .school) { throw LoadFailure.forbidden }
        XCTAssertEqual(denied.state, .forbidden)
        let saved = await store.peek([Int].self, scope: "a", key: "k")
        XCTAssertEqual(saved?.value, [1])
        XCTAssertEqual(saved?.savedAt, savedAt)
    }

    func testScopesAreSeparateAndClearRemovesOnlyItsOwn() async {
        let store = self.store()
        await store.put(1, scope: "a", key: "k")
        await store.put(2, scope: "b", key: "k")
        await store.put(3, scope: "a/edu/x", key: "k")
        await store.put(4, scope: "ab", key: "k")
        await store.clear(scope: "a")
        let own = await store.peek(Int.self, scope: "a", key: "k"), nested = await store.peek(Int.self, scope: "a/edu/x", key: "k")
        let other = await store.peek(Int.self, scope: "b", key: "k"), similar = await store.peek(Int.self, scope: "ab", key: "k")
        XCTAssertNil(own)
        XCTAssertNil(nested)
        XCTAssertEqual(other?.value, 2)
        XCTAssertEqual(similar?.value, 4)
        await store.clear(scope: "gibt-es-nicht")
    }

    func testResultAfterClearIsDiscarded() async throws {
        let probe = Probe(), store = self.store()
        let running = Task { await store.refresh(Int.self, scope: "a", key: "k", policy: .school) { await probe.enter(wait: true); return 1 } }
        try await wait(for: probe, calls: 1)
        await store.clear(scope: "a")
        await probe.release()
        let entry = await running.value
        XCTAssertNil(entry.value)
        XCTAssertNil(entry.failure)
        let saved = await store.peek(Int.self, scope: "a", key: "k")
        XCTAssertNil(saved)
    }

    /// Nach einem Schreibvorgang darf ein vorher gestarteter Abruf den neuen Stand nicht überschreiben.
    func testInvalidateDropsRunningFetch() async throws {
        let probe = Probe(), store = self.store()
        let old = Task { await store.refresh(Int.self, scope: "a", key: "k", policy: .school) { await probe.enter(wait: true); return 1 } }
        try await wait(for: probe, calls: 1)
        await store.invalidate(scope: "a", key: "k")
        let fresh = await store.refresh(Int.self, scope: "a", key: "k", policy: .school, force: true) { 2 }
        XCTAssertEqual(fresh.value, 2)
        await probe.release()
        let late = await old.value
        XCTAssertEqual(late.value, 2)
        let saved = await store.peek(Int.self, scope: "a", key: "k")
        XCTAssertEqual(saved?.value, 2)
    }

    func testCorruptOrOutdatedEntryCountsAsMissing() async throws {
        let store = self.store()
        await store.put(["x"], scope: "a", key: "k")
        let wrongType = await store.peek([Int].self, scope: "a", key: "k")
        XCTAssertNil(wrongType)
        let file = directory.appendingPathComponent("a/k.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        try Data("{kaputt".utf8).write(to: file)
        let corrupt = await store.peek([String].self, scope: "a", key: "k")
        XCTAssertNil(corrupt)
        let entry = await store.refresh([String].self, scope: "a", key: "k", policy: .school) { ["neu"] }
        XCTAssertEqual(entry.value, ["neu"])
    }

    func testMemoryOnlyScopeWritesNothing() async {
        let store = self.store()
        await store.put(1, scope: "a", key: "alt")
        await store.setPersistent(false, scope: "a")
        await store.put(2, scope: "a", key: "k")
        await store.put(3, scope: "a/edu/x", key: "k")
        let own = await store.peek(Int.self, scope: "a", key: "k"), nested = await store.peek(Int.self, scope: "a/edu/x", key: "k")
        XCTAssertEqual(own?.value, 2)
        XCTAssertEqual(nested?.value, 3)
        let reopened = self.store()
        for key in ["alt", "k"] {
            let saved = await reopened.peek(Int.self, scope: "a", key: key)
            XCTAssertNil(saved, key)
        }
        await store.clear(scope: "a")
        let gone = await store.peek(Int.self, scope: "a", key: "k")
        XCTAssertNil(gone)
    }

    func testPrefetchFollowsItsOwnLimit() async {
        let probe = Probe(), store = self.store()
        func prefetch(_ policy: CachePolicy) async {
            _ = await store.refresh(Int.self, scope: "a", key: policy.rawValue, policy: policy, prefetch: true) { await probe.enter(); return 1 }
        }
        await prefetch(.foreign)
        var calls = await probe.calls
        XCTAssertEqual(calls, 0)
        await prefetch(.timetable)
        clock.now += 359 * 60
        await prefetch(.timetable)
        calls = await probe.calls
        XCTAssertEqual(calls, 1)
        clock.now += 60
        await prefetch(.timetable)
        calls = await probe.calls
        XCTAssertEqual(calls, 2)
    }

    func testPruneKeepsNewest() async {
        let store = self.store()
        for index in 0..<15 {
            await store.put(index, scope: "a", key: "week-\(index)", savedAt: clock.now.addingTimeInterval(Double(index)))
        }
        await store.put(1, scope: "a", key: "exams")
        await store.prune(scope: "a", prefix: "week-", keep: CachePolicy.keepWeeks)
        let oldest = await store.peek(Int.self, scope: "a", key: "week-2"), kept = await store.peek(Int.self, scope: "a", key: "week-3")
        let exams = await store.peek(Int.self, scope: "a", key: "exams")
        XCTAssertNil(oldest)
        XCTAssertEqual(kept?.value, 3)
        XCTAssertNotNil(exams)
    }

    func testAdoptsCachesOfVersion501Once() async {
        let old = directory.appendingPathComponent("alt", isDirectory: true)
        let weeks = TimetableCache(directory: old), courses = EduvidualCache(directory: old.appendingPathComponent("edu"))
        let savedAt = Date(timeIntervalSince1970: 50), store = self.store()
        weeks.save([], server: "s.example", school: "S", username: "alice", week: 20261221, at: savedAt)
        weeks.saveMessages([UntisMessage(id: 1, subject: "A")], server: "s.example", school: "S", username: "alice", at: savedAt)
        await store.adoptTimetable(weeks, scope: "p", server: "s.example", school: "S", username: "alice", weeks: [20261221, 20261228])
        let week = await store.peek([SchoolLesson].self, scope: "p", key: "week-20261221")
        let messages = await store.peek([UntisMessage].self, scope: "p", key: "messages")
        XCTAssertEqual(week?.savedAt, savedAt)
        XCTAssertEqual(messages?.value.first?.subject, "A")
        XCTAssertNil(weeks.load(server: "s.example", school: "S", username: "alice", week: 20261221))

        courses.save([SchoolCourse(id: 4, title: "DBI")], profile: "p", account: "x", resource: "courses", at: savedAt)
        courses.save([SchoolCourseSection](), profile: "p", account: "x", resource: "contents-4", at: savedAt)
        await store.adoptEduvidual(courses, scope: "p/edu/x", profile: "p", account: "x")
        let list = await store.peek([SchoolCourse].self, scope: "p/edu/x", key: "courses")
        let contents = await store.peek([SchoolCourseSection].self, scope: "p/edu/x", key: "contents-4")
        XCTAssertEqual(list?.value.first?.title, "DBI")
        XCTAssertEqual(contents?.savedAt, savedAt)
    }

    /// Alles, was die App zwischenspeichert, übersteht Speichern und Lesen.
    func testCachedModelsRoundTrip() throws {
        func copy<T: Codable>(_ value: T) throws -> T { try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value)) }
        let calendar = SchoolCalendar(grid: [TimegridSlot(start: 480, end: 530)], holidays: [SchoolHoliday(start: 20261224, end: 20270106)], year: 20260907...20270709)
        XCTAssertEqual(try copy(calendar), calendar)
        XCTAssertEqual(try copy(SchoolCalendar()), SchoolCalendar())
        let absence = AbsenceEntry(start: 1, end: 2, from: 3, until: 4, status: .open, reason: "r", deadline: nil)
        XCTAssertEqual(try copy(absence), absence)
        let deadline = EduvidualDeadline(id: 1, course: "c", name: "n", due: Date(timeIntervalSince1970: 9), cutoff: nil)
        XCTAssertEqual(try copy(deadline), deadline)
        XCTAssertEqual(try copy(UntisGrade(subject: "D", date: 1, grade: 2)), UntisGrade(subject: "D", date: 1, grade: 2))
        let exam = UntisModuleItem(id: "x", title: "t", date: 1, details: ["d"], subject: "s", startTime: 2, completed: true, rawID: 3, endTime: 4, name: "n", examType: "e", mark: "m")
        let read = try copy(exam)
        XCTAssertEqual([read.id, read.title, read.subject, read.name, read.examType, read.mark], ["x", "t", "s", "n", "e", "m"])
        XCTAssertEqual([read.date, read.startTime, read.rawID, read.endTime], [1, 2, 3, 4])
        XCTAssertTrue(read.completed)
    }

    func testDeadlineEventsFixture() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("spec/fixtures/eduvidual_extras.json"))
        let fixture = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let events = try XCTUnwrap(fixture["calendar"] as? [String: Any])
        let rows = try EduvidualDeadline.parseEvents(JSONSerialization.data(withJSONObject: XCTUnwrap(events["response"])))
        let expected = try XCTUnwrap(events["expected"] as? [[Any]])
        XCTAssertEqual(rows.count, expected.count)
        for (row, wanted) in zip(rows, expected) {
            XCTAssertEqual(row.id, wanted[0] as? Int)
            XCTAssertEqual([row.name, row.module, row.course], [wanted[1] as? String, wanted[2] as? String, wanted[3] as? String])
            XCTAssertEqual(Int(row.due.timeIntervalSince1970 * 1000), wanted[4] as? Int)
        }
        XCTAssertThrowsError(try EduvidualDeadline.parseEvents(Data(#"{"exception":"x"}"#.utf8)))
    }
}
