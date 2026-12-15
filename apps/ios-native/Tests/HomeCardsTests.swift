import Foundation
import XCTest
@testable import SchulpultContract

final class HomeCardsTests: XCTestCase {
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Vienna")!; return c }

    func testOrderKeepsKnownAndAppendsMissing() {
        XCTAssertEqual(HomeCards.order(nil), HomeCards.ids)
        XCTAssertEqual(HomeCards.order(["messages", "now", "now", "xyz"]), ["messages", "now"] + HomeCards.ids.filter { $0 != "messages" && $0 != "now" })
        XCTAssertEqual(HomeCards.hidden(["exams", "exams", "foo", "news"]), ["exams", "news"])
        XCTAssertEqual(HomeCards.visible(order: ["exams", "now"], hidden: ["now", "day"]).first, .exams)
        XCTAssertFalse(HomeCards.visible(order: [], hidden: ["now", "day"]).contains(.now))
        XCTAssertEqual(HomeCards.ids, ["now", "day", "news", "absences", "exams", "changes", "homework", "eduvidual", "holidays", "messages"])
    }

    func testJsonTextRoundTripAndFlutterFormat() {
        XCTAssertEqual(HomeCards.decode(#"["now","day"]"#), ["now", "day"])
        XCTAssertEqual(HomeCards.decode("[]"), [])
        XCTAssertNil(HomeCards.decode("nope"))
        XCTAssertNil(HomeCards.decode(nil))
        XCTAssertEqual(HomeCards.decode(HomeCards.encode(["exams", "now"])), ["exams", "now"])
        XCTAssertEqual(HomeCards.encode([]), "[]")
    }

    func testContentOfCards() {
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 8, minute: 30))!
        func lesson(_ id: Int, _ start: Int, _ end: Int, _ subject: String, _ code: String? = nil, date: Int = 20261214) -> SchoolLesson {
            SchoolLesson(id: id, date: date, startTime: start, endTime: end, subject: subject, room: "R1", teacher: "", code: code)
        }
        var input = HomeInput()
        input.lessons = [lesson(1, 800, 850, "DBI"), lesson(2, 900, 950, "AM"), lesson(3, 1000, 1050, "E", "cancelled"), lesson(4, 800, 850, "SYP", "irregular", date: 20261215)]
        XCTAssertEqual(HomeContent.lines(.now, input, now: now, language: "de", calendar: calendar), ["Jetzt: DBI · R1 (bis 08:50)"])
        let later = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 8, minute: 55))!
        XCTAssertEqual(HomeContent.lines(.now, input, now: later, language: "en", calendar: calendar), ["Next: AM · R1 (09:00)"])
        let evening = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 18))!
        XCTAssertEqual(HomeContent.lines(.now, input, now: evening, language: "de", calendar: calendar), ["Heute keine weiteren Stunden."])
        XCTAssertEqual(HomeContent.lines(.day, input, now: now, language: "de", calendar: calendar).last, "10:00 E · R1 – entfällt")
        XCTAssertEqual(HomeContent.lines(.changes, input, now: now, language: "de", calendar: calendar), ["Entfall: E, 14.12. 10:00", "Änderung: SYP, 15.12. 08:00"])

        input.exams = [UntisModuleItem(id: "1-0", title: "SA", date: 20261218, details: [], subject: "DBI", startTime: 0, name: "Schularbeit"),
                       UntisModuleItem(id: "2-0", title: "Alt", date: 20261201, details: [], subject: "X", startTime: 0)]
        XCTAssertEqual(HomeContent.lines(.exams, input, now: now, language: "de", calendar: calendar), ["18.12. DBI – Schularbeit"])
        input.homework = [UntisModuleItem(id: "3-0", title: "AM", date: 20261216, details: ["Blatt 3\nzweite"], subject: "AM", startTime: 0, rawID: 3),
                          UntisModuleItem(id: "4-0", title: "E", date: 20261216, details: [], subject: "E", startTime: 0, rawID: 4)]
        input.homeworkDone = [4]
        XCTAssertEqual(HomeContent.lines(.homework, input, now: now, language: "de", calendar: calendar), ["16.12. AM: Blatt 3"])
        input.school.holidays = [SchoolHoliday(start: 20261224, end: 20270106)]
        XCTAssertEqual(HomeContent.lines(.holidays, input, now: now, language: "en", calendar: calendar), ["Next holidays: 24 Dec – 6 Jan"])
        XCTAssertEqual(HomeContent.lines(.absences, input, now: now, language: "de", calendar: calendar), [])
        input.absences = []
        XCTAssertEqual(HomeContent.lines(.absences, input, now: now, language: "de", calendar: calendar), ["Offen: 0 von 32 Stunden"])
        XCTAssertEqual(HomeContent.lines(.messages, input, now: now, language: "de", calendar: calendar), [])
        input.messages = [UntisMessage(id: 1, subject: "Hallo", isRead: false), UntisMessage(id: 2, subject: "Alt", isRead: true)]
        XCTAssertEqual(HomeContent.lines(.messages, input, now: now, language: "de", calendar: calendar), ["1 ungelesen", "Hallo"])
        XCTAssertEqual(HomeContent.lines(.news, input, now: now, language: "de", calendar: calendar), [])
    }
}
