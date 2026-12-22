import Foundation
import XCTest
@testable import SchulpultContract

/// Spielt den Ablauf ohne Netz: Ereignis hinein, Aufträge heraus.
final class QuizRunTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_791_900_000)
    private var end: Date { start.addingTimeInterval(900) }

    private func fields(_ answer: String, sequence: String = "1") -> [QuizField] {
        [QuizField(name: "q9:1_:sequencecheck", value: sequence), QuizField(name: "q9:1_answer", value: answer)]
    }
    private func page(_ number: Int, next: Int = 1, state: String = "inprogress") -> QuizPage {
        QuizPage(attempt: QuizAttempt(id: 8, number: 1, state: state, started: start, finished: nil, points: nil, page: number), page: number, next: next, questions: [])
    }
    private func draft(_ answer: String, base: String = "", sent: String? = nil) -> QuizDraft {
        QuizDraft(answers: fields(answer), base: fields(base), sent: sent.map { fields($0) })
    }

    /// Versuch mit offener Seite 0 und leerer Antwort.
    private func running(limit: Bool = false, sequential: Bool = false) -> QuizRun {
        var run = QuizRun(attempt: 8, page: 0, sequential: sequential, end: limit ? end : nil)
        XCTAssertEqual(run.handle(.opened, now: start), [.load(0)])
        XCTAssertEqual(run.handle(.pageLoaded(page(0)), now: start), [])
        XCTAssertEqual(run.handle(.rendered(server: fields(""), draft: nil), now: start), [])
        XCTAssertEqual(run.phase, .answering)
        return run
    }

    private func writes(_ effects: [QuizRun.Effect]) -> Int {
        effects.filter { if case .save = $0 { return true }; if case .process = $0 { return true }; return false }.count
    }

    func testInputIsStoredAtOnceAndSavedAfterThePause() {
        var run = running()
        XCTAssertEqual(run.handle(.input(fields("a")), now: start), [.store(page: 0, draft("a")), .scheduleSave])
        XCTAssertFalse(run.saved)
        XCTAssertEqual(run.handle(.saveDue, now: start), [.save(fields("a"))])
        XCTAssertEqual(run.handle(.written(state: nil), now: start), [.forget(page: 0)])
        XCTAssertTrue(run.saved)
        XCTAssertEqual(run.handle(.saveDue, now: start), [], "nichts Neues, nichts zu senden")
    }

    func testNeverTwoWritesAtOnce() {
        var run = running()
        _ = run.handle(.input(fields("a")), now: start)
        _ = run.handle(.saveDue, now: start)
        _ = run.handle(.input(fields("ab")), now: start)
        XCTAssertEqual(run.handle(.saveDue, now: start), [])
        XCTAssertEqual(run.handle(.go(1), now: start), [], "wartet auf das laufende Sichern")
        let effects = run.handle(.written(state: nil), now: start)
        XCTAssertEqual(writes(effects), 1)
        XCTAssertEqual(effects.last, .process(fields("ab"), finish: false, timeUp: false))
        XCTAssertEqual(run.handle(.written(state: "inprogress"), now: start), [.forget(page: 0), .load(1)])
    }

    func testSequentialAllowsOnlyTheNextPage() {
        var run = running(sequential: true)
        XCTAssertEqual(run.handle(.go(2), now: start), [])
        XCTAssertFalse(run.canGoBack)
        XCTAssertEqual(run.handle(.go(1), now: start), [.process(fields(""), finish: false, timeUp: false)])
        _ = run.handle(.written(state: "inprogress"), now: start)
        _ = run.handle(.pageLoaded(page(1, next: -1)), now: start)
        _ = run.handle(.rendered(server: fields(""), draft: nil), now: start)
        XCTAssertEqual(run.handle(.go(0), now: start), [])
    }

    func testSubmitNeedsTheOverviewAndHappensOnce() {
        var run = running()
        XCTAssertEqual(run.handle(.submit, now: start), [], "ohne Übersicht keine Abgabe")
        _ = run.handle(.overview, now: start)
        XCTAssertEqual(run.handle(.written(state: "inprogress"), now: start), [.forget(page: 0), .loadSummary])
        let rows = [QuizSummaryRow(id: 1, number: "1", page: 0, status: "", open: true)]
        _ = run.handle(.summaryLoaded(rows), now: start)
        XCTAssertEqual(run.phase, .summary)
        XCTAssertEqual(run.rows, rows)
        XCTAssertEqual(run.handle(.submit, now: start), [.process([], finish: true, timeUp: false)])
        XCTAssertEqual(run.handle(.submit, now: start), [])
        XCTAssertEqual(run.handle(.written(state: "finished"), now: start), [.forgetAll, .loadReview])
        XCTAssertEqual(run.phase, .closed)
        XCTAssertEqual(run.handle(.tick, now: end), [])
    }

    // MARK: Review Focus 1: Netz weg

    func testNetworkLossKeepsAnswersAndSavesOnceAfterReconnect() {
        var run = running()
        _ = run.handle(.input(fields("a")), now: start)
        _ = run.handle(.saveDue, now: start)
        XCTAssertEqual(run.handle(.writeFailed(.network), now: start), [.store(page: 0, draft("a", sent: "a"))])
        XCTAssertEqual(run.notice, .offline)
        XCTAssertEqual(run.phase, .answering, "weiterschreiben geht")
        XCTAssertEqual(run.handle(.input(fields("ab")), now: start), [.store(page: 0, draft("ab", sent: "a")), .scheduleSave])
        // Vor dem nächsten Schreiben wird gelesen.
        XCTAssertEqual(run.handle(.saveDue, now: start), [.compare(0)])
        XCTAssertEqual(run.handle(.compareFailed(.network), now: start), [])
        XCTAssertEqual(run.notice, .offline)
        XCTAssertEqual(run.handle(.online, now: start), [.compare(0)])
        XCTAssertEqual(run.handle(.online, now: start), [], "nur eine Prüfung")
        // Das erste Sichern war angekommen: nur der Rest geht hinaus.
        let effects = run.handle(.compared(fields("a")), now: start)
        XCTAssertEqual(effects.last, .save(fields("ab")))
        XCTAssertEqual(writes(effects), 1)
        XCTAssertNil(run.notice)
        XCTAssertEqual(run.handle(.written(state: nil), now: start), [.forget(page: 0)])
        XCTAssertEqual(run.handle(.online, now: start), [])
    }

    func testAnArrivedSaveIsNotSentAgain() {
        var run = running()
        _ = run.handle(.input(fields("a")), now: start)
        _ = run.handle(.saveDue, now: start)
        _ = run.handle(.writeFailed(.network), now: start)
        _ = run.handle(.online, now: start)
        XCTAssertEqual(run.handle(.compared(fields("a")), now: start), [.forget(page: 0)])
        XCTAssertTrue(run.saved)
    }

    func testAPageChangeThatArrivedGetsFreshNumbers() {
        var run = running()
        _ = run.handle(.input(fields("a")), now: start)
        _ = run.handle(.go(1), now: start)
        _ = run.handle(.writeFailed(.network), now: start)
        XCTAssertEqual(run.phase, .answering)
        _ = run.handle(.retry, now: start)
        XCTAssertEqual(run.handle(.compared(fields("a", sequence: "2")), now: start), [.forget(page: 0), .load(0)])
    }

    func testUnclearSubmitIsCheckedAndNeverRepeated() {
        var run = running()
        _ = run.handle(.overview, now: start)
        _ = run.handle(.written(state: "inprogress"), now: start)
        _ = run.handle(.summaryLoaded([]), now: start)
        _ = run.handle(.submit, now: start)
        XCTAssertEqual(run.handle(.writeFailed(.network), now: start), [.readStatus])
        XCTAssertEqual(run.phase, .uncertain)
        XCTAssertEqual(run.handle(.statusFailed, now: start), [])
        XCTAssertEqual(run.handle(.online, now: start), [.readStatus])
        var arrived = run
        XCTAssertEqual(arrived.handle(.status(state: "finished", end: nil), now: start), [.forgetAll, .loadReview])
        XCTAssertEqual(run.handle(.status(state: "inprogress", end: nil), now: start), [.loadSummary], "nicht angekommen: Der Nutzer entscheidet")
        XCTAssertEqual(run.notice, .notSubmitted)
    }

    func testDraftSurvivesRestart() {
        var run = QuizRun(attempt: 8, page: 0, sequential: false, end: nil)
        _ = run.handle(.opened, now: start)
        _ = run.handle(.pageLoaded(page(0)), now: start)
        XCTAssertEqual(run.handle(.rendered(server: fields(""), draft: draft("a")), now: start), [.restore([QuizField(name: "q9:1_answer", value: "a")])])
        XCTAssertEqual(run.handle(.input(fields("")), now: start), [], "vor dem Einsetzen zählt keine Eingabe")
        XCTAssertEqual(run.handle(.restored(fields("a")), now: start), [.store(page: 0, draft("a")), .scheduleSave])
        XCTAssertEqual(run.handle(.saveDue, now: start), [.save(fields("a"))])
    }

    func testOfflineStartWaitsAndContinues() {
        var run = QuizRun(attempt: 8, page: 0, sequential: false, end: nil)
        _ = run.handle(.opened, now: start)
        XCTAssertEqual(run.handle(.pageFailed(.network), now: start), [])
        XCTAssertEqual(run.handle(.online, now: start), [.readStatus])
        XCTAssertEqual(run.handle(.status(state: "inprogress", end: nil), now: start), [.load(0)])
    }

    // MARK: Review Focus 2: Zeit um

    func testTimeUpSubmitsTheAnswersOnce() {
        var run = running(limit: true)
        _ = run.handle(.input(fields("a")), now: start)
        XCTAssertEqual(run.handle(.tick, now: end.addingTimeInterval(-1)), [])
        XCTAssertEqual(run.handle(.tick, now: end), [.process(fields("a"), finish: true, timeUp: true)])
        XCTAssertEqual(run.handle(.tick, now: end.addingTimeInterval(1)), [])
        XCTAssertEqual(run.handle(.written(state: "finished"), now: end), [.forgetAll, .loadReview])
    }

    func testTimeUpWaitsForARunningSave() {
        var run = running(limit: true)
        _ = run.handle(.input(fields("a")), now: start)
        _ = run.handle(.saveDue, now: start)
        _ = run.handle(.input(fields("ab")), now: start)
        XCTAssertEqual(run.handle(.tick, now: end), [])
        XCTAssertEqual(run.handle(.written(state: nil), now: end).last, .process(fields("ab"), finish: true, timeUp: true))
    }

    func testTimeUpDuringAPageChangeSendsNothingTwice() {
        var run = running(limit: true)
        _ = run.handle(.input(fields("a")), now: start)
        _ = run.handle(.go(1), now: start)
        XCTAssertEqual(run.handle(.tick, now: end), [])
        XCTAssertEqual(run.handle(.written(state: "inprogress"), now: end), [.forget(page: 0), .process([], finish: true, timeUp: true)])
    }

    func testReturnAfterTheEndReadsTheServerFirst() {
        var run = running(limit: true)
        _ = run.handle(.input(fields("a")), now: start)
        let later = end.addingTimeInterval(600)
        XCTAssertEqual(run.handle(.returned, now: later), [.readStatus])
        XCTAssertEqual(run.handle(.tick, now: later), [], "während der Prüfung wird nichts gesendet")
        var closed = run
        XCTAssertEqual(closed.handle(.status(state: "finished", end: end), now: later), [.loadReview], "der Server hat schon abgegeben")
        XCTAssertEqual(run.handle(.status(state: "inprogress", end: end), now: later), [.process(fields("a"), finish: true, timeUp: true)])
    }

    func testMoreTimeFromTheTeacherCounts() {
        var run = running(limit: true)
        let later = end.addingTimeInterval(10)
        _ = run.handle(.returned, now: later)
        XCTAssertEqual(run.handle(.status(state: "inprogress", end: end.addingTimeInterval(600)), now: later), [.load(0)])
        XCTAssertEqual(run.end, end.addingTimeInterval(600))
    }

    func testTimeUpOfflineNeverLoops() {
        var run = running(limit: true)
        _ = run.handle(.input(fields("a")), now: start)
        _ = run.handle(.tick, now: end)
        XCTAssertEqual(run.handle(.writeFailed(.network), now: end), [.readStatus])
        _ = run.handle(.statusFailed, now: end)
        XCTAssertEqual(run.handle(.tick, now: end), [])
        _ = run.handle(.online, now: end)
        XCTAssertEqual(run.handle(.status(state: "inprogress", end: end), now: end), [.loadSummary], "von selbst nur einmal")
        _ = run.handle(.summaryLoaded([]), now: end)
        XCTAssertEqual(run.handle(.tick, now: end), [])
        XCTAssertEqual(run.handle(.submit, now: end), [.process(fields("a"), finish: true, timeUp: true)], "die Antworten der ersten Abgabe gehen mit")
    }

    // MARK: Review Focus 3: gleichzeitig im Browser

    func testAnswerChangedInTheBrowserIsNotOverwritten() {
        var run = running()
        _ = run.handle(.input(fields("mein")), now: start)
        XCTAssertEqual(run.handle(.returned, now: start), [.compare(0)])
        let effects = run.handle(.compared(fields("im Browser")), now: start)
        XCTAssertEqual(effects.last, .load(0))
        XCTAssertEqual(writes(effects), 0)
        XCTAssertEqual(run.notice, .changedElsewhere)
        _ = run.handle(.pageLoaded(page(0)), now: start)
        XCTAssertEqual(run.handle(.rendered(server: fields("im Browser"), draft: draft("mein")), now: start), [])
        XCTAssertEqual(run.answers, fields("im Browser"))
        XCTAssertEqual(run.handle(.saveDue, now: start), [])
    }

    func testSubmittedInTheBrowserShowsTheReview() {
        var run = running()
        _ = run.handle(.input(fields("a")), now: start)
        _ = run.handle(.saveDue, now: start)
        XCTAssertEqual(run.handle(.writeFailed(.rejected("Versuch beendet")), now: start), [.readStatus])
        XCTAssertEqual(run.notice, .rejected("Versuch beendet"))
        XCTAssertEqual(run.handle(.status(state: "finished", end: nil), now: start), [.loadReview], "der ungesendete Entwurf bleibt")
        XCTAssertEqual(run.phase, .closed)
    }

    func testRejectedPageDoesNotLoop() {
        var run = running()
        _ = run.handle(.input(fields("a")), now: start)
        _ = run.handle(.saveDue, now: start)
        _ = run.handle(.writeFailed(.rejected("x")), now: start)
        XCTAssertEqual(run.handle(.status(state: "inprogress", end: nil), now: start), [.load(0)])
        XCTAssertEqual(run.handle(.pageFailed(.rejected("y")), now: start), [], "nicht im Kreis fragen")
        XCTAssertEqual(run.phase, .uncertain)
        XCTAssertEqual(run.handle(.retry, now: start), [.readStatus])
    }

    func testRejectedSaveIsNotRepeatedByItself() {
        var run = running()
        _ = run.handle(.input(fields("a")), now: start)
        _ = run.handle(.saveDue, now: start)
        _ = run.handle(.writeFailed(.rejected("x")), now: start)
        _ = run.handle(.status(state: "inprogress", end: nil), now: start)
        _ = run.handle(.pageLoaded(page(0)), now: start)
        _ = run.handle(.rendered(server: fields(""), draft: draft("a")), now: start)
        XCTAssertEqual(run.handle(.restored(fields("a")), now: start), [.store(page: 0, draft("a"))])
        XCTAssertFalse(run.saved)
        XCTAssertEqual(run.handle(.input(fields("ab")), now: start).last, .scheduleSave)
    }

    func testAttemptClosedBeforeThePageArrives() {
        var run = QuizRun(attempt: 8, page: 0, sequential: false, end: nil)
        _ = run.handle(.opened, now: start)
        XCTAssertEqual(run.handle(.pageLoaded(page(0, state: "finished")), now: start), [.loadReview])
        var overdue = QuizRun(attempt: 8, page: 0, sequential: false, end: nil)
        _ = overdue.handle(.opened, now: start)
        XCTAssertEqual(overdue.handle(.pageLoaded(page(0, state: "overdue")), now: start), [.loadSummary])
    }
}
