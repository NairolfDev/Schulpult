import CryptoKit
import Foundation
import XCTest
@testable import SchulpultContract

final class EduvidualFilesTests: XCTestCase {
    private let offers: Set<String> = [EduvidualFileStatus.saveFunction, EduvidualFileStatus.submitFunction]

    private func read(state: String = "draft", files: [(String, Int)] = [("a.pdf", 3)], extraConfigs: String = "",
                      drafts: Int = 1, statement: Int = 0, functions: Set<String>? = nil, canEdit: Bool = true) throws -> EduvidualFileStatus {
        let assignments = #"{"courses":[{"id":7,"assignments":[{"id":41,"submissiondrafts":\#(drafts),"requiresubmissionstatement":\#(statement),"submissionstatement":"<p>Mine</p>","configs":[{"subtype":"assignsubmission","plugin":"file","name":"enabled","value":"1"}\#(extraConfigs)]}]}]}"#
        let list = files.map { #"{"filename":"\#($0.0)","filesize":\#($0.1),"fileurl":"https://www.eduvidual.at/pluginfile.php/9/assignsubmission_file/submission_files/1/\#($0.0)?forcedownload=1"}"# }.joined(separator: ",")
        let status = #"{"lastattempt":{"canedit":\#(canEdit),"cansubmit":true,"submission":{"id":19,"attemptnumber":0,"status":"\#(state)","plugins":[{"type":"file","fileareas":[{"area":"submission_files","files":[\#(list)]}]}]}}}"#
        return try EduvidualFileStatus.parse(assignmentData: Data(assignments.utf8), statusData: Data(status.utf8), courseID: 7,
                                             assignmentID: 41, functions: functions ?? offers)
    }

    func testParseReadsFilesLimitsAndPermissions() throws {
        let status = try read(extraConfigs: #",{"subtype":"assignsubmission","plugin":"file","name":"maxfilesubmissions","value":"3"},{"subtype":"assignsubmission","plugin":"file","name":"maxsubmissionsizebytes","value":"1000"}"#)
        XCTAssertEqual(status.files.map(\.name), ["a.pdf"])
        XCTAssertEqual(status.files.first?.size, 3)
        XCTAssertEqual(status.maxFileCount, 3)
        XCTAssertEqual(status.maxFileSize, 1000)
        XCTAssertTrue(status.canEdit)
        XCTAssertTrue(status.canSubmit)
        let defaults = try read()
        XCTAssertEqual(defaults.maxFileCount, 20)
        XCTAssertEqual(defaults.maxFileSize, 5 * 1024 * 1024)
        let huge = try read(extraConfigs: #",{"subtype":"assignsubmission","plugin":"file","name":"maxfilesubmissions","value":"99"},{"subtype":"assignsubmission","plugin":"file","name":"maxsubmissionsizebytes","value":"99999999"}"#)
        XCTAssertEqual(huge.maxFileCount, 20)
        XCTAssertEqual(huge.maxFileSize, 5 * 1024 * 1024)
    }

    func testEditingAndSubmissionNeedDraftsFunctionsAndDraftState() throws {
        XCTAssertFalse(try read(drafts: 0).canEdit)
        XCTAssertFalse(try read(drafts: 0).canSubmit)
        XCTAssertFalse(try read(functions: []).canEdit)
        XCTAssertFalse(try read(functions: [EduvidualFileStatus.saveFunction]).canSubmit)
        XCTAssertFalse(try read(state: "submitted").canEdit)
        XCTAssertFalse(try read(state: "submitted").canSubmit)
        XCTAssertFalse(try read(canEdit: false).canEdit)
        XCTAssertFalse(try read(state: "new", files: []).canSubmit, "ohne Dateien gibt es nichts abzugeben")
        XCTAssertTrue(try read(state: "new", files: []).canEdit)
        XCTAssertFalse(try read(statement: 1).statementText?.isEmpty ?? true)
    }

    func testValidateChecksNamesLimitsAndKnownFiles() throws {
        let status = try read(files: [("a.pdf", 3), ("b.pdf", 4)],
                              extraConfigs: #",{"subtype":"assignsubmission","plugin":"file","name":"maxfilesubmissions","value":"2"},{"subtype":"assignsubmission","plugin":"file","name":"maxsubmissionsizebytes","value":"100"}"#)
        XCTAssertTrue(status.validate(keep: ["a.pdf"], added: [("c.pdf", 100)]))
        XCTAssertFalse(status.validate(keep: [], added: []), "leere Liste")
        XCTAssertFalse(status.validate(keep: ["a.pdf", "b.pdf"], added: [("c.pdf", 1)]), "zu viele Dateien")
        XCTAssertFalse(status.validate(keep: ["a.pdf"], added: [("a.pdf", 1)]), "doppelter Name")
        XCTAssertFalse(status.validate(keep: ["fremd.pdf"], added: []), "unbekannte behaltene Datei")
        XCTAssertFalse(status.validate(keep: [], added: [("c.pdf", 101)]), "zu groß")
        XCTAssertFalse(status.validate(keep: [], added: [("c.pdf", 0)]), "leere Datei")
        XCTAssertFalse(status.validate(keep: [], added: [("../c", 1)]), "Pfadtrenner")
        for bad in ["", ".", "..", "a/b", "a\\b", "a\u{0}b", String(repeating: "x", count: 256)] {
            XCTAssertFalse(EduvidualFileStatus.validName(bad), bad)
        }
        XCTAssertTrue(EduvidualFileStatus.validName("Übung 1.pdf"))
    }

    func testTokenOnlyGoesToTheEduvidualHostOverHTTPS() {
        let url = EduvidualFileStatus.downloadURL("https://eduvidual.at/pluginfile.php/1/a.pdf?forcedownload=1&token=old#x", token: "t")
        XCTAssertEqual(url?.absoluteString, "https://eduvidual.at/webservice/pluginfile.php/1/a.pdf?forcedownload=1&token=t")
        XCTAssertEqual(EduvidualFileStatus.downloadURL("https://www.eduvidual.at/webservice/pluginfile.php/1/a", token: "t")?.absoluteString,
                       "https://www.eduvidual.at/webservice/pluginfile.php/1/a?token=t")
        for bad in ["http://www.eduvidual.at/pluginfile.php/1/a", "https://evil.example/pluginfile.php/1/a",
                    "https://www.eduvidual.at.evil.example/pluginfile.php/1/a", "https://user:pw@www.eduvidual.at/pluginfile.php/1/a",
                    "https://www.eduvidual.at:8443/pluginfile.php/1/a", "https://www.eduvidual.at/other.php", "not a url"] {
            XCTAssertNil(EduvidualFileStatus.downloadURL(bad, token: "t"), bad)
        }
    }

    func testUploadBodyAndResponse() throws {
        let body = EduvidualFileStatus.uploadBody(token: "tok", files: [("a\"b.txt", Data("AAA".utf8)), ("c.txt", Data([0, 255]))], boundary: "B")
        let text = String(decoding: body, as: UTF8.self)
        XCTAssertTrue(text.contains("name=\"token\"\r\n\r\ntok\r\n"))
        XCTAssertTrue(text.contains("name=\"filearea\"\r\n\r\ndraft\r\n"))
        XCTAssertTrue(text.contains("name=\"itemid\"\r\n\r\n0\r\n"))
        XCTAssertTrue(text.contains("name=\"file_1\"; filename=\"a%22b.txt\""))
        XCTAssertTrue(text.contains("name=\"file_2\"; filename=\"c.txt\""))
        XCTAssertTrue(text.hasSuffix("--B--\r\n"))
        let ok = Data(#"[{"component":"user","filearea":"draft","itemid":55,"filename":"a.txt"},{"component":"user","filearea":"draft","itemid":55,"filename":"b.txt"}]"#.utf8)
        XCTAssertEqual(try EduvidualFileStatus.parseUpload(ok, names: ["a.txt", "b.txt"]), 55)
        XCTAssertThrowsError(try EduvidualFileStatus.parseUpload(ok, names: ["a.txt"]))
        XCTAssertThrowsError(try EduvidualFileStatus.parseUpload(ok, names: ["b.txt", "a.txt"]))
        XCTAssertThrowsError(try EduvidualFileStatus.parseUpload(Data(#"{"error":"x","errorcode":"y"}"#.utf8), names: ["a.txt"]))
        XCTAssertThrowsError(try EduvidualFileStatus.parseUpload(Data(#"[{"component":"user","filearea":"draft","itemid":0,"filename":"a.txt"}]"#.utf8), names: ["a.txt"]))
        XCTAssertThrowsError(try EduvidualFileStatus.parseUpload(Data(#"[{"component":"user","filearea":"draft","itemid":5,"filename":"a.txt"},{"component":"user","filearea":"draft","itemid":6,"filename":"b.txt"}]"#.utf8), names: ["a.txt", "b.txt"]))
    }

    func testRequestFieldsMatchTheContract() {
        XCTAssertEqual(EduvidualFileStatus.saveFields(assignmentID: 2, itemID: 7), ["assignmentid": "2", "plugindata[files_filemanager]": "7"])
        XCTAssertNil(EduvidualFileStatus.saveFields(assignmentID: 2, itemID: 7)["plugindata[onlinetext_editor][text]"])
        XCTAssertEqual(EduvidualFileStatus.submitFields(assignmentID: 2, acceptStatement: true), ["assignmentid": "2", "acceptsubmissionstatement": "1"])
    }

    func testConfirmationRequiresTheExactServerState() throws {
        let draft = try read(files: [("a.pdf", 3), ("b.pdf", 5)])
        XCTAssertTrue(draft.confirmsDraft(files: [("b.pdf", 5), ("a.pdf", 3)]))
        XCTAssertFalse(draft.confirmsDraft(files: [("a.pdf", 3)]))
        XCTAssertFalse(draft.confirmsDraft(files: [("a.pdf", 3), ("b.pdf", 6)]))
        XCTAssertFalse(try read(state: "submitted").confirmsDraft(files: [("a.pdf", 3)]))
        let submitted = try read(state: "submitted", files: [("a.pdf", 3)])
        XCTAssertTrue(submitted.confirmsSubmission(of: try read(files: [("a.pdf", 3)])))
        XCTAssertFalse(submitted.confirmsSubmission(of: try read(files: [("a.pdf", 4)])))
        XCTAssertFalse(try read(files: [("a.pdf", 3)]).confirmsSubmission(of: try read(files: [("a.pdf", 3)])), "nur der Zustand submitted zählt")
    }

    // MARK: Entwürfe

    private func makeStore(_ key: SymmetricKey = EduvidualDraftStore.makeKey()) -> (EduvidualDraftStore, URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return (EduvidualDraftStore(directory: directory, key: key), directory)
    }

    func testDraftRoundTripIsEncryptedOnDisk() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let draft = EduvidualDraft(text: "Geheimer Satz", files: [.init(name: "a.pdf", data: Data("PDF-INHALT".utf8))], removed: ["b.pdf"], savedAt: Date(timeIntervalSince1970: 5))
        XCTAssertTrue(store.save(draft, profile: "p", account: "alice", assignment: 41, kind: "files"))
        XCTAssertEqual(store.load(profile: "p", account: "alice", assignment: 41, kind: "files"), draft)
        let raw = try Data(contentsOf: directory.appendingPathComponent("p").appendingPathComponent("a41-files.draft"))
        XCTAssertNil(raw.range(of: Data("Geheimer Satz".utf8)))
        XCTAssertNil(raw.range(of: Data("PDF-INHALT".utf8)))
    }

    func testDraftIsIsolatedByAccountKeyKindAndAssignment() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let draft = EduvidualDraft(text: "x", savedAt: Date())
        store.save(draft, profile: "p", account: "alice", assignment: 41, kind: "text")
        XCTAssertNil(store.load(profile: "p", account: "alice", assignment: 41, kind: "files"))
        XCTAssertNil(store.load(profile: "p", account: "alice", assignment: 42, kind: "text"))
        XCTAssertNil(store.load(profile: "q", account: "alice", assignment: 41, kind: "text"))
        XCTAssertNil(store.load(profile: "p", account: "bob", assignment: 41, kind: "text"), "anderes Konto liest nichts")
        XCTAssertNil(store.load(profile: "p", account: "alice", assignment: 41, kind: "text"), "der fremde Zugriff hat den Entwurf verworfen")
        store.save(draft, profile: "p", account: "alice", assignment: 41, kind: "text")
        let other = EduvidualDraftStore(directory: directory, key: EduvidualDraftStore.makeKey())
        XCTAssertNil(other.load(profile: "p", account: "alice", assignment: 41, kind: "text"), "falscher Schlüssel")
    }

    func testTamperedDraftIsDiscardedAndEmptyDraftRemovesTheFile() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        store.save(EduvidualDraft(text: "x", savedAt: Date()), profile: "p", account: "a", assignment: 1, kind: "text")
        let url = directory.appendingPathComponent("p").appendingPathComponent("a1-text.draft")
        var raw = try Data(contentsOf: url)
        raw[raw.count - 1] ^= 1
        try raw.write(to: url)
        XCTAssertNil(store.load(profile: "p", account: "a", assignment: 1, kind: "text"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        store.save(EduvidualDraft(text: "x", savedAt: Date()), profile: "p", account: "a", assignment: 1, kind: "text")
        XCTAssertTrue(store.save(EduvidualDraft(text: nil, savedAt: Date()), profile: "p", account: "a", assignment: 1, kind: "text"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    /// Nach der Abgabe verschwinden alle Seiten dieses Versuchs, sonst nichts.
    func testDiscardAllRemovesOnlyThisAttempt() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let draft = EduvidualDraft(text: "x", savedAt: Date())
        for (id, kind) in [(5, "quiz-0"), (5, "quiz-1"), (5, "text"), (51, "quiz-0")] { store.save(draft, profile: "p", account: "a", assignment: id, kind: kind) }
        store.discardAll(profile: "p", assignment: 5, kindPrefix: "quiz-")
        XCTAssertNil(store.load(profile: "p", account: "a", assignment: 5, kind: "quiz-0"))
        XCTAssertNil(store.load(profile: "p", account: "a", assignment: 5, kind: "quiz-1"))
        XCTAssertNotNil(store.load(profile: "p", account: "a", assignment: 5, kind: "text"))
        XCTAssertNotNil(store.load(profile: "p", account: "a", assignment: 51, kind: "quiz-0"))
    }

    func testDraftSizeLimitAndProfileClear() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let big = EduvidualDraft(text: nil, files: [.init(name: "a", data: Data(count: EduvidualDraftStore.maximumBytes + 1))], savedAt: Date())
        XCTAssertFalse(store.save(big, profile: "p", account: "a", assignment: 1, kind: "files"))
        store.save(EduvidualDraft(text: "x", savedAt: Date()), profile: "p", account: "a", assignment: 1, kind: "text")
        store.save(EduvidualDraft(text: "y", savedAt: Date()), profile: "p", account: "a", assignment: 2, kind: "text")
        store.save(EduvidualDraft(text: "z", savedAt: Date()), profile: "q", account: "a", assignment: 1, kind: "text")
        try store.clear(profile: "p")
        try store.clear(profile: "p")
        XCTAssertNil(store.load(profile: "p", account: "a", assignment: 1, kind: "text"))
        XCTAssertNil(store.load(profile: "p", account: "a", assignment: 2, kind: "text"))
        XCTAssertEqual(store.load(profile: "q", account: "a", assignment: 1, kind: "text")?.text, "z")
    }
}
