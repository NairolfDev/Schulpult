import Foundation
import XCTest
@testable import SchulpultContract

final class UntisWritingTests: XCTestCase {
    func testInboxFixture() throws {
        let block = Superschul.block("untisMessages")
        let list = UntisMessages.sorted(try UntisMessages.inbox(Superschul.data(block["response"])))
        let got = list.map { ["id": $0.id, "subject": $0.subject, "needsConfirmation": $0.needsConfirmation ?? false, "read": $0.isRead, "canReply": $0.canReply ?? false] as [String: Any] }
        XCTAssertEqual(got as NSArray, block["expected"] as? NSArray)
        XCTAssertEqual(list.last?.sender, "Huber")
        XCTAssertEqual(list.last?.hasAttachments, true)
    }

    func testMessageInBothListsStillNeedsConfirmation() throws {
        let data = Data(#"{"incomingMessages":[{"id":4}],"readConfirmationMessages":[{"id":4}]}"#.utf8)
        XCTAssertEqual(try UntisMessages.inbox(data).map(\.needsConfirmation), [true])
    }

    func testOldCacheStillDecodes() throws {
        let old = Data(#"[{"id":4,"subject":"A","sender":"B","body":"C","isRead":true,"fullLoaded":true,"hasAttachments":true,"attachments":[{"id":1,"name":"a","url":""}]}]"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode([UntisMessage].self, from: old).first?.canReply, nil)
        let lesson = Data(#"{"id":1,"date":20261222,"startTime":800,"endTime":850,"subject":"D","room":"1","teacher":"H"}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(SchoolLesson.self, from: lesson).classes)
    }

    func testOpenedReadsHistoryAndStoredFiles() throws {
        let data = Data(#"{"content":"Hallo","isReplyAllowed":true,"attachments":[{"name":"alt.pdf"}],"storageAttachments":[{"id":"a-1","name":"plan.pdf"},{"id":"../x","name":"b.pdf"}],"replyHistory":[{"id":3,"sender":{"displayName":"Anna"},"content":"Danke","sentDateTime":"2026-12-14T09:00:00"}]}"#.utf8)
        let message = try UntisMessages.opened(data, UntisMessage(id: 1))
        XCTAssertEqual(message.attachments.map(\.name), ["alt.pdf", "plan.pdf", "b.pdf"])
        XCTAssertEqual(message.attachments.map(\.storageID), [nil, "a-1", nil], "Kennungen gehen in einen Pfad ein")
        XCTAssertEqual(message.history?.map(\.sender), ["Anna"])
        XCTAssertEqual(message.canReply, true)
    }

    func testMergeTakesFreshConfirmationState() {
        var before = UntisMessage(id: 1, body: "Voll", isRead: true, fullLoaded: true)
        before.needsConfirmation = true
        var fresh = UntisMessage(id: 1)
        fresh.needsConfirmation = false
        fresh.canReply = true
        let merged = UntisMessages.merge(fresh: [fresh], previous: [before])
        XCTAssertEqual(merged.first?.body, "Voll")
        XCTAssertEqual(merged.first?.needsConfirmation, false)
        XCTAssertEqual(merged.first?.canReply, true)
    }

    func testPermissionsFixture() throws {
        for name in ["student", "readOnly"] {
            let item = try XCTUnwrap(Superschul.block("untisPermissions")[name] as? [String: Any])
            let got = try UntisMessagePermissions.parse(Superschul.data(item["response"]))
            XCTAssertEqual(["canWrite": got.canWrite, "showSent": got.showSent, "showDrafts": got.showDrafts] as NSDictionary, item["expected"] as? NSDictionary)
        }
        let student = try XCTUnwrap(Superschul.block("untisPermissions")["student"] as? [String: Any])
        let rules = try UntisMessagePermissions.parse(Superschul.data(student["response"]))
        XCTAssertEqual(rules.maxFileCount, 5)
        XCTAssertEqual(rules.maxFileSize, 26_214_400)
    }

    func testAttachmentLimits() {
        let rules = UntisMessagePermissions(canWrite: true, showSent: true, showDrafts: false, maxFileSize: 3, maxFileCount: 1)
        func file(_ name: String, _ size: Int) -> UntisFile { UntisFile(name: name, data: Data(count: size)) }
        XCTAssertNil(rules.problem(with: [file("a.pdf", 3)]))
        XCTAssertNil(rules.problem(with: []))
        XCTAssertEqual(rules.problem(with: [file("a.pdf", 1), file("b.pdf", 1)]), .tooMany)
        XCTAssertEqual(rules.problem(with: [file("a.pdf", 4)]), .tooLarge)
        XCTAssertEqual(rules.problem(with: [file("../a", 1)]), .invalid)
        XCTAssertEqual(rules.problem(with: [file("a.pdf", 0)]), .invalid)
    }

    func testRecipientsFixture() throws {
        let block = Superschul.block("untisRecipients")
        let got = try UntisRecipient.parse(Superschul.data(block["response"]))
        XCTAssertEqual(got.map { ["type": $0.type, "userId": $0.userId, "name": $0.name, "detail": $0.detail] as [String: Any] } as NSArray, block["expected"] as? NSArray)
    }

    func testSendAndReplyFixture() throws {
        let send = Superschul.block("untisSend")
        let draft = UntisMessageDraft(subject: "Frage", content: "Wann ist der Test?", recipients: [UntisRecipient(type: "TEACHER", userId: 5, name: "Huber", detail: "")])
        XCTAssertEqual(try Superschul.json(UntisWrite.sendBody(draft)), send["body"] as? NSDictionary)
        XCTAssertEqual(UntisWrite.sendPath, send["path"] as? String)
        let reply = Superschul.block("untisReply")
        XCTAssertEqual(try Superschul.json(UntisWrite.replyBody(subject: "Wandertag", content: "Danke!")), reply["body"] as? NSDictionary)
        XCTAssertEqual(try Superschul.json(UntisWrite.replyBody(subject: "Re: Wandertag", content: "Danke!")), reply["body"] as? NSDictionary)
        XCTAssertEqual(UntisWrite.replyPath(11), reply["path"] as? String)
    }

    func testMultipartUsesTheFixtureFields() throws {
        let send = Superschul.block("untisSend")
        let json = Data("{}".utf8)
        let text = String(decoding: UntisWrite.multipart(json, files: [UntisFile(name: "a\"b\r\n.pdf", data: Data("xyz".utf8))], boundary: "B"), as: UTF8.self)
        XCTAssertTrue(text.contains("name=\"\(try XCTUnwrap(send["multipartJsonField"] as? String))\""))
        XCTAssertTrue(text.contains("name=\"\(try XCTUnwrap(send["multipartFileField"] as? String))\"; filename=\"a%22b.pdf\""))
        XCTAssertTrue(text.contains("\r\n\r\nxyz\r\n--B--\r\n"))
    }

    func testDraftIsCompleteOnlyWithRecipientSubjectAndText() {
        var draft = UntisMessageDraft(subject: "A", content: "B")
        XCTAssertFalse(draft.isComplete(reply: false))
        XCTAssertTrue(draft.isComplete(reply: true))
        draft.recipients = [UntisRecipient(type: "TEACHER", userId: 5, name: "Huber", detail: "")]
        XCTAssertTrue(draft.isComplete(reply: false))
        draft.content = " \n"
        XCTAssertFalse(draft.isComplete(reply: false))
    }

    func testAttachmentTargetIsHTTPSAndCarriesNoSession() throws {
        let data = Data(#"{"downloadUrl":"https://files.example/a?sig=1","additionalHeaders":[{"key":"x-amz-meta","value":"1"},{"key":"Cookie","value":"x"},{"key":"X-Untis-Cookie","value":"x"},{"key":"Host","value":"x"}]}"#.utf8)
        let target = try UntisFile.target(data)
        XCTAssertEqual(target.headers, ["x-amz-meta": "1"])
        XCTAssertEqual(target.request.url?.absoluteString, "https://files.example/a?sig=1")
        XCTAssertNil(target.request.value(forHTTPHeaderField: "Cookie"))
        XCTAssertNil(target.request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertFalse(target.request.httpShouldHandleCookies)
        for bad in [#"{"downloadUrl":"http://files.example/a"}"#, #"{"downloadUrl":"https://u:p@files.example/a"}"#, "{}", "<html>"] {
            XCTAssertThrowsError(try UntisFile.target(Data(bad.utf8)), bad)
        }
    }

    func testWriteOutcomeNeverCallsAnUnansweredWriteFailed() {
        XCTAssertEqual(UntisWrite.Outcome.of(status: 200), .done)
        XCTAssertEqual(UntisWrite.Outcome.of(status: 204), .done)
        XCTAssertEqual(UntisWrite.Outcome.of(status: 401), .notSent)
        XCTAssertEqual(UntisWrite.Outcome.of(status: 403), .forbidden)
        XCTAssertEqual(UntisWrite.Outcome.of(status: 404), .forbidden)
        XCTAssertEqual(UntisWrite.Outcome.of(status: 400), .notSent)
        XCTAssertEqual(UntisWrite.Outcome.of(status: 502), .unknown)
        XCTAssertEqual(UntisWrite.Outcome.of(status: nil), .unknown)
    }

    func testReadAnswersHTMLIsNotOffered() {
        XCTAssertEqual(UntisAnswer.of(status: 200, body: Data("{}".utf8)), .ok)
        XCTAssertEqual(UntisAnswer.of(status: 200, body: Data()), .ok)
        XCTAssertEqual(UntisAnswer.of(status: 200, body: Data("\n <!DOCTYPE html>".utf8)), .unavailable)
        XCTAssertEqual(UntisAnswer.of(status: 401, body: Data()), .renew)
        XCTAssertEqual(UntisAnswer.of(status: 403, body: Data()), .forbidden)
        XCTAssertEqual(UntisAnswer.of(status: 404, body: Data()), .unavailable)
        XCTAssertEqual(UntisAnswer.of(status: 500, body: Data()), .failed, "ein Serverfehler heißt nie „nicht freigegeben“")
    }

    func testSentListNamesRecipientsAndConfirmsAnUncertainMessage() throws {
        let data = Data(#"{"sentMessages":[{"id":4,"subject":"Frage","recipientPersons":[{"displayName":"Huber"}],"sentDateTime":"2026-12-14T08:00:00"}]}"#.utf8)
        let sent = try UntisMessages.sent(data)
        XCTAssertEqual(sent.map(\.sender), ["Huber"])
        let time = try XCTUnwrap(sent[0].sentDateTime)
        XCTAssertTrue(UntisMessages.contains(sent, subject: " Frage ", since: time.addingTimeInterval(-60)))
        XCTAssertFalse(UntisMessages.contains(sent, subject: "Frage", since: time.addingTimeInterval(60)), "eine ältere gleichnamige Nachricht zählt nicht")
        XCTAssertFalse(UntisMessages.contains(sent, subject: "Andere", since: time))
    }
}
