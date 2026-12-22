import Foundation
import XCTest
@testable import SchulpultContract

final class UntisMessagesTests: XCTestCase {
    func testInboxIncludesReadConfirmationMessagesOnce() throws {
        let data = Data(#"{"incomingMessages":[{"id":4,"subject":"A"}],"readConfirmationMessages":[{"id":9,"subject":"Bitte bestätigen"},{"id":4,"subject":"A"}]}"#.utf8)
        XCTAssertEqual(try UntisMessages.inbox(data).map(\.id), [4, 9])
        XCTAssertEqual(try UntisMessages.inbox(Data(#"{"readConfirmationMessages":[{"id":9}]}"#.utf8)).map(\.id), [9])
    }

    func testInboxParsesFlutterTestResponse() throws {
        let data = Data(#"{"incomingMessages":[{"id":4,"subject":"Stundenplan","sender":{"displayName":"Direktion"},"contentPreview":"Update verfügbar","isRead":true}]}"#.utf8)
        let message = try XCTUnwrap(UntisMessages.inbox(data).first)
        XCTAssertEqual(message.id, 4)
        XCTAssertEqual(message.sender, "Direktion")
        XCTAssertEqual(message.body, "Update verfügbar")
        XCTAssertTrue(message.isRead)
        XCTAssertFalse(message.fullLoaded)
    }

    func testInboxVariantsAndFieldNames() throws {
        let wrapped = Data(#"{"data":{"messages":[{"id":"7","subject":"A","sender":"Frau X","isMessageRead":false,"sentDateTime":"2026-12-14T08:30:00Z","attachments":[{"id":1,"fileName":"a.pdf","src":"https://x.example/a.pdf"}]},{"id":0}]}}"#.utf8)
        let list = try UntisMessages.inbox(wrapped)
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list[0].id, 7)
        XCTAssertEqual(list[0].sender, "Frau X")
        XCTAssertFalse(list[0].isRead)
        XCTAssertTrue(list[0].hasAttachments)
        XCTAssertEqual(list[0].attachments.first?.name, "a.pdf")
        XCTAssertEqual(list[0].sentDateTime, ISO8601DateFormatter().date(from: "2026-12-14T08:30:00Z"))
        XCTAssertEqual(try UntisMessages.inbox(Data("[]".utf8)), [])
        XCTAssertEqual(try UntisMessages.inbox(Data(#"{"other":1}"#.utf8)), [])
        XCTAssertThrowsError(try UntisMessages.inbox(Data("5".utf8)))
    }

    func testOpenedKeepsListFieldsAndMarksRead() throws {
        let current = UntisMessage(id: 4, subject: "S", sender: "D", body: "Vorschau", isRead: false)
        let opened = try UntisMessages.opened(Data(#"{"content":"<p>Voll</p>","attachments":[{"name":"b.pdf"}]}"#.utf8), current)
        XCTAssertEqual(opened.subject, "S")
        XCTAssertEqual(opened.body, "<p>Voll</p>")
        XCTAssertTrue(opened.isRead && opened.fullLoaded && opened.hasAttachments)
        let bare = try UntisMessages.opened(Data("{}".utf8), current)
        XCTAssertEqual(bare.body, "Vorschau")
        XCTAssertTrue(bare.isRead)
    }

    func testSortNewestFirstUndatedLast() {
        let a = UntisMessage(id: 1, sentDateTime: Date(timeIntervalSince1970: 100))
        let b = UntisMessage(id: 2, sentDateTime: Date(timeIntervalSince1970: 200))
        let c = UntisMessage(id: 3)
        XCTAssertEqual(UntisMessages.sorted([c, a, b]).map(\.id), [2, 1, 3])
    }

    func testMergeKeepsOpenedTextAndLocalRead() {
        var opened = UntisMessage(id: 1, body: "Voll", isRead: true, fullLoaded: true)
        opened.hasAttachments = true
        let previous = [opened, UntisMessage(id: 2, isRead: true)]
        let fresh = [UntisMessage(id: 1, body: "Vorschau", isRead: false), UntisMessage(id: 2, body: "neu", isRead: false), UntisMessage(id: 3)]
        let merged = UntisMessages.merge(fresh: fresh, previous: previous)
        XCTAssertEqual(merged.map(\.id), [1, 2, 3])
        XCTAssertEqual(merged[0].body, "Voll")
        XCTAssertTrue(merged[0].isRead)
        XCTAssertEqual(merged[1].body, "neu")
        XCTAssertTrue(merged[1].isRead)
        XCTAssertEqual(UntisMessages.unreadCount(merged), 1)
    }

    func testPlainTextConvertsHtml() {
        let html = "<p>Hallo&nbsp;Welt &amp; Co</p><ul><li>Eins</li><li>Zwei</li></ul>Zeile<br/>Ende <a href=\"https://s.example/x\">Link</a>"
        XCTAssertEqual(UntisMessages.plainText(html), "Hallo Welt & Co\n• Eins\n• Zwei\nZeile\nEnde Link (https://s.example/x)")
        XCTAssertEqual(UntisMessages.plainText("<a href=\"https://s.example\">https://s.example</a>"), "https://s.example")
        XCTAssertEqual(UntisMessages.plainText("a &lt;b&gt;"), "a <b>")
    }

    func testAttachmentOnlyOpensHttps() {
        XCTAssertNotNil(UntisMessageAttachment(url: "https://a.example/f.pdf").openableURL)
        XCTAssertNil(UntisMessageAttachment(url: "http://a.example/f.pdf").openableURL)
        XCTAssertNil(UntisMessageAttachment(url: "javascript:alert(1)").openableURL)
        XCTAssertNil(UntisMessageAttachment(url: "").openableURL)
    }
}

final class UntisMessageCacheTests: XCTestCase {
    func testInboxIsStoredPerAccountAndClearedWithIt() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = TimetableCache(directory: directory)
        let saved = Date(timeIntervalSince1970: 50)
        cache.saveMessages([UntisMessage(id: 1, subject: "A", body: "Text", fullLoaded: true)], server: "s.example", school: "S", username: "alice", at: saved)
        let loaded = cache.loadMessages(server: "s.example", school: "S", username: "alice")
        XCTAssertEqual(loaded?.messages.first?.body, "Text")
        XCTAssertEqual(loaded?.savedAt, saved)
        XCTAssertNil(cache.loadMessages(server: "s.example", school: "S", username: "bob"))
        cache.clear(server: "s.example", school: "S", username: "alice")
        XCTAssertNil(cache.loadMessages(server: "s.example", school: "S", username: "alice"))
    }
}
