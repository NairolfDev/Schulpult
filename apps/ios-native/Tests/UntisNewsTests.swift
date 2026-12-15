import Foundation
import XCTest
@testable import SchulpultContract

final class UntisNewsTests: XCTestCase {
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Vienna")!; return c }

    func testParsesFlutterShapesAndDropsEmptyItems() throws {
        let wrapped = Data(#"{"data":{"messagesOfDay":[{"subject":"Hitzefrei","text":"<p>Ab 12 Uhr</p>"},{"subject":" ","text":""},{"subject":"","text":"nur Text"}]}}"#.utf8)
        XCTAssertEqual(try UntisNews.parse(wrapped), [UntisNewsItem(subject: "Hitzefrei", text: "<p>Ab 12 Uhr</p>"), UntisNewsItem(subject: "", text: "nur Text")])
        XCTAssertEqual(try UntisNews.parse(Data(#"[{"subject":"A"}]"#.utf8)).count, 1)
        XCTAssertEqual(try UntisNews.parse(Data(#"{"messages":[{"subject":"B"}]}"#.utf8)).first?.subject, "B")
        XCTAssertEqual(try UntisNews.parse(Data(#"{"items":[{"text":"C"}]}"#.utf8)).first?.text, "C")
        XCTAssertEqual(try UntisNews.parse(Data(#"{"other":1}"#.utf8)), [])
        XCTAssertThrowsError(try UntisNews.parse(Data("kein json".utf8)))
    }

    func testNewsCardShowsOnlyTodaysNewsAsPlainText() {
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 8))!
        var input = HomeInput()
        input.news = [UntisNewsItem(subject: "Hitzefrei", text: "<p>Ab 12 Uhr</p><p>Bitte Wasser mitnehmen</p>"), UntisNewsItem(subject: "Neuigkeiten", text: "Nur Text")]
        XCTAssertEqual(HomeContent.lines(.news, input, now: now, language: "de", calendar: calendar), [], "Tag nicht geladen")
        input.newsDay = 20261213
        XCTAssertEqual(HomeContent.lines(.news, input, now: now, language: "de", calendar: calendar), [], "Neuigkeiten von gestern")
        input.newsDay = 20261214
        XCTAssertEqual(HomeContent.lines(.news, input, now: now, language: "de", calendar: calendar),
                       ["Hitzefrei", "Ab 12 Uhr\nBitte Wasser mitnehmen", "Nur Text"], "Betreff wie der Kartentitel entfällt")
        input.news = []
        XCTAssertEqual(HomeContent.lines(.news, input, now: now, language: "de", calendar: calendar), [])
    }
}
