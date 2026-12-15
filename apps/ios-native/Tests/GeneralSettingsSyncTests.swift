import Foundation
import XCTest
@testable import SchulpultContract

final class GeneralSettingsSyncTests: XCTestCase {
    private func defaults() -> [String: String] { GeneralSettingsSync.wire([:]) }

    func testDefaultsMatchFlutterAndDeviceOnlyKeysAreNeverSynced() {
        XCTAssertEqual(defaults()["remindBriefingMinutes"], "405")
        XCTAssertEqual(defaults()["remindEveningMinutes"], "1080")
        XCTAssertEqual(defaults()["remindExams"], "true")
        XCTAssertEqual(defaults()["homeCardOrder"], #"["now","day","news","absences","exams","changes","homework","eduvidual","holidays","messages"]"#)
        XCTAssertEqual(defaults()["homeHiddenCards"], "[]")
        for deviceOnly in ["calendarSync", "syncToWatch", "appLock", "appLockMinutes", "corsProxyUrl", "checkForUpdates", "backgroundSyncEnabled", "syncIntervalMinutes", "remindExcuse"] {
            XCTAssertFalse(GeneralSettingsSync.keys.contains(deviceOnly), deviceOnly)
        }
    }

    func testRemoteValuesAreValidatedClampedAndCanonical() {
        let entries: [String: LanguageSync.Entry] = [
            "remindBriefing": .init(timestamp: 5, value: "true"),
            "remindBriefingMinutes": .init(timestamp: 5, value: "99999"),
            "remindNextLessonLead": .init(timestamp: 5, value: "abc"),
            "remindExams": .init(timestamp: 5, value: "1"),
            "remindExamDays": .init(timestamp: 5, value: "3.0"),
            "homeCardOrder": .init(timestamp: 5, value: #"["messages","bogus","now"]"#),
            "homeHiddenCards": .init(timestamp: 5, value: #"["exams","bogus"]"#),
            "remindHomework": .init(timestamp: 5, value: nil),
        ]
        var local = defaults()
        local["remindNextLessonLead"] = "10"
        local["remindHomework"] = "false"
        let result = GeneralSettingsSync.settings(from: entries, fallback: local)
        XCTAssertEqual(result["remindBriefing"], "true")
        XCTAssertEqual(result["remindBriefingMinutes"], "1439")
        XCTAssertEqual(result["remindNextLessonLead"], "10", "unlesbar: lokal bleibt")
        XCTAssertEqual(result["remindExams"], "true", "nur true/false gelten")
        XCTAssertEqual(result["remindExamDays"], "3")
        XCTAssertEqual(Array((HomeCards.decode(result["homeCardOrder"]) ?? []).prefix(2)), ["messages", "now"])
        XCTAssertEqual(HomeCards.decode(result["homeCardOrder"])?.count, 10)
        XCTAssertEqual(result["homeHiddenCards"], #"["exams"]"#)
        XCTAssertEqual(result["remindHomework"], "false", "Tombstone: lokal bleibt")
    }

    func testFirstRunWritesAtZeroThenOnlyChangesGetNewTimestamp() {
        var state = GeneralSettingsSync.State()
        let first = state.prepare(defaults(), now: 500)
        XCTAssertTrue(first.values.allSatisfy { $0.timestamp == 0 })
        let remote: [String: LanguageSync.Entry] = ["remindExams": .init(timestamp: 3, value: "false")]
        let merged = GeneralSettingsSync.merge(local: first, remote: remote)
        XCTAssertEqual(merged["remindExams"]?.value, "false")
        let applied = state.finish(merged, fallback: defaults())
        XCTAssertEqual(applied["remindExams"], "false")
        var edited = applied
        edited["homeHiddenCards"] = #"["news"]"#
        let mine = state.prepare(edited, now: 900)
        XCTAssertEqual(mine["homeHiddenCards"], .init(timestamp: 900, value: #"["news"]"#))
        XCTAssertEqual(mine["remindExams"]?.timestamp, 3)
        XCTAssertEqual(state.prepare(edited, now: 1500)["homeHiddenCards"]?.timestamp, 900, "Fehlschlag: Zeitstempel bleibt")
    }

    func testReadsFlutterDocumentAndWritesOnlyChangedOwnedFields() throws {
        let document: [String: Any] = ["updateTime": "2026-12-01T10:00:00Z", "fields": [
            "homeCardOrder": ["mapValue": ["fields": ["t": ["integerValue": "100"], "v": ["stringValue": #"["messages","now"]"#]]]],
            "themeMode": ["mapValue": ["fields": ["t": ["integerValue": "100"], "v": ["stringValue": "\"dark\""]]]],
            "calendarSync": ["mapValue": ["fields": ["t": ["integerValue": "100"], "v": ["stringValue": "true"]]]],
        ]]
        let remote = GeneralSettingsSync.read(document: document)
        XCTAssertEqual(Set(remote.keys), ["homeCardOrder"])
        var state = GeneralSettingsSync.State()
        var local = defaults()
        local["remindBriefing"] = "true"
        _ = state.prepare(defaults(), now: 1)
        _ = state.finish([:], fallback: defaults())
        let mine = state.prepare(local, now: 200)
        let merged = GeneralSettingsSync.merge(local: mine, remote: remote)
        let changes = GeneralSettingsSync.changes(merged: merged, remote: remote)
        XCTAssertEqual(changes["remindBriefing"]?.value, "true")
        XCTAssertNil(changes["homeCardOrder"], "entfernter Wert mit neuerem Zeitstempel bleibt")
        XCTAssertNil(changes["themeMode"])
        XCTAssertNil(changes["calendarSync"])
        let request = try XCTUnwrap(SettingsWire.commit(name: "settings", document: document, changes: changes))
        let write = try XCTUnwrap((request["writes"] as? [[String: Any]])?.first)
        XCTAssertTrue(((write["updateMask"] as? [String: [String]])?["fieldPaths"] ?? []).allSatisfy { !$0.contains("themeMode") && !$0.contains("calendarSync") })
    }
}

final class GeneralSettingsStoreTests: XCTestCase {
    func testReadFallsBackToDefaultsAndApplyWritesTypedValues() throws {
        let name = "test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertEqual(GeneralSettingsStore.read(defaults), GeneralSettingsSync.wire([:]))
        defaults.set(15, forKey: "remindNextLessonLead")
        defaults.set("kaputt", forKey: "homeCardOrder")
        XCTAssertEqual(GeneralSettingsStore.read(defaults)["remindNextLessonLead"], "15")
        XCTAssertEqual(GeneralSettingsStore.read(defaults)["homeCardOrder"], GeneralSettingsSync.wire([:])["homeCardOrder"])
        GeneralSettingsStore.apply(["remindBriefing": "true", "remindEveningMinutes": "1200", "homeHiddenCards": #"["news","x"]"#, "remindExamDays": "oops"], to: defaults)
        XCTAssertEqual(defaults.object(forKey: "remindBriefing") as? Bool, true)
        XCTAssertEqual(defaults.object(forKey: "remindEveningMinutes") as? Int, 1200)
        XCTAssertEqual(defaults.string(forKey: "homeHiddenCards"), #"["news"]"#)
        XCTAssertNil(defaults.object(forKey: "remindExamDays"))
    }
}
