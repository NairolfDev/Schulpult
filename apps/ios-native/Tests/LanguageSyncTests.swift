import Foundation
import XCTest
@testable import SchulpultContract

final class LanguageSyncTests: XCTestCase {
    func testStampAndRemoteTie() {
        var state = LanguageSync.State()
        let first = state.prepare(.de, now: 500)
        XCTAssertEqual(first, .init(timestamp: 0, value: "\"de\""))
        let remote = LanguageSync.Entry(timestamp: 0, value: "\"en\"")
        XCTAssertEqual(LanguageSync.merge(local: first, remote: remote), remote)
        _ = state.finish(remote, fallback: .de)
        let edited = state.prepare(.system, now: 500)
        XCTAssertEqual(LanguageSync.merge(local: edited, remote: remote), edited)
        XCTAssertEqual(state.prepare(.system, now: 600), edited)
    }

    func testUnknownRemoteSurvivesUnchangedFallback() {
        var state = LanguageSync.State()
        let local = state.prepare(.de, now: 100)
        let remote = LanguageSync.Entry(timestamp: 50, value: "\"fr\"")
        let merged = LanguageSync.merge(local: local, remote: remote)
        XCTAssertEqual(state.finish(merged, fallback: .de), .de)
        let next = state.prepare(.de, now: 200)
        XCTAssertEqual(next, remote)
        XCTAssertNil(LanguageSync.commit(name: "settings", document: [:], merged: next, remote: remote))
    }

    func testFailedEditKeepsTimestampUntilSuccess() {
        var state = LanguageSync.State()
        _ = state.prepare(.de, now: 1)
        _ = state.finish(.init(timestamp: 10, value: "\"de\""), fallback: .de)
        let edit = state.prepare(.en, now: 100)
        // A fetch or commit failed, so finish is not called.
        XCTAssertEqual(state.prepare(.en, now: 300), edit)
        let remote = LanguageSync.Entry(timestamp: 200, value: "\"system\"")
        XCTAssertEqual(LanguageSync.merge(local: edit, remote: remote), remote)
        XCTAssertEqual(state.finish(remote, fallback: .en), .system)
    }
    func testWireAndPreconditions() throws {
        let remote = LanguageSync.Entry(timestamp: 100, value: "\"en\"")
        let local = LanguageSync.Entry(timestamp: 200, value: "\"de\"")
        let document: [String: Any] = ["updateTime": "2026-12-01T10:00:00Z", "fields": [
            "languageCode": ["mapValue": ["fields": ["t": ["integerValue": "100"], "v": ["stringValue": "\"en\""]]]],
            "themeMode": ["stringValue": "untouched"]
        ]]
        XCTAssertEqual(LanguageSync.read(document: document), remote)
        let request = try XCTUnwrap(LanguageSync.commit(name: "settings", document: document, merged: local, remote: remote))
        let writes = try XCTUnwrap(request["writes"] as? [[String: Any]])
        let update = try XCTUnwrap(writes[0]["update"] as? [String: Any])
        let fields = try XCTUnwrap(update["fields"] as? [String: Any])
        XCTAssertEqual(Set(fields.keys), ["languageCode"])
        XCTAssertEqual((writes[0]["updateMask"] as? [String: [String]])?["fieldPaths"], ["`languageCode`"])
        XCTAssertEqual((writes[0]["currentDocument"] as? [String: String])?["updateTime"], "2026-12-01T10:00:00Z")
        let create = try XCTUnwrap(LanguageSync.commit(name: "settings", document: [:], merged: local, remote: nil))
        let createWrites = try XCTUnwrap(create["writes"] as? [[String: Any]])
        XCTAssertEqual((createWrites[0]["currentDocument"] as? [String: Bool])?["exists"], false)
        XCTAssertNil(LanguageSync.commit(name: "settings", document: document, merged: remote, remote: remote))
    }

    func testUnknownAndTombstonePreserveLocalLanguage() {
        XCTAssertEqual(LanguageSync.language(from: .init(timestamp: 1, value: "\"fr\""), fallback: .de), .de)
        XCTAssertEqual(LanguageSync.language(from: .init(timestamp: 1, value: nil), fallback: .en), .en)
        XCTAssertEqual(LanguageSync.language(from: .init(timestamp: 1, value: "\"system\""), fallback: .de), .system)
        XCTAssertNil(LanguageSync.read(document: ["fields": ["languageCode": ["mapValue": ["fields": ["t": ["integerValue": "bad"], "v": ["nullValue": NSNull()]]]]]]))
    }
}
