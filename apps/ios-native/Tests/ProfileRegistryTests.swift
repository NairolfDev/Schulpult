import Foundation
import XCTest
@testable import SchulpultContract

final class ProfileRegistryTests: XCTestCase {
    func testAddSwitchRemove() {
        var registry = ProfileRegistry()
        let a = registry.upsert(server: "s.example", school: "A", username: "alice")
        let b = registry.upsert(server: " S.example ", school: "B", username: "bob")
        XCTAssertEqual(registry.entries.count, 2)
        XCTAssertEqual(registry.active, b)
        XCTAssertTrue(registry.activate(a.id))
        XCTAssertFalse(registry.activate("p_unknown"))
        XCTAssertEqual(registry.active, a)
        // Gleiches Profil erneut: keine Dublette.
        registry.upsert(server: "S.example", school: "A", username: "ALICE")
        XCTAssertEqual(registry.entries.count, 2)
        XCTAssertEqual(registry.remove(b.id), b)
        XCTAssertEqual(registry.entries, [registry.entries[0]])
        XCTAssertEqual(registry.active?.school, "A")
        XCTAssertNil(registry.remove(b.id))
        _ = registry.remove(a.id)
        XCTAssertNil(registry.activeId)
        XCTAssertTrue(registry.entries.isEmpty)
    }

    func testRemovingActivePicksRemainingAndStorePersists() {
        let suite = UserDefaults(suiteName: UUID().uuidString)!
        let store = ProfileRegistryStore(defaults: suite)
        var registry = ProfileRegistry()
        let a = registry.upsert(server: "s", school: "A", username: "a")
        registry.upsert(server: "s", school: "B", username: "b")
        registry.remove(registry.activeId!)
        XCTAssertEqual(registry.activeId, a.id)
        store.save(registry)
        XCTAssertEqual(store.load(), registry)
        XCTAssertEqual(ProfileRegistryStore(defaults: UserDefaults(suiteName: UUID().uuidString)!).load(), ProfileRegistry())
    }
}
