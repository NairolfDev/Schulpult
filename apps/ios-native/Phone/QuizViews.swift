import SwiftUI
import WebKit

/// Was die Startseite eines Tests zwischenspeichert.
struct QuizOverview: Codable, Sendable {
    let info: QuizInfo
    let attempts: [QuizAttempt]
}

/// Startseite eines Tests: Regeln, bisherige Versuche und der Weg hinein.
struct QuizStartView: View {
    @Environment(SchoolData.self) private var data
    let courseID: Int
    let instance: Int
    let title: String
    let language: String
    let scope: EduvidualCache.Scope?
    @State private var revision = 0
    @State private var access: QuizAccess?
    @State private var gate: QuizGate?
    @State private var accessFailed = false
    @State private var password = ""
    @State private var confirming = false
    @State private var busy = false
    @State private var failure: String?
    @State private var driver: QuizDriver?
    @State private var last: QuizDriver?

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        EduvidualReadView(language: language, resource: "quiz-start-\(instance)", refreshRevision: revision, fetch: {
            [client = data.client, courseID = courseID, instance = instance] in
            QuizOverview(info: try await client.quizInfo(courseID: courseID, instance: instance), attempts: try await client.quizAttempts(instance))
        }) { overview in
            if let overview {
                QuizRules(info: overview.info, attempts: overview.attempts, descriptions: access?.descriptions ?? [], language: language)
                entry(overview)
                attempts(overview.attempts)
            }
        }
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        .task(id: revision) { await loadAccess() }
        .fullScreenCover(item: $driver) { driver in
            QuizRunView(driver: driver, language: language) {
                self.driver = nil
                revision += 1
            }
        }
    }

    // MARK: Einstieg

    @ViewBuilder private func entry(_ overview: QuizOverview) -> some View {
        let open = overview.attempts.last(where: \.isOpen)
        let url = open.map { EduvidualSite.attempt($0.id, page: $0.page) } ?? EduvidualSite.activity("quiz", id: overview.info.module)
        Section {
            if let failure { Text(failure).foregroundStyle(Theme.cancelled) }
            switch gate {
            case .app where open == nil && overview.info.maxAttempts > 0 && overview.attempts.count >= overview.info.maxAttempts:
                Text(tr("Du hast alle Versuche verwendet.", "You have used all attempts.")).foregroundStyle(Theme.textSecondary)
            case .app:
                if access?.needsPassword == true { SecureField(tr("Passwort des Tests", "Quiz password"), text: $password) }
                Button(busy ? tr("Einen Moment …", "One moment…") : open == nil ? tr("Test starten", "Start quiz") : tr("Versuch fortsetzen", "Continue attempt")) {
                    if let open { Task { await enter(open, overview.info) } } else { confirming = true }
                }
                .disabled(busy || (access?.needsPassword == true && password.isEmpty))
                .confirmationDialog(tr("„\(overview.info.title)“ starten?", "Start “\(overview.info.title)”?"), isPresented: $confirming, titleVisibility: .visible) {
                    Button(tr("Test starten", "Start quiz")) { Task { await start(overview.info) } }
                } message: { Text(terms(overview)) }
            case .browser:
                Text(tr("Dieser Test enthält etwas, das nur im Browser geht.", "This quiz contains something that only works in the browser.")).foregroundStyle(Theme.textSecondary)
                Link(tr("Im Browser öffnen", "Open in browser"), destination: url)
            case .blocked:
                Text(tr("Du kannst diesen Test gerade nicht bearbeiten.", "You cannot take this quiz right now.")).foregroundStyle(Theme.textSecondary)
                ForEach(Array((access?.prevent ?? []).enumerated()), id: \.offset) { _, reason in Text(reason) }
            case nil:
                Text(accessFailed ? tr("Zum Starten brauchst du eine Verbindung.", "You need a connection to start.") : tr("Eduvidual prüft den Zugang.", "Eduvidual is checking access."))
                    .foregroundStyle(Theme.textSecondary)
                if accessFailed { Button(tr("Erneut versuchen", "Try again")) { Task { await loadAccess() } } }
            }
        }
    }

    /// Steht in der Rückfrage: Zeitlimit, Versuche und was bei Zeitablauf geschieht.
    private func terms(_ overview: QuizOverview) -> String {
        let info = overview.info
        var lines = [info.timeLimitMinutes.map { tr("Zeitlimit: \($0) Minuten. Danach wird automatisch abgegeben.", "Time limit: \($0) minutes. It is submitted automatically afterwards.") }
            ?? tr("Kein Zeitlimit.", "No time limit.")]
        lines.append(QuizRules.used(info, overview.attempts, language))
        if info.sequential { lines.append(tr("Du kannst nicht zu früheren Seiten zurück.", "You cannot go back to earlier pages.")) }
        return lines.joined(separator: "\n")
    }

    @ViewBuilder private func attempts(_ list: [QuizAttempt]) -> some View {
        if !list.isEmpty {
            Section(tr("Versuche", "Attempts")) {
                ForEach(list.reversed()) { attempt in
                    if !attempt.isOpen, data.offers("mod_quiz_get_attempt_review") {
                        NavigationLink { QuizReviewView(attempt: attempt.id, title: title, language: language) } label: { row(attempt) }
                    } else { row(attempt) }
                }
            }
        }
    }

    private func row(_ attempt: QuizAttempt) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(tr("Versuch \(attempt.number)", "Attempt \(attempt.number)"))
            Text(([state(attempt.state)] + [(attempt.finished ?? attempt.started).map { standText($0) }].compactMap { $0 }).joined(separator: " · "))
                .font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
        }
    }

    private func state(_ value: String) -> String {
        switch value {
        case "inprogress": return tr("Läuft", "In progress")
        case "overdue": return tr("Zeit abgelaufen, noch nicht abgegeben", "Time is up, not submitted yet")
        case "finished": return tr("Abgegeben", "Submitted")
        case "abandoned": return tr("Nicht abgegeben", "Never submitted")
        default: return value
        }
    }

    // MARK: Netz

    private func loadAccess() async {
        if data.functions.value == nil { await data.loadFunctions() }
        // Fehlt eine Funktion oder `form.js`, geht der Test nur im Browser.
        guard QuizScript.text != nil, QuizGate.functions.allSatisfy(data.offered.contains) else {
            gate = data.functions.isKnown ? .browser : nil
            accessFailed = gate == nil
            return
        }
        accessFailed = false
        do {
            let access = try await data.client.quizAccess(instance)
            let types = try await data.client.quizTypes(instance)
            guard !Task.isCancelled else { return }
            self.access = access
            gate = QuizGate.of(types: types, rules: access.rules, can: access.can, prevent: access.prevent)
        } catch is MoodleRejection {
            if !Task.isCancelled { gate = .browser }
        } catch {
            if !Task.isCancelled { gate = nil; accessFailed = true }
        }
    }

    /// Ein Versuch zählt sofort: Kommt keine Antwort, wird nicht noch einmal gestartet, sondern neu gelesen.
    private func start(_ info: QuizInfo) async {
        guard !busy else { return }
        busy = true
        failure = nil
        let attempt: QuizAttempt
        do { attempt = try await data.client.startQuiz(info.id, password: password) } catch {
            busy = false
            if let rejection = error as? MoodleRejection {
                failure = rejection.message.isEmpty ? tr("Eduvidual hat den Start abgelehnt.", "Eduvidual refused to start the quiz.") : rejection.message
            } else {
                failure = tr("Unklar, ob der Versuch begonnen hat. Unten steht der Stand von Eduvidual.", "It is unclear whether the attempt started. Below is what Eduvidual has.")
            }
            revision += 1
            return
        }
        busy = false
        await enter(attempt, info)
    }

    private func enter(_ attempt: QuizAttempt, _ info: QuizInfo) async {
        guard !busy else { return }
        busy = true
        failure = nil
        defer { busy = false }
        await last?.settled()
        do {
            // Das Ende nennt nur der Server; ohne diese Auskunft beginnt die App nicht.
            let end = try await data.client.quizEnd(info.id, attempt: attempt.id)
            let next = QuizDriver(quiz: info, attempt: attempt, end: end, clock: await data.client.eduvidualClock, password: password.isEmpty ? nil : password,
                                  client: data.client, scope: scope, language: language)
            last = next
            driver = next
        } catch {
            failure = eduvidualErrorText(error, language: language)
            revision += 1
        }
    }
}

/// Rahmen des Tests: Einleitung, Zeiten, Limit und Versuche.
private struct QuizRules: View {
    let info: QuizInfo
    let attempts: [QuizAttempt]
    let descriptions: [String]
    let language: String

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    static func used(_ info: QuizInfo, _ attempts: [QuizAttempt], _ language: String) -> String {
        let en = language == "en"
        if info.maxAttempts == 0 { return en ? "Attempts: \(attempts.count) used, unlimited allowed." : "Versuche: \(attempts.count) verwendet, unbegrenzt erlaubt." }
        return en ? "Attempts: \(attempts.count) of \(info.maxAttempts) used." : "Versuche: \(attempts.count) von \(info.maxAttempts) verwendet."
    }

    var body: some View {
        Section {
            if !info.intro.isEmpty { Text(info.intro) }
            if let opens = info.opens { LabeledContent(tr("Öffnet", "Opens"), value: opens.formatted(date: .abbreviated, time: .shortened)) }
            if let closes = info.closes { LabeledContent(tr("Schließt", "Closes"), value: closes.formatted(date: .abbreviated, time: .shortened)) }
            LabeledContent(tr("Zeitlimit", "Time limit"), value: info.timeLimitMinutes.map { tr("\($0) Minuten", "\($0) minutes") } ?? tr("Keines", "None"))
            Text(Self.used(info, attempts, language))
            ForEach(Array(descriptions.enumerated()), id: \.offset) { _, text in
                Text(text).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

// MARK: Versuch

/// Ein laufender Versuch, bildschirmfüllend.
struct QuizRunView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    let driver: QuizDriver
    let language: String
    let onClose: () -> Void
    @State private var confirming = false

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                status
                content
                if driver.run.phase != .summary, driver.run.phase != .closed, driver.html != nil { controls }
            }
            .canvasBackground()
            .navigationTitle(driver.quiz.title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Schließen", "Close")) { onClose() } }
                ToolbarItem(placement: .primaryAction) {
                    if driver.run.phase != .closed {
                        Button { driver.flush(); WebLink.open(EduvidualSite.attempt(driver.id, page: driver.run.page)) } label: {
                            Label(tr("Im Browser öffnen", "Open in browser"), systemImage: "safari")
                        }
                    }
                }
            }
        }
        .onAppear { driver.css = SafePage.css(scheme); driver.begin() }
        .onDisappear { driver.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { driver.send(.returned) } else { driver.flush() }
        }
    }

    @ViewBuilder private var content: some View {
        switch driver.run.phase {
        case .summary: QuizSummaryView(driver: driver, language: language, confirming: $confirming)
        case .closed: closed
        default:
            if let html = driver.html {
                QuizWebView(driver: driver, html: html)
                    .allowsHitTesting(driver.run.phase == .answering).opacity(driver.run.phase == .answering ? 1 : 0.5)
            } else {
                PlaceholderRows(language: language).padding(16)
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: Stand

    private var status: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if let end = driver.run.end, driver.run.phase != .closed {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in QuizClock(seconds: end.timeIntervalSince(driver.serverNow), language: language) }
                }
                Spacer(minLength: 0)
                if let text = progress { Text(text).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary) }
            }
            ForEach(Array(hints.enumerated()), id: \.offset) { _, text in
                Label(text, systemImage: "exclamationmark.circle").font(Theme.font(.subheadline)).foregroundStyle(Theme.textPrimary)
            }
            if driver.run.phase == .uncertain || driver.run.notice == .offline {
                Button(tr("Erneut versuchen", "Try again")) { driver.send(.retry) }
                    .font(Theme.font(.subheadline, .semibold)).foregroundStyle(Theme.accent).frame(minHeight: 44)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 8)
        .background(Theme.surface)
    }

    private var progress: String? {
        switch driver.run.phase {
        case .answering:
            if case .save? = driver.run.writing { return tr("Wird gesichert …", "Saving…") }
            return driver.run.saved ? tr("Gesichert", "Saved") : tr("Noch nicht auf Eduvidual gesichert", "Not saved on Eduvidual yet")
        case .moving: return tr("Wird gesichert …", "Saving…")
        case .submitting: return tr("Wird abgegeben …", "Submitting…")
        default: return nil
        }
    }

    private var hints: [String] {
        var out: [String] = []
        if driver.signedOut {
            out.append(tr("Die Eduvidual-Anmeldung ist abgelaufen. Verbinde dein Konto unter „Kurse“ neu.", "Your Eduvidual sign-in expired. Reconnect your account under “Courses”."))
        }
        switch driver.run.notice {
        case .offline: out.append(tr("Keine Verbindung. Deine Antworten bleiben auf dem Gerät und werden gesichert, sobald du wieder online bist.",
                                     "No connection. Your answers stay on this device and are saved once you are back online."))
        case .changedElsewhere: out.append(tr("Der Test wurde inzwischen anderswo weiterbearbeitet. Es gilt der Stand von Eduvidual.",
                                              "The quiz was changed elsewhere in the meantime. What Eduvidual has counts."))
        case .notSubmitted: out.append(tr("Der Test ist noch nicht abgegeben.", "The quiz has not been submitted yet."))
        case .draftNotStored: out.append(tr("Deine Antworten können auf diesem Gerät nicht zwischengespeichert werden.", "Your answers cannot be stored on this device."))
        case .rejected(let text): out.append(text.isEmpty ? tr("Eduvidual hat das nicht angenommen.", "Eduvidual did not accept this.") : text)
        case nil: break
        }
        if driver.run.phase == .uncertain, driver.run.notice == nil {
            out.append(tr("Unklar, ob es angekommen ist. Die App fragt Eduvidual nach dem Stand.", "It is unclear whether it arrived. The app is asking Eduvidual."))
        }
        if driver.run.phase == .answering, driver.questions.contains(where: { !$0.isNative }) {
            out.append(tr("Auf dieser Seite gibt es Fragen, die nur im Browser gehen. Oben rechts öffnest du denselben Versuch dort.",
                          "Some questions on this page only work in the browser. Open the same attempt there at the top right."))
        }
        return out
    }

    // MARK: Seiten

    private var controls: some View {
        let run = driver.run, ready = run.phase == .answering
        return HStack(spacing: 10) {
            if run.canGoBack {
                Button { Haptics.tap(); driver.send(.go(run.page - 1)) } label: { Text(tr("Zurück", "Back")).choice(false) }.buttonStyle(.plain)
            }
            // Ohne Rückweg wäre die Übersicht mitten im Test eine Sackgasse.
            if !run.sequential, run.next >= 0 {
                Button { Haptics.tap(); driver.send(.overview) } label: { Text(tr("Übersicht", "Overview")).choice(false) }.buttonStyle(.plain)
            }
            Button { Haptics.tap(); driver.send(run.next >= 0 ? .go(run.next) : .overview) } label: {
                Text(run.next >= 0 ? tr("Weiter", "Next") : tr("Zur Übersicht", "To overview")).mainButton(enabled: ready)
            }.buttonStyle(.plain)
        }
        .disabled(!ready).padding(.horizontal, 16).padding(.vertical, 10).background(Theme.surface)
    }

    @ViewBuilder private var closed: some View {
        if let review = driver.review {
            QuizReviewPage(review: review, language: language)
        } else {
            VStack(spacing: 10) {
                Text(tr("Dieser Versuch ist abgeschlossen.", "This attempt is finished.")).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
                if let hint = driver.reviewHint {
                    Text(hint.isEmpty ? tr("Die Auswertung konnte nicht geladen werden.", "The review could not be loaded.") : hint).foregroundStyle(Theme.textSecondary)
                }
            }.multilineTextAlignment(.center).padding(24)
            Spacer(minLength: 0)
        }
    }
}

private struct QuizClock: View {
    let seconds: TimeInterval
    let language: String

    var body: some View {
        let left = max(0, Int(seconds.rounded(.up)))
        let text = left >= 3600 ? String(format: "%d:%02d:%02d", left / 3600, left / 60 % 60, left % 60) : String(format: "%d:%02d", left / 60, left % 60)
        Label(text, systemImage: "clock").font(Theme.font(.headline, .bold).monospacedDigit())
            .foregroundStyle(left <= 60 ? Theme.cancelled : Theme.textPrimary)
            .accessibilityLabel(language == "en" ? "\(left / 60) minutes left" : "Noch \(left / 60) Minuten")
    }
}

/// Alle Fragen mit Stand; abgegeben wird erst nach der Rückfrage.
private struct QuizSummaryView: View {
    let driver: QuizDriver
    let language: String
    @Binding var confirming: Bool

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        let open = driver.run.rows.filter(\.open).count
        LookList {
            Section(tr("Übersicht", "Overview")) {
                ForEach(driver.run.rows) { row in
                    Button { driver.send(.go(row.page)) } label: {
                        LabeledContent(tr("Frage \(row.number)", "Question \(row.number)"), value: row.status)
                            .foregroundStyle(row.open ? Theme.cancelled : Theme.textPrimary)
                    }.disabled(driver.run.sequential)
                }
            }
            Section {
                if !driver.run.sequential {
                    Button(tr("Zurück zu den Fragen", "Back to the questions")) { driver.send(.go(driver.run.page)) }
                }
                Button(tr("Alles abgeben", "Submit all")) { confirming = true }.fontWeight(.semibold)
                    .confirmationDialog(tr("„\(driver.quiz.title)“ abgeben?", "Submit “\(driver.quiz.title)”?"), isPresented: $confirming, titleVisibility: .visible) {
                        Button(tr("Abgeben", "Submit")) { driver.send(.submit) }
                    } message: {
                        Text(open == 0 ? tr("Danach kannst du nichts mehr ändern.", "You cannot change anything afterwards.")
                             : tr("\(open) Fragen sind offen. Danach kannst du nichts mehr ändern.", "\(open) questions are open. You cannot change anything afterwards."))
                    }
            }
        }
    }
}

// MARK: Auswertung

/// Auswertung eines früheren Versuchs, falls die Lehrkraft sie erlaubt.
struct QuizReviewView: View {
    @Environment(SchoolData.self) private var data
    let attempt: Int
    let title: String
    let language: String
    @State private var review: QuizReview?
    @State private var failure: String?

    var body: some View {
        VStack(spacing: 0) {
            if let review { QuizReviewPage(review: review, language: language) }
            else if let failure { Text(failure).foregroundStyle(Theme.textSecondary).padding(24); Spacer(minLength: 0) }
            else { PlaceholderRows(language: language).padding(16); Spacer(minLength: 0) }
        }
        .canvasBackground()
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        let client = data.client, id = attempt
        let saved = await data.eduvidual(QuizReview.self, "quiz-review-\(id)", .saved) { try await client.quizReview(id) }
        if review == nil { review = saved.value }
        let entry = await data.eduvidual(QuizReview.self, "quiz-review-\(id)", .normal) { try await client.quizReview(id) }
        guard !Task.isCancelled else { return }
        if let value = entry.value { review = value } else if let error = entry.error { failure = eduvidualErrorText(error, language: language) }
    }
}

/// Das HTML der Fragen ist schon gesäubert (`quizReview`).
struct QuizReviewPage: View {
    @Environment(\.colorScheme) private var scheme
    let review: QuizReview
    let language: String

    var body: some View {
        let grade = language == "en" ? "Grade" : "Bewertung", question = language == "en" ? "Question" : "Frage"
        let head = review.grade.isEmpty ? "" : "<h1>\(grade): \(SafePage.escape(review.grade))</h1>"
        let notes = review.notes.map { "<h2>\(SafePage.escape($0.title))</h2><p>\(SafePage.escape($0.html))</p>" }.joined()
        let body = review.questions.map { item in
            "<section><h2>\(question) \(SafePage.escape(item.number))</h2><p class=\"hint\">\(SafePage.escape(item.status))</p>\(item.html)</section>"
        }.joined()
        SafePageView(html: SafePage.document(head + notes + body, css: SafePage.css(scheme), language: language))
    }
}

// MARK: Web-Ansicht

/// Zeigt eine Testseite. Hinaus gehen nur die Felder aus `form.js`; Netz und fremde Navigation sind gesperrt.
private struct QuizWebView: UIViewRepresentable {
    let driver: QuizDriver
    let html: String

    func makeCoordinator() -> Coordinator { Coordinator(driver: driver) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(context.coordinator, name: "quiz")
        let view = WKWebView(frame: .zero, configuration: config)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.keyboardDismissMode = .interactive
        view.navigationDelegate = context.coordinator
        context.coordinator.view = view
        driver.form = context.coordinator
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        guard context.coordinator.shown != html else { return }
        context.coordinator.shown = html
        view.loadHTMLString(html, baseURL: nil)
    }

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.configuration.userContentController.removeScriptMessageHandler(forName: "quiz")
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler, QuizForm {
        let driver: QuizDriver
        weak var view: WKWebView?
        var shown = ""

        init(driver: QuizDriver) { self.driver = driver }

        /// Nur eine Liste aus Name und Wert zählt.
        private static func fields(_ value: Any?) -> [QuizField]? {
            guard let rows = value as? [[String: Any]] else { return nil }
            var out: [QuizField] = []
            for row in rows {
                guard let name = row["name"] as? String, let value = row["value"] as? String else { return nil }
                out.append(QuizField(name: name, value: value))
            }
            return out
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "quiz", message.frameInfo.isMainFrame, let body = message.body as? [String: Any],
                  let fields = Self.fields(body["fields"]) else { return }
            switch body["kind"] as? String {
            case "ready": driver.ready(fields)
            case "input": driver.send(.input(fields))
            default: break
            }
        }

        func restore(_ fields: [QuizField]) async -> [QuizField]? {
            await call("return schulpultRestore(value)", fields.map { ["name": $0.name, "value": $0.value] })
        }

        func read(_ html: String) async -> [QuizField]? { await call("return schulpultRead(value)", html) }

        private func call(_ script: String, _ value: Any) async -> [QuizField]? {
            guard let view else { return nil }
            let result = try? await view.callAsyncJavaScript(script, arguments: ["value": value], in: nil, contentWorld: .page)
            return Self.fields(result)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            navigationAction.navigationType == .other && navigationAction.request.url?.absoluteString == "about:blank" ? .allow : .cancel
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { driver.reopen() }
    }
}
