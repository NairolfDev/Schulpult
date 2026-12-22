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

    func testLookIsOptionalAndUnknownFallsBackToLinie() throws {
        var chosen = payload(t1)
        chosen.look = "heft"
        let text = String(decoding: try JSONEncoder().encode(chosen), as: UTF8.self)
        XCTAssertEqual(WatchPayload.decode(text)?.look, "heft")
        let old = String(decoding: try JSONEncoder().encode(payload(t1)), as: UTF8.self)
        XCTAssertFalse(old.contains("look"), "wie von einer älteren iPhone-Version")
        let decoded = try XCTUnwrap(WatchPayload.decode(old))
        XCTAssertEqual(Look.of(decoded.look), .linie)
        XCTAssertEqual(Look.of(WatchPayload.decode(text.replacingOccurrences(of: "heft", with: "purple"))?.look), .linie)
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

final class WatchDaysTests: XCTestCase {
    private func lesson(_ id: Int, _ start: Int, _ end: Int, _ subject: String = "DBI", date: Int = 20261215, code: String? = nil) -> SchoolLesson {
        SchoolLesson(id: id, date: date, startTime: start, endTime: end, subject: subject, room: "R1", teacher: "T", code: code)
    }

    func testDoubleLessonsAreMergedForTheWatchLikeFlutter() {
        let input = [lesson(2, 855, 945), lesson(1, 800, 850), lesson(3, 1000, 1050, "AM")]
        let merged = WatchPayload.days(from: input, merge: true)
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged[0].lessons.map(\.s), ["2026-12-15T08:00", "2026-12-15T10:00"])
        XCTAssertEqual(merged[0].lessons[0].e, "2026-12-15T09:45")
        XCTAssertEqual(WatchPayload.days(from: input, merge: false)[0].lessons.count, 3)
    }

    func testParallelGroupLessonsCollapseAndCancelledStaysSeparate() {
        let input = [lesson(1, 800, 850), lesson(2, 800, 850), lesson(3, 800, 850, code: "cancelled")]
        let rows = WatchPayload.days(from: input, merge: true)[0].lessons
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows.map(\.state), [.normal, .cancelled])
    }

    func testWatchGetsAtMostSevenDaysAndSkipsBrokenTimes() {
        let input = (0..<9).map { lesson($0, 800, 850, date: 20261201 + $0) } + [lesson(99, 900, 900, date: 20261101)]
        let days = WatchPayload.days(from: input, merge: true)
        XCTAssertEqual(days.count, 7)
        XCTAssertEqual(days[0].date, "2026-11-01")
        XCTAssertTrue(days[0].lessons.isEmpty)
    }

    func testLongTeacherNamesAndDisplayFlags() {
        let long = SchoolLesson(id: 1, date: 20261215, startTime: 800, endTime: 850, subject: "M", room: "", teacher: "MUS", code: nil, teacherLong: "Muster")
        XCTAssertEqual(DisplayOptions.teacher(long, long: true), "Muster")
        XCTAssertEqual(DisplayOptions.teacher(long, long: false), "MUS")
        XCTAssertEqual(DisplayOptions.teacher(lesson(1, 800, 850), long: true), "T")
        XCTAssertTrue(DisplayOptions.usesAmoled(setting: true, dark: true))
        XCTAssertFalse(DisplayOptions.usesAmoled(setting: true, dark: false))
        XCTAssertTrue(DisplayOptions.motionReduced(setting: false, system: true))
        XCTAssertFalse(DisplayOptions.motionReduced(setting: false, system: false))
    }

    func testTimetableParserKeepsTeacherLongName() throws {
        let json = #"{"result":[{"id":1,"date":20261215,"startTime":800,"endTime":850,"su":[{"name":"M"}],"te":[{"name":"MUS","longname":"Muster"}]}]}"#
        let lessons = try SchoolModels.lessons(from: Data(json.utf8))
        XCTAssertEqual(lessons.first?.teacherLong, "Muster")
    }
}
