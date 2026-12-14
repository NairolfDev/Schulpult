import Foundation
import XCTest
@testable import SchulpultContract

final class WatchStateTests: XCTestCase {
    private func payload(_ at: String, cleared: Bool? = nil, days: [WatchDay] = []) -> WatchPayload {
        WatchPayload(v: WatchPayload.version, at: at, lang: "de", profile: nil, days: days, abs: nil, exam: nil, due: nil, cleared: cleared)
    }

    private let t1 = "2026-12-14T10:00:00.000Z"
    private let t2 = "2026-12-14T10:05:00.000Z"
    private let t3 = "2026-12-14T10:10:00.000Z"

    func testClearedMarkerSurvivesEncodingAndIsOptionalOnTheWire() throws {
        let data = try JSONEncoder().encode(payload(t1, cleared: true))
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains("\"cleared\":true"))
        XCTAssertEqual(WatchPayload.decode(text)?.cleared, true)
        let plain = String(decoding: try JSONEncoder().encode(payload(t1)), as: UTF8.self)
        XCTAssertFalse(plain.contains("cleared"))
        XCTAssertNil(WatchPayload.decode(plain)?.cleared)
    }

    func testNewerSnapshotsReplaceAndOlderOnesAreIgnored() {
        let current = payload(t2)
        XCTAssertEqual(payload(t3).update(over: current, clearedAt: nil), .replace)
        XCTAssertEqual(payload(t1).update(over: current, clearedAt: nil), .ignore)
        XCTAssertEqual(payload(t2).update(over: current, clearedAt: nil), .ignore)
        XCTAssertEqual(payload(t1).update(over: nil, clearedAt: nil), .replace)
    }

    func testClearDeletesTheLocalCopyOnlyWhenItIsNewer() {
        let current = payload(t2)
        XCTAssertEqual(payload(t3, cleared: true).update(over: current, clearedAt: nil), .clear)
        XCTAssertEqual(payload(t3, cleared: true).update(over: nil, clearedAt: nil), .clear)
        XCTAssertEqual(payload(t1, cleared: true).update(over: current, clearedAt: nil), .ignore, "verspätetes Löschen eines älteren Stands")
    }

    func testStaleDataOfASignedOutProfileNeverReturns() throws {
        let clearedAt = try XCTUnwrap(WatchDate.parse(t2))
        XCTAssertEqual(payload(t1).update(over: nil, clearedAt: clearedAt), .ignore, "Stand vor dem Abmelden")
        XCTAssertEqual(payload(t2).update(over: nil, clearedAt: clearedAt), .ignore)
        XCTAssertEqual(payload(t3).update(over: nil, clearedAt: clearedAt), .replace, "neues Profil nach dem Abmelden")
        XCTAssertEqual(payload(t1, cleared: true).update(over: nil, clearedAt: clearedAt), .ignore)
    }
}
