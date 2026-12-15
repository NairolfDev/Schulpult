import Foundation
import XCTest
@testable import SchulpultContract

final class DisplayOptionsTests: XCTestCase {
    private func lesson(_ id: Int, _ start: Int, _ end: Int, subject: String = "M", room: String = "R1", code: String? = nil, date: Int = 20261214) -> SchoolLesson {
        SchoolLesson(id: id, date: date, startTime: start, endTime: end, subject: subject, room: room, teacher: "T", code: code)
    }

    func testMergeJoinsDoubleLessonsOnlyWhenIdentical() {
        let input = [lesson(3, 945, 1035), lesson(1, 800, 850), lesson(2, 850, 940), lesson(4, 1035, 1125, room: "R2"),
                     lesson(5, 1130, 1220, subject: "E"), lesson(6, 800, 850, date: 20261215), lesson(7, 850, 940, code: "cancelled", date: 20261215)]
        let merged = DisplayOptions.merge(input, enabled: true)
        XCTAssertEqual(merged.map(\.id), [1, 4, 5, 6, 7])
        XCTAssertEqual(merged[0].endTime, 1035, "800 bis 850, 850 bis 940 und 945 bis 1035 (Lücke 5 Minuten)")
        XCTAssertEqual(DisplayOptions.merge(input, enabled: false).map(\.id), [1, 2, 3, 4, 5, 6, 7])
        XCTAssertEqual(DisplayOptions.merge([lesson(1, 800, 850), lesson(2, 910, 1000)], enabled: true).count, 2, "20 Minuten Lücke")
    }

    func testPeriodLabel() {
        let grid = [TimegridSlot(start: 480, end: 530), TimegridSlot(start: 530, end: 580), TimegridSlot(start: 585, end: 635)]
        XCTAssertEqual(DisplayOptions.periodLabel(lesson(1, 800, 850), grid: grid), "1")
        XCTAssertEqual(DisplayOptions.periodLabel(lesson(1, 800, 940), grid: grid), "1–2")
        XCTAssertEqual(DisplayOptions.periodLabel(lesson(1, 945, 1035), grid: grid), "3")
        XCTAssertNil(DisplayOptions.periodLabel(lesson(1, 1500, 1550), grid: grid))
        XCTAssertNil(DisplayOptions.periodLabel(lesson(1, 800, 850), grid: []))
    }

    func testPastAndAccent() {
        XCTAssertTrue(DisplayOptions.isPast(lesson(1, 800, 850), today: 20261214, time: 850))
        XCTAssertFalse(DisplayOptions.isPast(lesson(1, 800, 850), today: 20261214, time: 849))
        XCTAssertTrue(DisplayOptions.isPast(lesson(1, 800, 850, date: 20261213), today: 20261214, time: 0))
        XCTAssertEqual(DisplayOptions.accent("blue", dark: false), 0x2563EB)
        XCTAssertEqual(DisplayOptions.accent("teal", dark: true), 0x2DD4BF)
        XCTAssertNil(DisplayOptions.accent("system", dark: false))
        XCTAssertNil(DisplayOptions.accent("violet", dark: false))
    }

    func testNewsSnapshotRoundTripPerProfile() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = TimetableCache(directory: directory)
        let saved = Date(timeIntervalSince1970: 50)
        cache.saveNews([UntisNewsItem(subject: "Hitzefrei", text: "<p>Ab 12</p>")], day: 20261214, server: "s", school: "S", username: "a", at: saved)
        let loaded = TimetableCache(directory: directory).loadNews(server: "s", school: "S", username: "a")
        XCTAssertEqual(loaded?.items, [UntisNewsItem(subject: "Hitzefrei", text: "<p>Ab 12</p>")])
        XCTAssertEqual(loaded?.day, 20261214)
        XCTAssertEqual(loaded?.savedAt, saved)
        XCTAssertNil(cache.loadNews(server: "s", school: "S", username: "b"))
        cache.clear(server: "s", school: "S", username: "a")
        XCTAssertNil(cache.loadNews(server: "s", school: "S", username: "a"))
    }
}
