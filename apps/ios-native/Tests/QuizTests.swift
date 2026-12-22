import Foundation
import XCTest
@testable import SchulpultContract

final class QuizTests: XCTestCase {
    func testGateFixture() throws {
        let block = Superschul.block("quizGate")
        XCTAssertEqual(QuizGate.nativeTypes, Set(try XCTUnwrap(block["nativeTypes"] as? [String])))
        XCTAssertEqual(QuizGate.nativeRules, Set(try XCTUnwrap(block["nativeRules"] as? [String])))
        for item in try XCTUnwrap(block["cases"] as? [[String: Any]]) {
            let got = QuizGate.of(types: item["qtypes"] as? [String] ?? [], rules: item["rules"] as? [String] ?? [], can: item["can"] as? Bool ?? false,
                                  prevent: item["prevent"] as? [String] ?? [])
            XCTAssertEqual(got.rawValue, item["expected"] as? String, "\(item)")
        }
    }

    func testAccessTypesAndTimes() throws {
        let access = try QuizModels.access(Data(#"{"canattempt":true,"preventaccessreasons":[],"activerulenames":["quizaccess_password"],"accessrules":["<b>Passwort nötig</b>"]}"#.utf8))
        XCTAssertTrue(access.can && access.needsPassword)
        XCTAssertEqual(access.descriptions, ["Passwort nötig"])
        XCTAssertThrowsError(try QuizModels.access(Data("{}".utf8)))
        XCTAssertEqual(try QuizModels.types(Data(#"{"questiontypes":["essay"]}"#.utf8)), ["essay"])
        XCTAssertEqual(try QuizModels.endTime(Data(#"{"endtime":1791900000}"#.utf8)), Date(timeIntervalSince1970: 1_791_900_000))
        XCTAssertNil(try QuizModels.endTime(Data(#"{"endtime":0}"#.utf8)))
        XCTAssertNil(try QuizModels.endTime(Data("{}".utf8)))
    }

    func testQuizzesAndAttempts() throws {
        let quizzes = try QuizModels.quizzes(Data(#"{"quizzes":[{"id":30,"coursemodule":102,"name":"Wiederholung","intro":"<p>Kapitel 3</p>","timeopen":1791900000,"timeclose":0,"timelimit":900,"attempts":2,"grade":10,"navmethod":"sequential"},{"name":"ohne Kennung"}]}"#.utf8))
        XCTAssertEqual(quizzes.count, 1)
        XCTAssertEqual(quizzes[0].timeLimitMinutes, 15)
        XCTAssertTrue(quizzes[0].sequential)
        XCTAssertNil(quizzes[0].closes)
        let attempts = try QuizModels.attempts(Data(#"{"attempts":[{"id":8,"attempt":2,"state":"inprogress","timestart":1791900500,"currentpage":1},{"id":7,"attempt":1,"state":"finished","sumgrades":7.5}]}"#.utf8))
        XCTAssertEqual(attempts.map(\.id), [7, 8])
        XCTAssertEqual(attempts.map(\.isOpen), [false, true])
        XCTAssertEqual(attempts[1].page, 1)
    }

    func testPageSummaryAndReview() throws {
        let page = try QuizModels.page(Data(#"{"attempt":{"id":8,"attempt":1,"state":"inprogress"},"nextpage":-1,"questions":[{"slot":1,"type":"essay","number":1,"html":"<p>A</p>"},{"slot":2,"type":"ddwtos","html":"B"},{"slot":3,"type":"essay","html":"C","blockedbyprevious":true}]}"#.utf8), page: 0)
        XCTAssertEqual(page.next, -1)
        XCTAssertEqual(page.questions.map(\.isNative), [true, false, false])
        let rows = try QuizModels.summary(Data(#"{"questions":[{"slot":1,"type":"essay","number":1,"state":"todo","status":"Bisher nicht beantwortet","page":0},{"slot":2,"type":"essay","number":2,"state":"complete"},{"slot":3,"type":"description","state":"todo"}]}"#.utf8))
        XCTAssertEqual(rows.map(\.open), [true, false])
        let review = try QuizModels.review(Data(#"{"grade":"8.5","additionaldata":[{"title":"Feedback","content":"<p>Gut</p>"},{"title":"leer","content":""}],"questions":[]}"#.utf8))
        XCTAssertEqual(review.grade, "8.5")
        XCTAssertEqual(review.notes.map(\.html), ["Gut"])
        XCTAssertEqual(try QuizModels.processed(Data(#"{"state":"finished"}"#.utf8)), "finished")
        XCTAssertThrowsError(try QuizModels.processed(Data("{}".utf8)))
        XCTAssertThrowsError(try QuizModels.validateSaved(Data(#"{"status":false}"#.utf8)))
    }

    func testServerTime() {
        XCTAssertEqual(QuizModels.serverTime("Tue, 13 Oct 2026 14:00:00 GMT"), Date(timeIntervalSince1970: 1_791_900_000))
        XCTAssertNil(QuizModels.serverTime("gestern"))
    }

    func testRequestFields() {
        let answers = [QuizField(name: "q9:1_:sequencecheck", value: "1"), QuizField(name: "q9:1_answer", value: "ä")]
        XCTAssertEqual(QuizModels.saveFields(attempt: 8, answers: answers, password: nil),
                       ["attemptid": "8", "data[0][name]": "q9:1_:sequencecheck", "data[0][value]": "1", "data[1][name]": "q9:1_answer", "data[1][value]": "ä"])
        let finish = QuizModels.processFields(attempt: 8, answers: [], finish: true, timeUp: true, password: "geheim")
        XCTAssertEqual(finish, ["attemptid": "8", "finishattempt": "1", "timeup": "1", "preflightdata[0][name]": "quizpassword", "preflightdata[0][value]": "geheim"])
        XCTAssertEqual(QuizModels.processFields(attempt: 8, answers: [], finish: false, timeUp: false, password: "")["finishattempt"], "0")
    }

    // MARK: Zusammenführen

    private func fields(_ answer: String, sequence: String = "1", question: Int = 1) -> [QuizField] {
        [QuizField(name: "q9:\(question)_:sequencecheck", value: sequence), QuizField(name: "q9:\(question)_answer", value: answer)]
    }

    func testDraftReplacesOnlyWhatNobodyElseChanged() {
        let draft = QuizDraft(answers: fields("neu") + fields("mein", question: 2), base: fields("alt") + fields("alt", question: 2))
        let merged = draft.merged(onto: fields("alt") + fields("im Browser", question: 2))
        XCTAssertEqual(merged.restore, [QuizField(name: "q9:1_answer", value: "neu")])
        XCTAssertTrue(merged.conflict)
        let same = draft.merged(onto: fields("neu", sequence: "4") + fields("mein", question: 2))
        XCTAssertTrue(same.restore.isEmpty)
        XCTAssertFalse(same.conflict)
    }

    func testAnUnclearSaveCountsAsOwn() {
        let draft = QuizDraft(answers: fields("dritte"), base: fields("erste"), sent: fields("zweite"))
        XCTAssertEqual(draft.merged(onto: fields("zweite")).restore.map(\.value), ["dritte"])
        XCTAssertTrue(draft.merged(onto: fields("fremd")).conflict)
    }
}
