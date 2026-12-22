import Foundation
import XCTest
@testable import SchulpultContract

final class NowStateTests: XCTestCase {
    private let today = 20261215

    private func lesson(_ id: Int, _ start: Int, _ end: Int, _ subject: String = "M", code: String? = nil, date: Int = 20261215) -> SchoolLesson {
        SchoolLesson(id: id, date: date, startTime: start, endTime: end, subject: subject, room: "112", teacher: "T", code: code)
    }

    private var day: [SchoolLesson] {
        [lesson(1, 800, 940, "DBI"), lesson(2, 955, 1045, "GGP"), lesson(3, 1045, 1135, "AM"), lesson(4, 1345, 1525, "SYP"),
         lesson(5, 800, 850, "POS", date: 20261216)]
    }

    func testRunningLesson() {
        guard case .running(let lesson, let left, let elapsed, let total, let next) = NowState.of(day, today: today, time: 1020) else { return XCTFail("läuft") }
        XCTAssertEqual([lesson.id, left, elapsed, total, next?.id], [2, 25, 25, 50, 3])
        XCTAssertEqual(NowState.of(day, today: today, time: 1020).progress, 0.5)
        XCTAssertEqual(NowState.of(day, today: today, time: 1020).minutes, 25)
    }

    func testTargetNamesWhatComesNext() {
        let text = NowText(language: "de")
        func target(_ time: Int, _ language: String = "de") -> String {
            NowText(language: language).target(NowState.of(day, today: today, time: time), today: today) { $0.subject }
        }
        XCTAssertEqual(target(1020), "bis AM in Raum 112")
        XCTAssertEqual(target(930), "bis zur Pause, danach GGP in Raum 112")
        XCTAssertEqual(target(1500), "bis Schulschluss")
        XCTAssertEqual(target(945), "frei bis GGP in Raum 112")
        XCTAssertEqual(target(1600), "Mittwoch, 08:00: POS in Raum 112")
        XCTAssertEqual(target(1020, "en"), "until AM in room 112")
        XCTAssertEqual(target(1600, "en"), "Wednesday, 08:00: POS in room 112")
        XCTAssertEqual(text.target(.free(next: nil), today: today) { $0.subject }, "")
        XCTAssertTrue(text.when(lesson(9, 800, 850, date: 20270107), today: today).hasSuffix("7. Januar, 08:00"))
        XCTAssertEqual(text.when(lesson(9, 800, 850), today: today), "08:00")
    }

    func testMarkerStandsInTheLessonOrInTheBreak() {
        let lessons = Array(day.prefix(4))
        XCTAssertNil(DayMarker.of(lessons, today: today, time: 759))
        XCTAssertEqual(DayMarker.of(lessons, today: today, time: 800), .inside(0))
        XCTAssertEqual(DayMarker.of(lessons, today: today, time: 945), .before(1))
        XCTAssertEqual(DayMarker.of(lessons, today: today, time: 1045), .inside(2))
        XCTAssertNil(DayMarker.of(lessons, today: today, time: 1525))
        XCTAssertNil(DayMarker.of(lessons, today: 20261216, time: 1000), "nur am heutigen Tag")
        XCTAssertNil(DayMarker.of([], today: today, time: 1000))
        let parallel = [lesson(1, 955, 1045, "D"), lesson(2, 955, 1045, "GGP", code: "cancelled")]
        XCTAssertEqual(DayMarker.of(parallel, today: today, time: 1000), .inside(0))
    }

    func testBeforeSchoolAndInBreaks() {
        for (time, id, minutes) in [(700, 1, 60), (759, 1, 1), (940, 2, 15), (1135, 4, 130)] {
            guard case .upcoming(let lesson, let value) = NowState.of(day, today: today, time: time) else { XCTFail("\(time)"); continue }
            XCTAssertEqual([lesson.id, value], [id, minutes], "\(time)")
            XCTAssertEqual(NowState.of(day, today: today, time: time).progress, 0)
        }
    }

    func testFreeAfterSchoolOnWeekendsAndInHolidays() {
        for (date, time, next) in [(today, 1525, 5), (today, 2359, 5), (20261213, 1000, 1)] as [(Int, Int, Int?)] {
            guard case .free(let lesson) = NowState.of(day, today: date, time: time) else { XCTFail("\(date) \(time)"); continue }
            XCTAssertEqual(lesson?.id, next)
        }
        guard case .free(let none) = NowState.of([], today: today, time: 1000) else { return XCTFail("leer") }
        XCTAssertNil(none)
        guard case .free(let past) = NowState.of(day, today: 20261220, time: 1000) else { return XCTFail("Ferien") }
        XCTAssertNil(past)
        XCTAssertNil(NowState.of([], today: today, time: 1000).minutes, "keine leere oder negative Zahl")
    }

    func testCancelledLessonsAreSkipped() {
        let parallel = [lesson(1, 955, 1045, "D", code: "cancelled"), lesson(2, 955, 1045, "GGP"), lesson(3, 1045, 1135, "AM", code: "cancelled")]
        guard case .running(let running, _, _, _, let next) = NowState.of(parallel, today: today, time: 1000) else { return XCTFail("läuft") }
        XCTAssertEqual(running.id, 2)
        XCTAssertNil(next)
        guard case .free = NowState.of([lesson(1, 955, 1045, code: "cancelled")], today: today, time: 1000) else { return XCTFail("alles entfällt") }
        guard case .free = NowState.of([lesson(1, 1000, 1000)], today: today, time: 1000) else { return XCTFail("Stunde ohne Länge") }
    }

    /// Gleichzeitige Stunden (eine entfällt) stehen nebeneinander, spätere bekommen wieder die ganze Breite.
    func testParallelLessonsGetTheirOwnLane() {
        let lessons = [lesson(3, 1045, 1135, "AM"), lesson(1, 955, 1045, "D", code: "cancelled"), lesson(2, 955, 1045, "GGP"), lesson(4, 800, 850, "E", date: 20261216)]
        let placed = WeekLanes.layout(lessons.filter { $0.date == today })
        XCTAssertEqual(placed.map { $0.lesson.id }, [1, 2, 3])
        XCTAssertEqual(placed.map { $0.lane }, [0, 1, 0])
        XCTAssertEqual(placed.map { $0.lanes }, [2, 2, 1])
        XCTAssertEqual(WeekLanes.most(lessons), 2)
        XCTAssertEqual(WeekLanes.most([]), 1)
    }

    func testTexts() {
        let de = NowText(language: "de"), en = NowText(language: "en")
        XCTAssertEqual(de.duration(25), "25 Minuten")
        XCTAssertEqual(de.duration(1), "1 Minute")
        XCTAssertEqual(en.duration(1), "1 minute")
        XCTAssertEqual(de.duration(125), "2 Std 5 min")
        XCTAssertEqual(en.duration(125), "2 h 5 min")
        XCTAssertEqual(de.duration(-3), "0 Minuten")
        XCTAssertEqual(de.left(25), "noch 25 Minuten")
        XCTAssertEqual(de.left(25, short: true), "noch 25 min")
        XCTAssertEqual(en.left(25, short: true), "25 min left")
        XCTAssertEqual(de.place(room: "112", teacher: "Bauer"), "Raum 112 bei Bauer")
        XCTAssertEqual(de.place(room: "", teacher: "Bauer"), "bei Bauer")
        XCTAssertEqual(en.place(room: "112", teacher: ""), "Room 112")
        XCTAssertEqual(de.place(room: "", teacher: ""), "")
    }
}
