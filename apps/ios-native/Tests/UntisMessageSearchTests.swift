import XCTest
@testable import SchulpultContract

final class UntisMessageSearchTests: XCTestCase {
    func testSearchFindsWebUntisMessagesBySubjectSenderAndPlainBody() {
        let unread = UntisMessage(id: 5, subject: "Elternsprechtag", sender: "Direktion", body: "<p>Anmeldung bis <b>Freitag</b></p>", isRead: false)
        let read = UntisMessage(id: 6, subject: "Elternsprechtag", sender: "Sekretariat", body: "Raumplan", isRead: true)
        let sources = SearchSources(untisMessages: [read, unread])
        let bySubject = SearchIndex.search("eltern", sources, today: 0)
        XCTAssertEqual(bySubject.map(\.kind), [.message, .message])
        XCTAssertEqual(bySubject.first?.id, "7:untis-5", "ungelesene zuerst")
        XCTAssertTrue(bySubject.allSatisfy(\.isUntisMessage))
        XCTAssertEqual(bySubject.first?.subtitle, "Direktion")
        XCTAssertEqual(SearchIndex.search("sekretariat", sources, today: 0).map(\.id), ["7:untis-6"])
        XCTAssertEqual(SearchIndex.search("freitag", sources, today: 0).map(\.id), ["7:untis-5"], "HTML-Tags stören die Suche nicht")
        XCTAssertTrue(SearchIndex.search("<b>", sources, today: 0).isEmpty)
    }

    func testEduvidualMessagesAreNotUntisMessages() {
        let moodle = MoodleNotification(id: 5, subject: "Elternsprechtag", text: "Kurs", created: nil, read: false)
        let hits = SearchIndex.search("eltern", SearchSources(messages: [moodle], untisMessages: [UntisMessage(id: 5, subject: "Elternsprechtag")]), today: 0)
        XCTAssertEqual(Set(hits.map(\.id)), ["7:5", "7:untis-5"])
        XCTAssertEqual(hits.filter(\.isUntisMessage).count, 1)
    }

    func testMessagesWithoutSubjectUseTheText() {
        let hits = SearchIndex.search("stundenplan", SearchSources(untisMessages: [UntisMessage(id: 1, body: "<p>Stundenplan neu</p>")]), today: 0)
        XCTAssertEqual(hits.first?.title, "Stundenplan neu")
    }
}
