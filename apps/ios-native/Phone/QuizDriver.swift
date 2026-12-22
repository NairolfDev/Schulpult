import Foundation
import Network
import Observation

/// `assets/quiz/form.js` aus dem App-Paket. Fehlt die Datei, geht der Test nur im Browser.
enum QuizScript {
    static let text: String? = Bundle.main.url(forResource: "form", withExtension: "js").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
}

/// Entwürfe eines Versuchs, eine Datei je Seite, verschlüsselt wie die Entwürfe der Abgaben.
struct QuizDraftBox {
    let scope: EduvidualCache.Scope?
    let attempt: Int
    /// Einmal geholt: Jede Eingabe speichert.
    private let store = DraftKeyVault.store()

    init(scope: EduvidualCache.Scope?, attempt: Int) {
        self.scope = scope
        self.attempt = attempt
    }

    func load(_ page: Int) -> QuizDraft? {
        guard let id = scope?.identity, let text = store?.load(profile: id.profile, account: id.account, assignment: attempt, kind: "quiz-\(page)")?.text else { return nil }
        return try? JSONDecoder().decode(QuizDraft.self, from: Data(text.utf8))
    }

    func save(_ draft: QuizDraft, page: Int) -> Bool {
        guard let id = scope?.identity, let store, let data = try? JSONEncoder().encode(draft) else { return false }
        return store.save(EduvidualDraft(text: String(decoding: data, as: UTF8.self), savedAt: Date()), profile: id.profile, account: id.account,
                          assignment: attempt, kind: "quiz-\(page)")
    }

    func forget(_ page: Int) {
        guard let id = scope?.identity else { return }
        store?.discard(profile: id.profile, assignment: attempt, kind: "quiz-\(page)")
    }

    func forgetAll() {
        guard let id = scope?.identity else { return }
        store?.discardAll(profile: id.profile, assignment: attempt, kindPrefix: "quiz-")
    }
}

/// Was die Web-Ansicht für den Ablauf kann.
@MainActor
protocol QuizForm: AnyObject {
    func restore(_ fields: [QuizField]) async -> [QuizField]?
    func read(_ html: String) async -> [QuizField]?
}

/// Führt aus, was `QuizRun` verlangt: Netz, Entwürfe, Uhr und Web-Ansicht. Entscheidungen trifft nur `QuizRun`.
@MainActor
@Observable
final class QuizDriver: Identifiable {
    let quiz: QuizInfo
    let id: Int
    private(set) var run: QuizRun
    /// Dokument der offenen Seite.
    private(set) var html: String?
    private(set) var questions: [QuizQuestion] = []
    private(set) var review: QuizReview?
    /// Moodles Hinweis, warum es (noch) keine Auswertung gibt.
    private(set) var reviewHint: String?
    /// Eduvidual nimmt die Anmeldung nicht mehr an; die Antworten bleiben auf dem Gerät.
    private(set) var signedOut = false
    /// Uhr des Servers minus Geräteuhr.
    private(set) var clock: TimeInterval

    @ObservationIgnored weak var form: QuizForm?
    /// Farben der Seite; die Ansicht setzt sie, bevor die erste Seite kommt.
    @ObservationIgnored var css = ""
    private let client: SchoolClient
    private let language: String
    /// Nur im Arbeitsspeicher: Moodle verlangt das Passwort bei jeder Anfrage.
    private let password: String?
    private let drafts: QuizDraftBox
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var monitor: NWPathMonitor?

    init(quiz: QuizInfo, attempt: QuizAttempt, end: Date?, clock: TimeInterval, password: String?, client: SchoolClient,
         scope: EduvidualCache.Scope?, language: String) {
        self.quiz = quiz
        id = attempt.id
        run = QuizRun(attempt: attempt.id, page: attempt.page, sequential: quiz.sequential, end: end)
        self.clock = clock
        self.client = client
        self.language = language
        self.password = password
        drafts = QuizDraftBox(scope: scope, attempt: attempt.id)
    }

    var serverNow: Date { Date().addingTimeInterval(clock) }

    /// Beim ersten Öffnen lädt es die Seite, danach laufen nur Uhr und Netzbeobachtung wieder an.
    func begin() {
        guard ticker == nil else { return }
        if html == nil, run.phase == .loading { send(.opened) }
        ticker = Task { [weak self] in
            var seconds = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                self.send(.tick)
                seconds += 1
                // Auch ohne Netzwechsel (Zeitüberschreitung) regelmäßig nachsehen; das liest nur.
                if seconds % 15 == 0, self.waiting { self.send(.online) }
            }
        }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            Task { @MainActor [weak self] in
                guard let self, self.waiting else { return }
                self.send(.online)
            }
        }
        monitor.start(queue: .global(qos: .utility))
        self.monitor = monitor
    }

    private var waiting: Bool { run.notice == .offline || run.phase == .uncertain }

    /// Erst wenn der letzte Schreibvorgang fertig ist, darf ein neuer Ablauf desselben Versuchs beginnen.
    func settled() async {
        while run.writing != nil { try? await Task.sleep(for: .milliseconds(200)) }
    }

    /// Das System hat die Web-Ansicht beendet: Seite frisch vom Server holen, der Entwurf liegt auf dem Gerät.
    func reopen() {
        Task {
            while run.isBusy { try? await Task.sleep(for: .milliseconds(200)) }
            if run.phase == .answering { send(.opened) }
        }
    }

    /// Ansicht zu oder App im Hintergrund: sofort sichern, was noch aussteht.
    func flush() { send(.saveDue) }

    func stop() {
        flush()
        ticker?.cancel()
        ticker = nil
        monitor?.cancel()
        monitor = nil
    }

    func ready(_ fields: [QuizField]) { send(.rendered(server: fields, draft: drafts.load(run.page))) }

    func send(_ event: QuizRun.Event) {
        for effect in run.handle(event, now: serverNow) { perform(effect) }
    }

    // MARK: Aufträge

    private func perform(_ effect: QuizRun.Effect) {
        switch effect {
        case .load(let page): Task { await load(page) }
        case .restore(let fields): Task { await restore(fields) }
        case .store(let page, let draft): if !drafts.save(draft, page: page) { send(.draftNotStored) }
        case .forget(let page): drafts.forget(page)
        case .forgetAll: drafts.forgetAll()
        case .scheduleSave:
            saveTask?.cancel()
            saveTask = Task {
                try? await Task.sleep(for: .seconds(3))
                if !Task.isCancelled { send(.saveDue) }
            }
        case .save(let fields):
            Task {
                do {
                    try await client.saveQuiz(run.attempt, answers: fields, password: password)
                    await answered(.written(state: nil))
                } catch { await answered(.writeFailed(failure(error, writing: true))) }
            }
        case .process(let fields, let finish, let timeUp):
            Task {
                do {
                    let state = try await client.processQuiz(run.attempt, answers: fields, finish: finish, timeUp: timeUp, password: password)
                    await answered(.written(state: state))
                } catch { await answered(.writeFailed(failure(error, writing: true))) }
            }
        case .compare(let page): Task { await compare(page) }
        case .readStatus: Task { await readStatus() }
        case .loadSummary:
            Task {
                do {
                    let rows = try await client.quizSummary(run.attempt, password: password)
                    // Die nächste Seite kommt frisch; die alte darf sich nicht mehr melden.
                    html = nil
                    signedOut = false
                    await answered(.summaryLoaded(rows))
                } catch { await answered(.summaryFailed(failure(error))) }
            }
        case .loadReview: Task { await loadReview() }
        }
    }

    /// Jede Antwort bringt die Uhr des Servers mit.
    private func answered(_ event: QuizRun.Event) async {
        clock = await client.eduvidualClock
        send(event)
    }

    /// Nur eine Antwort von Moodle heißt „nicht angewendet“; alles andere lässt den Ausgang offen.
    private func failure(_ error: Error, writing: Bool = false) -> QuizRun.Failure {
        // Beim Schreiben ist nur der alte Zugang abgelaufen; der nächste Abruf holt einen neuen.
        let known = error as? SchoolClient.EduvidualError
        if !writing { signedOut = known == .sessionExpired || known == .credentialsRejected }
        if let rejection = error as? MoodleRejection { return .rejected(rejection.message) }
        return .network
    }

    /// ponytail: Bilder werden vor der Seite geladen, weil ein späteres Einsetzen Eingaben stören könnte.
    private func load(_ page: Int) async {
        do {
            let loaded = try await client.quizPage(run.attempt, page: page, password: password)
            let images = await client.images(in: loaded.questions.filter(\.isNative).map(\.html))
            signedOut = false
            // Erst der Ablauf, dann die Seite: Ihre Meldung „fertig“ zählt nur nach `pageLoaded`.
            await answered(.pageLoaded(loaded))
            guard run.phase == .answering, run.page == page else { return }
            questions = loaded.questions
            // Neue Kennung je Seite: Auch dieselbe Seite wird so wirklich neu aufgebaut.
            html = SafePage.quiz(loaded.questions, images: images, script: QuizScript.text ?? "", nonce: UUID().uuidString.replacingOccurrences(of: "-", with: ""),
                                 css: css, language: language)
        } catch { await answered(.pageFailed(failure(error))) }
    }

    private func restore(_ fields: [QuizField]) async {
        guard let form, let now = await form.restore(fields) else { send(.compareFailed(.network)); return }
        send(.restored(now))
    }

    private func compare(_ page: Int) async {
        do {
            let loaded = try await client.quizPage(run.attempt, page: page, password: password)
            guard loaded.attempt.isOpen else { await answered(.compareFailed(.rejected(""))); return }
            let body = loaded.questions.filter(\.isNative).map { SafePage.clean($0.html) }.joined()
            guard let form, let fields = await form.read(body) else { await answered(.compareFailed(.network)); return }
            signedOut = false
            await answered(.compared(fields))
        } catch { await answered(.compareFailed(failure(error))) }
    }

    private func readStatus() async {
        do {
            guard let attempt = try await client.quizAttempts(quiz.id).first(where: { $0.id == run.attempt }) else { await answered(.statusFailed); return }
            let end = attempt.isOpen ? try await client.quizEnd(quiz.id, attempt: attempt.id) : nil
            signedOut = false
            await answered(.status(state: attempt.state, end: end))
        } catch {
            _ = failure(error)
            await answered(.statusFailed)
        }
    }

    private func loadReview() async {
        do {
            review = try await client.quizReview(run.attempt)
        } catch {
            if let rejection = error as? MoodleRejection { reviewHint = rejection.message } else { reviewHint = "" }
        }
    }
}
