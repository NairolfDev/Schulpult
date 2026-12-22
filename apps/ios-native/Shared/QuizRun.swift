import Foundation

/// Lokaler Stand einer Testseite. `base` ist der letzte bestätigte Serverstand, `sent` ein Sichern mit unklarem Ausgang.
struct QuizDraft: Codable, Equatable, Sendable {
    var answers: [QuizField]
    var base: [QuizField] = []
    var sent: [QuizField]? = nil

    /// Antworten einer Frage ohne Moodles Laufnummer.
    private static func groups(_ fields: [QuizField]) -> [String: [String: String]] {
        var out: [String: [String: String]] = [:]
        for field in fields {
            let key = field.name.split(separator: "_", maxSplits: 1).first.map(String.init) ?? field.name
            var values = out[key] ?? [:]
            if !field.name.hasSuffix(":sequencecheck") { values[field.name] = field.value }
            out[key] = values
        }
        return out
    }

    private static func key(_ field: QuizField) -> String { field.name.split(separator: "_", maxSplits: 1).first.map(String.init) ?? field.name }

    /// Gleiche Antworten auf alle Fragen von `answers`; die Laufnummern zählen nicht.
    static func same(_ answers: [QuizField], _ other: [QuizField]) -> Bool {
        let theirs = groups(other)
        return groups(answers).allSatisfy { ($0.value) == (theirs[$0.key] ?? [:]) }
    }

    static func sameSequence(_ answers: [QuizField], _ server: [QuizField]) -> Bool {
        let theirs = Dictionary(server.map { ($0.name, $0.value) }, uniquingKeysWith: { _, last in last })
        return answers.allSatisfy { !$0.name.hasSuffix(":sequencecheck") || theirs[$0.name] == $0.value }
    }

    /// Welche Antworten des Entwurfs auf den Serverstand gehören. Hat eine Frage inzwischen anderswo eine andere Antwort bekommen,
    /// bleibt die vom Server (`conflict`).
    func merged(onto server: [QuizField]) -> (restore: [QuizField], conflict: Bool) {
        let mine = Self.groups(answers), known = Self.groups(base), unclear = sent.map(Self.groups) ?? [:]
        var take = Set<String>(), conflict = false
        for (key, now) in Self.groups(server) {
            guard let wanted = mine[key], wanted != now else { continue }
            if now == known[key] ?? [:] || (sent != nil && now == unclear[key] ?? [:]) { take.insert(key) } else { conflict = true }
        }
        return (answers.filter { take.contains(Self.key($0)) && !$0.name.hasSuffix(":sequencecheck") }, conflict)
    }
}

/// Ablauf eines Testversuchs ohne Netz, Uhr und Oberfläche: `handle` nimmt ein Ereignis und nennt, was zu tun ist.
///
/// Regeln: höchstens ein Schreibvorgang gleichzeitig; nach einem Netzfehler wird nie blind wiederholt, sondern zuerst der
/// Serverstand gelesen; abgegeben wird nur nach Bestätigung oder bei Zeitablauf, und das höchstens einmal von selbst.
struct QuizRun: Equatable, Sendable {
    enum Failure: Equatable, Sendable {
        /// Ausgang unklar.
        case network
        /// Der Server hat abgelehnt, nichts wurde angewendet.
        case rejected(String)
    }
    enum Phase: Equatable, Sendable { case loading, answering, moving, summary, submitting, uncertain, closed }
    enum Notice: Equatable, Sendable { case offline, changedElsewhere, notSubmitted, draftNotStored, rejected(String) }
    enum Goal: Equatable, Sendable { case page(Int), summary, timeUp }
    enum Write: Equatable, Sendable { case save([QuizField]), process([QuizField], then: Goal), finish }

    enum Event: Equatable, Sendable {
        case opened
        case pageLoaded(QuizPage), pageFailed(Failure)
        /// Die Seite steht in der Web-Ansicht; `server` sind ihre Felder, wie sie vom Server kamen.
        case rendered(server: [QuizField], draft: QuizDraft?)
        case restored([QuizField])
        case input([QuizField]), saveDue
        case written(state: String?), writeFailed(Failure)
        case compared([QuizField]), compareFailed(Failure)
        case go(Int), overview, summaryLoaded([QuizSummaryRow]), summaryFailed(Failure)
        /// Nach der Rückfrage.
        case submit
        case status(state: String, end: Date?), statusFailed
        /// Sekundentakt, Rückkehr in die App, Netz wieder da, „Erneut versuchen“.
        case tick, returned, online, retry
        case draftNotStored
    }

    enum Effect: Equatable, Sendable {
        case load(Int), restore([QuizField])
        case store(page: Int, QuizDraft), forget(page: Int), forgetAll
        /// 3 Sekunden nach der letzten Eingabe `saveDue`; ein neuer Auftrag ersetzt den alten.
        case scheduleSave
        case save([QuizField]), process([QuizField], finish: Bool, timeUp: Bool)
        /// Liest die Felder der Seite neu, ohne sie auszutauschen.
        case compare(Int)
        case readStatus, loadSummary, loadReview
    }

    let attempt: Int
    let sequential: Bool
    private(set) var phase = Phase.loading
    private(set) var page: Int
    private(set) var next = -1
    private(set) var end: Date?
    private(set) var notice: Notice?
    private(set) var rows: [QuizSummaryRow] = []
    private(set) var answers: [QuizField] = []
    private(set) var base: [QuizField] = []
    private(set) var writing: Write?
    private var sent: [QuizField]?
    private var goal: Goal?
    private var rendered = false
    /// Nach einem Fehler: Erst lesen, dann wieder schreiben.
    private var stale = false
    private var checking = false
    private var timeUpSent = false
    /// Eine Abgabe ging hinaus, ihr Ausgang ist offen.
    private var writtenFinish = false
    /// Die Abgabe wurde abgelehnt: zurück zur Übersicht statt auf eine Seite.
    private var finishRejected = false
    /// Nach einer Ablehnung wurde der Stand schon einmal gelesen; sonst ginge es im Kreis.
    private var tried = false
    /// Antworten einer Abgabe, die nicht ankam; die nächste nimmt sie wieder mit.
    private var carry: [QuizField] = []

    init(attempt: Int, page: Int, sequential: Bool, end: Date?) {
        self.attempt = attempt
        self.page = page
        self.sequential = sequential
        self.end = end
    }

    var isBusy: Bool { writing != nil || checking || phase == .loading }
    var saved: Bool { !rendered || (!stale && writing == nil && QuizDraft.same(answers, base)) }
    var canGoBack: Bool { !sequential && page > 0 }

    private func expired(_ now: Date) -> Bool { end.map { now >= $0 } ?? false }
    private var draft: QuizDraft { QuizDraft(answers: answers, base: base, sent: sent) }

    /// `now` ist die Zeit des Servers.
    mutating func handle(_ event: Event, now: Date) -> [Effect] {
        if phase == .closed { return [] }
        switch event {
        case .opened: return show(page)
        case .pageLoaded(let loaded):
            guard phase == .loading, loaded.page == page else { return [] }
            guard loaded.attempt.isOpen else { return close(own: false) }
            next = loaded.next
            tried = false
            phase = .answering
            return loaded.attempt.state == "overdue" ? showSummary() : []
        case .pageFailed(let failure):
            guard phase == .loading else { return [] }
            return readFailed(failure)
        case .rendered(let server, let draft): return render(server, draft)
        case .restored(let fields):
            guard phase == .answering else { return [] }
            answers = fields
            rendered = true
            if QuizDraft.same(answers, base) { return [.forget(page: page)] }
            // Eben abgelehnt: erst nach einer neuen Eingabe wieder sichern, sonst ginge es im Kreis.
            if case .rejected = notice { return [.store(page: page, self.draft)] }
            return [.store(page: page, self.draft), .scheduleSave]
        case .input(let fields):
            guard phase == .answering, rendered, fields != answers else { return [] }
            answers = fields
            return [.store(page: page, draft), .scheduleSave]
        case .saveDue: return save()
        case .written(let state): return written(state, now)
        case .writeFailed(let failure): return writeFailed(failure)
        case .compared(let server): return compared(server)
        case .compareFailed(let failure): return compareFailed(failure)
        case .go(let target):
            guard target != page || phase == .summary, target >= 0, !sequential || target == next else { return [] }
            if phase == .summary { return sequential ? [] : show(target) }
            return leave(.page(target))
        case .overview: return leave(.summary)
        case .summaryLoaded(let loaded):
            guard phase == .loading else { return [] }
            rows = loaded
            tried = false
            phase = .summary
            return []
        case .summaryFailed(let failure):
            guard phase == .loading else { return [] }
            return readFailed(failure)
        case .submit:
            guard phase == .summary, writing == nil, !checking else { return [] }
            return finish(timeUp: expired(now))
        case .status(let state, let end): return status(state, end, now)
        case .statusFailed:
            checking = false
            phase = .uncertain
            return []
        case .tick: return tick(now)
        case .returned: return returned(now)
        case .online, .retry: return online(event)
        case .draftNotStored:
            if notice == nil { notice = .draftNotStored }
            return []
        }
    }

    // MARK: Lesen

    private mutating func show(_ target: Int) -> [Effect] {
        page = target
        phase = .loading
        rendered = false
        stale = false
        answers = []
        base = []
        sent = nil
        goal = nil
        carry = []
        return [.load(target)]
    }

    private mutating func showSummary() -> [Effect] {
        phase = .loading
        rendered = false
        goal = nil
        rows = []
        return [.loadSummary]
    }

    private mutating func readFailed(_ failure: Failure) -> [Effect] {
        phase = .uncertain
        if case .rejected(let text) = failure {
            notice = .rejected(text)
            return tried ? [] : check()
        }
        notice = .offline
        return []
    }

    /// Fragt den Server, ob der Versuch noch läuft.
    private mutating func check() -> [Effect] {
        checking = true
        tried = true
        return [.readStatus]
    }

    private mutating func render(_ server: [QuizField], _ draft: QuizDraft?) -> [Effect] {
        guard phase == .answering else { return [] }
        base = server
        guard let draft else {
            answers = server
            rendered = true
            return []
        }
        let merged = draft.merged(onto: server)
        if merged.conflict { notice = .changedElsewhere }
        guard merged.restore.isEmpty else { return [.restore(merged.restore)] }
        answers = server
        rendered = true
        return merged.conflict ? [] : [.forget(page: page)]
    }

    private mutating func status(_ state: String, _ end: Date?, _ now: Date) -> [Effect] {
        checking = false
        self.end = end
        guard state == "inprogress" || state == "overdue" else { return close(own: writtenFinish) }
        if expired(now), !timeUpSent, state == "inprogress" { return finish(timeUp: true) }
        if writtenFinish || finishRejected || timeUpSent {
            if !finishRejected { notice = .notSubmitted }
            writtenFinish = false
            finishRejected = false
            return showSummary()
        }
        return state == "overdue" ? showSummary() : show(page)
    }

    // MARK: Schreiben

    private mutating func save() -> [Effect] {
        guard phase == .answering, rendered, writing == nil, !checking, !QuizDraft.same(answers, base) else { return [] }
        if stale { return compare() }
        writing = .save(answers)
        return [.save(answers)]
    }

    private mutating func compare() -> [Effect] {
        checking = true
        return [.compare(page)]
    }

    private mutating func leave(_ target: Goal) -> [Effect] {
        guard phase == .answering, rendered else { return [] }
        if goal != .timeUp { goal = target }
        guard writing == nil, !checking else { return [] }
        return stale ? compare() : reachGoal()
    }

    private mutating func reachGoal() -> [Effect] {
        guard let goal else { return [] }
        self.goal = nil
        if goal == .timeUp { return finish(timeUp: true) }
        phase = .moving
        writing = .process(answers, then: goal)
        return [.process(answers, finish: false, timeUp: false)]
    }

    private mutating func finish(timeUp: Bool) -> [Effect] {
        let pending = rendered && (phase == .answering || phase == .uncertain) ? answers : carry
        carry = pending
        if timeUp { timeUpSent = true }
        writtenFinish = true
        phase = .submitting
        notice = nil
        writing = .finish
        return [.process(pending, finish: true, timeUp: timeUp)]
    }

    private mutating func written(_ state: String?, _ now: Date) -> [Effect] {
        guard let write = writing else { return [] }
        writing = nil
        if let state, state != "inprogress", state != "overdue" { return close(own: write == .finish) }
        tried = false
        if notice != .changedElsewhere { notice = nil }
        switch write {
        case .save(let fields):
            base = fields
            sent = nil
            let clean = QuizDraft.same(answers, base)
            let store: [Effect] = [clean ? .forget(page: page) : .store(page: page, draft)]
            if goal != nil { return store + reachGoal() }
            return clean ? store : store + [.scheduleSave]
        case .process(let fields, let target):
            base = fields
            sent = nil
            rendered = false
            notice = nil
            let done: [Effect] = [.forget(page: page)]
            if goal == .timeUp { goal = nil; return done + finish(timeUp: true) }
            switch target {
            case .page(let number): return done + show(number)
            case .summary, .timeUp: return done + showSummary()
            }
        case .finish:
            // Beantwortet, aber nicht abgegeben.
            writtenFinish = false
            carry = []
            notice = .notSubmitted
            return showSummary()
        }
    }

    private mutating func writeFailed(_ failure: Failure) -> [Effect] {
        guard let write = writing else { return [] }
        writing = nil
        let wanted = goal
        goal = nil
        if case .rejected(let text) = failure {
            notice = .rejected(text)
            if write == .finish { writtenFinish = false; finishRejected = true; carry = [] }
            phase = .uncertain
            return check()
        }
        switch write {
        case .save(let fields), .process(let fields, _):
            phase = .answering
            notice = .offline
            sent = fields
            stale = true
            let store: [Effect] = [.store(page: page, draft)]
            guard wanted == .timeUp else { return store }
            phase = .uncertain
            return store + check()
        case .finish:
            phase = .uncertain
            return check()
        }
    }

    private mutating func compared(_ server: [QuizField]) -> [Effect] {
        checking = false
        guard phase == .answering, rendered else { return [] }
        if draft.merged(onto: server).conflict {
            let store: [Effect] = [.store(page: page, draft)]
            let wasTimeUp = goal == .timeUp
            notice = .changedElsewhere
            // Die Zeit ist um: der Serverstand wird abgegeben, nicht überschrieben.
            if wasTimeUp { rendered = false; goal = nil; return store + finish(timeUp: true) }
            return store + show(page)
        }
        if notice == .offline { notice = nil }
        stale = false
        sent = nil
        base = server
        guard QuizDraft.sameSequence(answers, server) else {
            // Der letzte Schritt kam an; die Seite braucht frische Laufnummern.
            let store: Effect = QuizDraft.same(answers, server) ? .forget(page: page) : .store(page: page, draft)
            if goal == .timeUp, QuizDraft.same(answers, server) { rendered = false; return [store] + reachGoal() }
            return [store] + show(page) // Bei Zeitablauf gibt der nächste Takt ab.
        }
        if goal != nil { return reachGoal() }
        guard !QuizDraft.same(answers, server) else { return [.forget(page: page)] }
        return [.store(page: page, draft)] + save()
    }

    private mutating func compareFailed(_ failure: Failure) -> [Effect] {
        checking = false
        let wanted = goal
        goal = nil
        if case .rejected(let text) = failure {
            notice = .rejected(text)
            phase = .uncertain
            return check()
        }
        stale = true
        notice = .offline
        if wanted == .timeUp { phase = .uncertain }
        return []
    }

    // MARK: Zeit und Netz

    private mutating func tick(_ now: Date) -> [Effect] {
        guard expired(now), !timeUpSent, goal != .timeUp else { return [] }
        switch phase {
        case .answering:
            // Die Seite steht noch nicht in der Ansicht: gleich danach.
            guard rendered else { return [] }
            return leave(.timeUp)
        case .moving:
            goal = .timeUp
            return []
        case .summary:
            return writing == nil && !checking ? finish(timeUp: true) : []
        default: return []
        }
    }

    /// Zurück aus dem Hintergrund: Inzwischen kann die Zeit um oder der Versuch im Browser weitergegangen sein.
    private mutating func returned(_ now: Date) -> [Effect] {
        guard writing == nil, !checking else { return [] }
        if expired(now) {
            guard phase != .submitting, phase != .loading else { return [] }
            if phase == .answering || phase == .summary { phase = .uncertain }
            return check()
        }
        return phase == .answering && rendered ? compare() : []
    }

    private mutating func online(_ event: Event) -> [Effect] {
        guard writing == nil, !checking else { return [] }
        if phase == .uncertain { return check() }
        guard phase == .answering, rendered, stale || event == .retry else { return [] }
        return compare()
    }

    private mutating func close(own: Bool) -> [Effect] {
        phase = .closed
        writing = nil
        checking = false
        goal = nil
        // Ohne eigene bestätigte Abgabe bleibt der Entwurf auf dem Gerät.
        return (own ? [.forgetAll] : []) + [.loadReview]
    }
}
