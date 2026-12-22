import Foundation
import Network
import Observation

extension SchoolStore {
    /// Der eine Zwischenspeicher der App.
    static let shared = SchoolStore(isForbidden: { error in
        if case SchoolClient.UntisModuleError.permission = error { return true }
        return (error as? SchoolClient.EduvidualError) == .accessDenied
    })

    /// Bereich der Eduvidual-Daten eines Profils; ohne `account` alle Konten.
    static func eduvidualScope(_ profile: String, account: String? = nil) -> String {
        guard let account else { return profile + "/edu" }
        return profile + "/edu/" + EduvidualCache.profileKey(server: account, school: "", username: "")
    }
}

extension Entry {
    /// Die Schule bietet den Bereich nicht an: gesperrt oder gar nicht vorhanden.
    var notOffered: Bool { failure == .forbidden || (snapshot == nil && (error as? SchoolClient.UntisModuleError) == .unavailable) }
    /// Die letzte Antwort war „gesperrt“ oder „gibt es hier nicht“. Ein Netzfehler zählt nie dazu.
    var denied: Bool { failure == .forbidden || (error as? SchoolClient.UntisModuleError) == .unavailable }
    /// Geladen oder nicht angeboten; „noch nie geladen“ darf nie als „nichts da“ gelten.
    var isKnown: Bool { snapshot != nil || notOffered }
}

/// Wie ein Datensatz geladen wird.
enum LoadMode: Sendable {
    /// Nur den gespeicherten Stand zeigen.
    case saved
    /// Neu laden, wenn älter als die Frist.
    case normal
    /// Im Hintergrund, mit der Frist fürs Vorausladen.
    case prefetch
    /// Vom Nutzer verlangt.
    case force
    /// Nach einem Schreibvorgang: ein noch laufender älterer Abruf zählt nicht.
    case afterWrite
}

/// Alle Schuldaten des offenen Profils. Ansichten lesen nur von hier; geladen wird über `SchoolStore`, also immer zuerst der
/// gespeicherte Stand. Ergebnisse eines inzwischen gewechselten Profils oder Kontos werden verworfen.
///
/// Neuer Datensatz: Eigenschaft `Entry<T>`, eine `load…`-Funktion und ihr Aufruf in `loadAll`.
@MainActor
@Observable
final class SchoolData {
    /// Je Sitzung ein eigener Client: Noch wartende Abrufe eines verlassenen Profils laufen nie mit der neuen Anmeldung.
    private(set) var client = SchoolClient()
    let store = SchoolStore.shared

    /// Bereich im Store (Profil); leer, solange niemand angemeldet ist.
    private(set) var scope = ""
    /// Bereich des verbundenen Eduvidual-Kontos; leer ohne Verbindung.
    private(set) var eduScope = ""

    private(set) var exams = Entry<[UntisModuleItem]>()
    private(set) var homework = Entry<[UntisModuleItem]>()
    private(set) var absences = Entry<[AbsenceEntry]>()
    private(set) var grades = Entry<[UntisGrade]>()
    private(set) var messages = Entry<[UntisMessage]>()
    private(set) var news = Entry<[UntisNewsItem]>()
    private(set) var newsDay = 0
    private(set) var calendar = Entry<SchoolCalendar>()
    private(set) var subjectNames = Entry<[String: String]>()
    private(set) var courses = Entry<[SchoolCourse]>()
    private(set) var deadlines = Entry<[EduvidualDeadline]>()
    // Bereiche, die nicht jede Schule freigibt: Ihr Eintrag erscheint erst nach einer erfolgreichen Antwort.
    /// Ungelesene Nachrichten laut WebUntis.
    private(set) var messageStatus = Entry<Int>()
    private(set) var messageRules = Entry<UntisMessagePermissions>()
    private(set) var sentMessages = Entry<[UntisMessage]>()
    private(set) var officeClasses = Entry<[UntisClass]>()
    private(set) var classServices = Entry<[SchoolRecord]>()
    private(set) var exemptions = Entry<[SchoolRecord]>()
    private(set) var register = Entry<[SchoolRecord]>()
    /// Funktionen, die Eduvidual laut Website-Info anbietet. Eigener Datensatz, damit Einträge auch offline und sofort da sind.
    private(set) var functions = Entry<[String]>()
    private(set) var events = Entry<[EduvidualEvent]>()
    private(set) var conversations = Entry<[EduvidualConversation]>()
    private(set) var directUnread = Entry<Int>()
    /// Stundenpläne nach Schlüssel: `week-<Montag>`, `plan-<Art>-<Id>-<Montag>`.
    private var lessonSets: [String: Entry<[SchoolLesson]>] = [:]
    private var entitySets: [Int: Entry<[UntisEntity]>] = [:]

    @ObservationIgnored private var epoch = 0
    /// Eduvidual-Anmeldung merken: Nur dann bleiben Dateien und Entwürfe dazu auf dem Gerät.
    @ObservationIgnored private(set) var keepFiles = false
    /// „Anmeldung merken“ ist an: Nur dann bleiben Entwürfe auf dem Gerät.
    @ObservationIgnored private(set) var persistent = false
    @ObservationIgnored private var prefetchTask: Task<Void, Never>?
    nonisolated private static let network: NWPathMonitor = {
        let monitor = NWPathMonitor()
        monitor.start(queue: .global(qos: .utility))
        return monitor
    }()

    /// Startet die Netzbeobachtung früh: Direkt nach dem Start kennt sie die Verbindung noch nicht.
    init() { _ = Self.network }

    // MARK: Abgeleitetes

    var school: SchoolCalendar { calendar.value ?? SchoolCalendar() }
    var names: [String: String] { subjectNames.value ?? [:] }
    /// Ungelesen laut WebUntis; ohne diese Auskunft zählt die geladene Liste.
    var schoolUnread: Int {
        let known = messageStatus.denied ? nil : messageStatus.value
        return known ?? UntisMessages.unreadCount(messages.value ?? [])
    }
    var unread: Int { schoolUnread + (hasDirectMessages ? directUnread.value ?? 0 : 0) }

    /// Was Eduvidual anbietet; unbekannt heißt „nicht anbieten“.
    var offered: Set<String> { functions.failure == .forbidden ? [] : Set(functions.value ?? []) }
    func offers(_ names: String...) -> Bool { names.allSatisfy(offered.contains) }
    var hasDirectMessages: Bool { !eduScope.isEmpty && offers("core_message_get_conversations", "core_message_get_conversation_messages") }
    var hasOfficeHours: Bool { !officeClasses.denied && !(officeClasses.value ?? []).isEmpty }
    /// Dienste, Befreiungen und Klassenbuch: sichtbar, sobald ein Bereich etwas enthält, das die App erkennt.
    var hasServices: Bool { [classServices, exemptions, register].contains { !$0.denied && !($0.value ?? []).isEmpty } }
    var year: ClosedRange<Int> { school.schoolYear(containing: Date()) }

    func week(_ monday: Date) -> Entry<[SchoolLesson]> { self[lessons: Self.weekKey(monday)] }
    func plan(_ entity: UntisEntity, _ monday: Date) -> Entry<[SchoolLesson]> { self[lessons: Self.planKey(entity, monday)] }
    func entities(_ kind: EntityKind) -> Entry<[UntisEntity]> { self[entities: kind.rawValue] }

    /// Stunden ab heute aus dieser und der nächsten Woche.
    var upcomingLessons: [SchoolLesson] {
        let today = Self.number(Date()), monday = Self.monday(Date())
        return [monday, Self.adding(7, to: monday)].flatMap { week($0).value ?? [] }.filter { $0.date >= today }
    }
    var upcomingExams: [UntisModuleItem] { Self.upcoming(exams.value) }
    var upcomingHomework: [UntisModuleItem] { Self.upcoming(homework.value) }

    private static func upcoming(_ items: [UntisModuleItem]?) -> [UntisModuleItem] {
        let range = number(Date())...number(adding(45, to: Date()))
        return (items ?? []).filter { range.contains($0.date) }
    }

    private subscript(lessons key: String) -> Entry<[SchoolLesson]> {
        get { lessonSets[key] ?? Entry() }
        set { lessonSets[key] = newValue }
    }
    private subscript(entities kind: Int) -> Entry<[UntisEntity]> {
        get { entitySets[kind] ?? Entry() }
        set { entitySets[kind] = newValue }
    }

    nonisolated static func number(_ date: Date) -> Int { AbsenceStats.number(date, .current) }
    nonisolated static func adding(_ days: Int, to date: Date) -> Date { Calendar.current.date(byAdding: .day, value: days, to: date) ?? date }
    nonisolated static func monday(_ date: Date) -> Date {
        var calendar = Calendar.current; calendar.firstWeekday = 2; calendar.minimumDaysInFirstWeek = 4
        return calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }
    private static func weekKey(_ monday: Date) -> String { "week-\(number(monday))" }
    private static func planKey(_ entity: UntisEntity, _ monday: Date) -> String { "plan-\(entity.type)-\(entity.id)-\(number(monday))" }

    // MARK: Profil und Konto

    /// Öffnet ein Profil und zeigt sofort dessen gespeicherten Stand. Ohne `persistent` bleibt alles nur im Arbeitsspeicher.
    func open(server: String, school: String, username: String, persistent: Bool) async {
        epoch += 1
        let current = epoch
        let profile = EduvidualCache.profileKey(server: server, school: school, username: username)
        let monday = Self.monday(Date())
        self.persistent = persistent
        await store.setPersistent(persistent, scope: profile)
        if persistent {
            let weeks = (-CachePolicy.weeksBefore...CachePolicy.weeksAfter).map { Self.number(Self.adding($0 * 7, to: monday)) }
            await store.adoptTimetable(scope: profile, server: server, school: school, username: username, weeks: weeks)
        }
        guard current == epoch else { return }
        scope = profile
        await loadAll(week: monday, mode: .saved)
    }

    /// Beendet die Sitzung: leert nur die Anzeige, nicht den Speicher. Den alten Client meldet der Aufrufer ab.
    func close() {
        epoch += 1
        scope = ""
        client = SchoolClient()
        exams = Entry(); homework = Entry(); absences = Entry(); grades = Entry(); messages = Entry()
        news = Entry(); newsDay = 0; calendar = Entry(); subjectNames = Entry()
        lessonSets = [:]; entitySets = [:]
        messageStatus = Entry(); messageRules = Entry(); sentMessages = Entry()
        officeClasses = Entry(); classServices = Entry(); exemptions = Entry(); register = Entry()
        persistent = false
        closeEduvidual()
    }

    func openEduvidual(account: String, persistent: Bool) async {
        let profile = scope
        guard !profile.isEmpty else { return }
        closeEduvidual()
        let target = SchoolStore.eduvidualScope(profile, account: account)
        await store.setPersistent(persistent, scope: SchoolStore.eduvidualScope(profile))
        if persistent { await store.adoptEduvidual(scope: target, profile: profile, account: account) }
        guard profile == scope else { return }
        keepFiles = persistent
        eduScope = target
        await loadCourses(.saved)
        await loadDeadlines(.saved)
        await loadEduvidualExtras(.saved)
    }

    func closeEduvidual() {
        prefetchTask?.cancel()
        eduScope = ""
        keepFiles = false
        courses = Entry(); deadlines = Entry()
        functions = Entry(); events = Entry(); conversations = Entry(); directUnread = Entry()
    }

    // MARK: Laden

    /// Zeigt zuerst den gespeicherten Stand und ersetzt ihn, sobald neue Daten da sind. Kehrt zurück, wenn beides geschehen ist.
    private func load<T: Codable & Sendable>(_ path: ReferenceWritableKeyPath<SchoolData, Entry<T>>, key: String, policy: CachePolicy,
                                             mode: LoadMode, eduvidual: Bool = false,
                                             fetch: @escaping @Sendable () async throws -> T) async {
        let target = eduvidual ? eduScope : scope
        guard !target.isEmpty else { return }
        func stillOpen() -> Bool { target == (eduvidual ? eduScope : scope) }
        if self[keyPath: path].snapshot == nil {
            let saved = await store.peek(T.self, scope: target, key: key)
            guard stillOpen() else { return }
            if self[keyPath: path].snapshot == nil { self[keyPath: path].snapshot = saved }
        }
        if mode == .saved { return }
        self[keyPath: path].loading = true
        let entry = await refresh(T.self, scope: target, key: key, policy: policy, mode: mode, fetch: fetch)
        guard stillOpen() else { return }
        self[keyPath: path] = entry
    }

    private func refresh<T: Codable & Sendable>(_ type: T.Type, scope: String, key: String, policy: CachePolicy, mode: LoadMode,
                                                fetch: @escaping @Sendable () async throws -> T) async -> Entry<T> {
        if mode == .afterWrite { await store.invalidate(scope: scope, key: key) }
        return await store.refresh(type, scope: scope, key: key, policy: policy, force: mode == .force || mode == .afterWrite,
                                   prefetch: mode == .prefetch, fetch: fetch)
    }

    func loadWeek(_ monday: Date, _ mode: LoadMode = .normal) async {
        let from = Self.number(monday), through = Self.number(Self.adding(6, to: monday)), client = self.client
        await load(\SchoolData.[lessons: Self.weekKey(monday)], key: Self.weekKey(monday), policy: .timetable, mode: mode) {
            try await client.timetable(from: from, through: through)
        }
    }

    func loadExams(_ mode: LoadMode = .normal) async {
        let year = self.year, client = self.client
        await load(\SchoolData.exams, key: "exams", policy: .school, mode: mode) {
            try await client.untisModule(.exams, from: year.lowerBound, through: year.upperBound)
        }
    }

    /// Sechs Monate zurück und voraus.
    func loadHomework(_ mode: LoadMode = .normal) async {
        let now = Date(), client = self.client
        let from = Self.number(Calendar.current.date(byAdding: .month, value: -6, to: now) ?? now)
        let through = Self.number(Calendar.current.date(byAdding: .month, value: 6, to: now) ?? now)
        await load(\SchoolData.homework, key: "homework", policy: .school, mode: mode) {
            try await client.untisModule(.homeworks, from: from, through: through)
        }
    }

    func loadAbsences(_ mode: LoadMode = .normal) async {
        let year = self.year, client = self.client
        await load(\SchoolData.absences, key: "absences", policy: .school, mode: mode) {
            try await client.untisAbsences(from: year.lowerBound, through: year.upperBound)
        }
    }

    func loadGrades(_ mode: LoadMode = .normal) async {
        let from = year.lowerBound, through = Self.number(Date()), client = self.client
        await load(\SchoolData.grades, key: "grades", policy: .school, mode: mode) {
            try await client.untisGrades(from: from, through: through)
        }
    }

    func loadMessages(_ mode: LoadMode = .normal) async {
        let client = self.client, store = self.store, scope = self.scope
        await load(\SchoolData.messages, key: "messages", policy: .school, mode: mode) {
            let fresh = try await client.untisMessages()
            let previous = await store.peek([UntisMessage].self, scope: scope, key: "messages")?.value ?? []
            return UntisMessages.sorted(UntisMessages.merge(fresh: fresh, previous: previous))
        }
    }

    /// Neuigkeiten gelten nur für ihren Tag.
    func loadNews(_ mode: LoadMode = .normal) async {
        let day = Self.number(Date()), client = self.client
        if newsDay != day { news = Entry(); newsDay = day }
        await load(\SchoolData.news, key: "news-\(day)", policy: .school, mode: mode) { try await client.untisNews(day: day) }
    }

    func loadCalendar(_ mode: LoadMode = .normal) async {
        let client = self.client
        await load(\SchoolData.calendar, key: "calendar", policy: .master, mode: mode) { try await client.untisSchoolCalendar() }
    }

    func loadSubjectNames(_ mode: LoadMode = .normal) async {
        let client = self.client
        await load(\SchoolData.subjectNames, key: "subjects", policy: .master, mode: mode) { try await client.untisSubjectNames() }
    }

    func loadEntities(_ kind: EntityKind, _ mode: LoadMode = .normal) async {
        let client = self.client
        await load(\SchoolData.[entities: kind.rawValue], key: "entities-\(kind.rawValue)", policy: .master, mode: mode) {
            try await client.untisEntities(kind)
        }
    }

    /// Wochenplan einer Lehrkraft, Klasse, eines Raums oder Fachs.
    func loadPlan(_ entity: UntisEntity, _ monday: Date, _ mode: LoadMode = .normal) async {
        let from = Self.number(monday), through = Self.number(Self.adding(6, to: monday)), client = self.client
        await load(\SchoolData.[lessons: Self.planKey(entity, monday)], key: Self.planKey(entity, monday), policy: .foreign, mode: mode) {
            try await client.timetable(from: from, through: through, element: entity)
        }
    }

    /// Belegung eines Raums an einem Tag.
    func roomDay(_ room: UntisEntity, day: Int) async -> Entry<[SchoolLesson]> {
        let client = self.client
        guard !scope.isEmpty else { return Entry() }
        return await refresh([SchoolLesson].self, scope: scope, key: "room-\(day)-\(room.id)", policy: .foreign, mode: .normal) {
            try await client.timetable(from: day, through: day, element: room)
        }
    }

    /// Eigene Stunden eines längeren zurückliegenden Zeitraums (für Fragen nach Prüfungsergebnissen).
    func pastLessons(from: Int, through: Int) async -> [SchoolLesson] {
        let client = self.client, target = scope
        guard !target.isEmpty else { return [] }
        return await refresh([SchoolLesson].self, scope: target, key: "past-\(from)-\(through)", policy: .timetable, mode: .prefetch) {
            try await client.timetable(from: from, through: through)
        }.value ?? []
    }

    func loadCourses(_ mode: LoadMode = .normal) async {
        let client = self.client
        await load(\SchoolData.courses, key: "courses", policy: .eduvidual, mode: mode, eduvidual: true) { try await client.eduvidualCourses() }
    }

    func loadDeadlines(_ mode: LoadMode = .normal) async {
        let client = self.client
        await load(\SchoolData.deadlines, key: "deadlines", policy: .eduvidual, mode: mode, eduvidual: true) { try await client.eduvidualOpenDeadlines() }
    }

    /// Beliebiger Eduvidual-Datensatz einer Detailansicht.
    func eduvidual<T: Codable & Sendable>(_ type: T.Type, _ resource: String, _ mode: LoadMode,
                                          fetch: @escaping @Sendable () async throws -> T) async -> Entry<T> {
        guard !eduScope.isEmpty else { return Entry() }
        if mode == .saved { return Entry(snapshot: await store.peek(type, scope: eduScope, key: resource)) }
        return await refresh(type, scope: eduScope, key: resource, policy: .eduvidual, mode: mode, fetch: fetch)
    }

    func courseContents(_ courseID: Int, _ mode: LoadMode) async -> Entry<[SchoolCourseSection]> {
        let client = self.client
        return await eduvidual([SchoolCourseSection].self, "contents-\(courseID)", mode) { try await client.eduvidualContents(courseID: courseID) }
    }

    func notifications(_ mode: LoadMode) async -> Entry<[MoodleNotification]> {
        let client = self.client
        return await eduvidual([MoodleNotification].self, "notifications", mode) { try await client.moodleNotifications() }
    }

    // MARK: Nicht überall freigegeben

    func loadMessageStatus(_ mode: LoadMode = .normal) async {
        let client = self.client
        await load(\SchoolData.messageStatus, key: "message-status", policy: .school, mode: mode) { try await client.untisUnread() }
    }

    func loadMessageRules(_ mode: LoadMode = .normal) async {
        let client = self.client
        await load(\SchoolData.messageRules, key: "message-rules", policy: .school, mode: mode) { try await client.untisPermissions() }
    }

    func loadSentMessages(_ mode: LoadMode = .normal) async {
        guard messageRules.value?.showSent == true else { return }
        let client = self.client
        await load(\SchoolData.sentMessages, key: "messages-sent", policy: .school, mode: mode) { try await client.untisSent() }
    }

    func loadOfficeClasses(_ mode: LoadMode = .normal) async {
        let client = self.client
        await load(\SchoolData.officeClasses, key: "office-classes", policy: .master, mode: mode) { try await client.officeClasses() }
    }

    /// Dienste, Befreiungen und Klassenbucheinträge des Schuljahrs.
    func loadServices(_ mode: LoadMode = .normal) async {
        let from = year.lowerBound, through = year.upperBound, client = self.client
        await load(\SchoolData.classServices, key: "class-services", policy: .school, mode: mode) { try await client.classServices(from: from, through: through) }
        await load(\SchoolData.exemptions, key: "exemptions", policy: .school, mode: mode) { try await client.exemptions(from: from, through: through) }
        await load(\SchoolData.register, key: "register", policy: .school, mode: mode) { try await client.registerEntries(from: from, through: through) }
    }

    func loadFunctions(_ mode: LoadMode = .normal) async {
        let client = self.client
        await load(\SchoolData.functions, key: "functions", policy: .eduvidual, mode: mode, eduvidual: true) { try await client.eduvidualFunctions() }
    }

    func loadEvents(_ mode: LoadMode = .normal) async {
        guard offers("core_calendar_get_calendar_upcoming_view") else { return }
        let client = self.client
        await load(\SchoolData.events, key: "events", policy: .eduvidual, mode: mode, eduvidual: true) { try await client.upcomingEvents() }
    }

    func loadConversations(_ mode: LoadMode = .normal) async {
        guard hasDirectMessages else { return }
        let client = self.client
        await load(\SchoolData.conversations, key: "conversations", policy: .eduvidual, mode: mode, eduvidual: true) { try await client.conversations() }
    }

    func loadDirectUnread(_ mode: LoadMode = .normal) async {
        guard hasDirectMessages, offers("core_message_get_unread_conversations_count") else { return }
        let client = self.client
        await load(\SchoolData.directUnread, key: "direct-unread", policy: .eduvidual, mode: mode, eduvidual: true) { try await client.unreadConversations() }
    }

    /// Zuerst, was Eduvidual anbietet, dann nur das.
    func loadEduvidualExtras(_ mode: LoadMode) async {
        await loadFunctions(mode)
        await loadEvents(mode)
        await loadDirectUnread(mode)
        if mode == .saved { await loadConversations(mode) }
    }

    /// Beliebiger WebUntis-Datensatz einer Detailansicht.
    func untis<T: Codable & Sendable>(_ type: T.Type, _ resource: String, policy: CachePolicy, _ mode: LoadMode,
                                      fetch: @escaping @Sendable () async throws -> T) async -> Entry<T> {
        guard !scope.isEmpty else { return Entry() }
        if mode == .saved { return Entry(snapshot: await store.peek(type, scope: scope, key: resource)) }
        return await refresh(type, scope: scope, key: resource, policy: policy, mode: mode, fetch: fetch)
    }

    // MARK: Schreiben

    func reportAbsence(_ report: AbsenceReport) async throws {
        try await client.reportAbsence(report)
        await loadAbsences(.afterWrite)
    }

    /// Lädt den Volltext (WebUntis markiert dabei als gelesen); ohne Netz wird nur lokal als gelesen markiert.
    func openMessage(_ message: UntisMessage) async -> UntisMessage {
        guard !(message.fullLoaded && message.isRead) else { return message }
        let target = scope
        var next = message
        if let opened = try? await client.untisMessageDetail(message) { next = opened } else { next.isRead = true }
        guard target == scope else { return next }
        if !message.isRead, let status = messageStatus.snapshot, status.value > 0 {
            messageStatus.snapshot = Snapshot(value: status.value - 1, savedAt: status.savedAt)
            await store.put(status.value - 1, scope: target, key: "message-status", savedAt: status.savedAt)
        }
        await replace(next, in: target)
        return next
    }

    private func replace(_ message: UntisMessage, in target: String) async {
        guard target == scope, let snapshot = messages.snapshot, let index = snapshot.value.firstIndex(where: { $0.id == message.id }) else { return }
        var list = snapshot.value
        list[index] = message
        messages.snapshot = Snapshot(value: list, savedAt: snapshot.savedAt)
        await store.put(list, scope: target, key: "messages", savedAt: snapshot.savedAt)
    }

    /// Lesebestätigung, nur nach Antippen. Bei unklarem Ausgang zählt, was WebUntis danach meldet.
    func confirmMessage(_ message: UntisMessage) async -> (message: UntisMessage, outcome: UntisWrite.Outcome) {
        let target = scope
        var next = message, outcome = UntisWrite.Outcome.done
        do { try await client.untisConfirm(message.id) } catch { outcome = error as? UntisWrite.Outcome ?? .notSent }
        if outcome == .unknown {
            await loadMessages(.afterWrite)
            if target == scope, messages.failure == nil, let found = messages.value?.first(where: { $0.id == message.id }), found.needsConfirmation == false { outcome = .done }
        }
        guard outcome == .done else { return (message, outcome) }
        next.needsConfirmation = false
        await replace(next, in: target)
        return (next, .done)
    }

    /// Sendet genau einmal. Kommt keine Antwort, entscheidet der Gesendet-Ordner; steht die Nachricht dort nicht, bleibt der Ausgang unklar.
    func sendMessage(_ draft: UntisMessageDraft, reply: UntisMessage?) async -> UntisWrite.Outcome {
        let client = self.client, since = Date().addingTimeInterval(-60), known = Set((sentMessages.value ?? []).map(\.id))
        let readable = messageRules.value?.showSent == true
        var outcome = UntisWrite.Outcome.done
        do { try await client.untisSend(draft, reply: reply) } catch { outcome = error as? UntisWrite.Outcome ?? .notSent }
        if outcome == .unknown, readable, let sent = try? await client.untisSent() {
            let subject = reply.map { UntisWrite.replySubject($0.subject) } ?? draft.subject
            if UntisMessages.contains(sent.filter { !known.contains($0.id) }, subject: subject, since: since) { outcome = .done }
        }
        if outcome == .done { await loadSentMessages(.afterWrite) }
        return outcome
    }

    /// Wie `sendMessage`, für eine Unterhaltung in Eduvidual.
    func sendDirectMessage(_ conversation: Int, text: String) async -> UntisWrite.Outcome {
        let client = self.client
        let since = Date().addingTimeInterval(await client.eduvidualClock - 60)
        do { try await client.sendDirectMessage(conversation: conversation, text: text) } catch {
            guard let outcome = error as? UntisWrite.Outcome, outcome == .unknown else { return error as? UntisWrite.Outcome ?? .notSent }
            guard let list = try? await client.directMessages(conversation), EduvidualDirectMessage.contains(list, text: text, since: since) else { return .unknown }
        }
        await loadConversations(.afterWrite)
        return .done
    }

    /// Häkchen im gespeicherten Kursinhalt nachziehen, damit es auch offline stimmt.
    func saveTick(_ activity: Int, done: Bool, courseID: Int) async {
        let target = eduScope, key = "contents-\(courseID)"
        guard !target.isEmpty, let saved = await store.peek([SchoolCourseSection].self, scope: target, key: key) else { return }
        await store.put(saved.value.ticking(activity, done: done), scope: target, key: key, savedAt: saved.savedAt)
    }

    // MARK: Alles aktualisieren

    /// Aktualisiert parallel, was älter als seine Frist ist (oder mit `.force` alles), und lädt danach im Hintergrund voraus.
    func refreshAll(week: Date, _ mode: LoadMode = .normal) async {
        let current = epoch
        await loadAll(week: week, mode: mode)
        guard current == epoch, !scope.isEmpty else { return }
        prefetchTask?.cancel()
        prefetchTask = Task { await self.prefetch() }
    }

    private func loadAll(week: Date, mode: LoadMode) async {
        let monday = Self.monday(Date())
        // Eigene Woche zuerst: die vier Plätze werden der Reihe nach vergeben.
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.loadWeek(week, mode) }
            if week != monday { group.addTask { await self.loadWeek(monday, mode) } }
            group.addTask { await self.loadHomework(mode) }
            group.addTask { await self.loadExams(mode) }
            group.addTask { await self.loadMessages(mode) }
            group.addTask { await self.loadWeek(Self.adding(7, to: monday), mode) }
            group.addTask { await self.loadAbsences(mode) }
            group.addTask { await self.loadDeadlines(mode) }
            group.addTask { await self.loadNews(mode) }
            group.addTask { await self.loadCourses(mode) }
            group.addTask { await self.loadGrades(mode) }
            group.addTask { await self.loadMessageStatus(mode) }
            group.addTask {
                await self.loadMessageRules(mode)
                if mode == .saved { await self.loadSentMessages(mode) }
            }
            group.addTask { await self.loadEduvidualExtras(mode) }
            if mode == .saved {
                group.addTask { await self.loadOfficeClasses(mode) }
                group.addTask { await self.loadServices(mode) }
            }
            // Stammdaten ändern sich fast nie: auch beim Ziehen zum Aktualisieren gilt ihre eigene Frist.
            group.addTask { await self.loadCalendar(mode == .saved ? .saved : .normal) }
            group.addTask { await self.loadSubjectNames(mode == .saved ? .saved : .normal) }
        }
    }

    /// Wochen −1 bis +4, Stammdaten, Kursinhalte und Dateien. Nacheinander, damit immer Plätze für das frei sind, was der Nutzer öffnet.
    private func prefetch() async {
        let target = scope, monday = Self.monday(Date())
        for offset in -CachePolicy.weeksBefore...CachePolicy.weeksAfter {
            guard !Task.isCancelled, target == scope else { return }
            await loadWeek(Self.adding(offset * 7, to: monday), .prefetch)
        }
        for kind in EntityKind.allCases {
            guard !Task.isCancelled, target == scope else { return }
            await loadEntities(kind, .prefetch)
        }
        await loadSentMessages(.prefetch)
        await loadOfficeClasses(.prefetch)
        guard !Task.isCancelled, target == scope else { return }
        await loadServices(.prefetch)
        await store.prune(scope: target, prefix: "week-", keep: CachePolicy.keepWeeks)
        await store.prune(scope: target, prefix: "past-", keep: CachePolicy.keepWeeks)
        await store.prune(scope: target, prefix: "news-", keep: 1)
        // ponytail: feste Obergrenzen für fremde Pläne; nach Alter löschen, falls das je zu viel Platz braucht.
        await store.prune(scope: target, prefix: "plan-", keep: 100)
        await store.prune(scope: target, prefix: "room-", keep: 2 * MasterData.limit)
        await store.prune(scope: target, prefix: "hours-", keep: 20)
        await store.prune(scope: target, prefix: "lesson-", keep: 100)
        await prefetchCourses()
    }

    private func prefetchCourses() async {
        let target = eduScope
        _ = await notifications(.prefetch)
        await loadConversations(.prefetch)
        var files: [SchoolCourseFile] = []
        for course in courses.value ?? [] where !CourseNames.isPast(course.title, now: Date()) {
            guard !Task.isCancelled, !target.isEmpty, target == eduScope else { return }
            let sections = await courseContents(course.id, .prefetch).value ?? []
            files += sections.flatMap(\.activities).flatMap { $0.files ?? [] }
        }
        guard keepFiles, target == eduScope, !Task.isCancelled else { return }
        await Self.prefetchFiles(files, client: client, store: store, profile: scope)
    }

    /// Lädt neue und geänderte Kursdateien, neueste zuerst, bis zur Speichergrenze.
    nonisolated private static func prefetchFiles(_ files: [SchoolCourseFile], client: SchoolClient, store: SchoolStore, profile: String) async {
        let disk = MaterialStore(), defaults = UserDefaults.standard
        let limitMb = fileLimitMb
        for file in files.sorted(by: { ($0.modified ?? 0) > ($1.modified ?? 0) }) {
            let setting = FilePrefetch(rawValue: defaults.string(forKey: FilePrefetch.settingKey) ?? "") ?? .standard
            let path = network.currentPath
            guard !Task.isCancelled, path.status == .satisfied, setting.allows(metered: path.isExpensive || path.isConstrained) else { return }
            guard file.size > 0, file.size <= MaterialStore.maxFileBytes,
                  !disk.isCurrent(profile: profile, key: file.url, name: file.name, modified: file.modified) else { continue }
            guard disk.totalBytes() + file.size <= limitMb * 1024 * 1024 else { return }
            guard let data = try? await store.limited({ try await client.downloadMaterial(file) }), !Task.isCancelled else { continue }
            _ = try? disk.save(data, profile: profile, key: file.url, name: file.name, modified: file.modified, limitMb: limitMb)
        }
    }

    nonisolated static var fileLimitMb: Int {
        let value = UserDefaults.standard.integer(forKey: FilePrefetch.limitKey)
        return value > 0 ? value : FilePrefetch.standardLimitMb
    }
}
