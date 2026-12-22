import Foundation

/// Gespeicherter Wert mit dem Zeitpunkt, zu dem er geladen wurde (das ist der „Stand“).
struct Snapshot<T: Codable>: Codable {
    let value: T
    let savedAt: Date
}
extension Snapshot: Sendable where T: Sendable {}

/// Ein Datensatz, wie ihn eine Ansicht braucht: letzter Stand, laufender Abruf und letzter Fehler.
struct Entry<T: Codable> {
    var snapshot: Snapshot<T>?
    var loading = false
    var failure: LoadFailure?
    /// Ursprünglicher Fehler, nur für genauere Texte (z. B. „Sitzung abgelaufen“).
    var error: Error?

    var value: T? { snapshot?.value }
    var savedAt: Date? { snapshot?.savedAt }
    var state: LoadState { .of(saved: snapshot != nil, loading: loading, failure: failure) }
}
extension Entry: Sendable where T: Sendable {}

/// Zwischenspeicher aller Schuldaten: zeigt sofort den letzten Stand und lädt nach Frist nach. Ein Datensatz hat höchstens einen
/// laufenden Abruf, insgesamt laufen höchstens vier. Ein Fehler lässt den gespeicherten Stand unverändert.
///
/// Ein `scope` ist ein Ordner je Konto („<Profil>“, „<Profil>/edu/<Konto>“); `clear` löscht ihn samt Unterordnern.
/// `fetch` darf selbst nie `refresh` aufrufen: es hält bereits einen der vier Plätze.
actor SchoolStore {
    private let directory: URL
    private let now: @Sendable () -> Date
    private let isForbidden: @Sendable (Error) -> Bool
    private var running: [String: (token: UUID, task: Task<Data, Error>)] = [:]
    /// Ohne „Anmeldung merken“ bleibt alles nur im Arbeitsspeicher.
    private var memoryOnly = Set<String>()
    private var memory: [String: Data] = [:]
    private var freeSlots = CachePolicy.maxParallel
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(directory: URL = URL.applicationSupportDirectory.appendingPathComponent("SchulpultStore-v1", isDirectory: true),
         now: @escaping @Sendable () -> Date = { Date() },
         isForbidden: @escaping @Sendable (Error) -> Bool = { ($0 as? LoadFailure) == .forbidden }) {
        self.directory = directory
        self.now = now
        self.isForbidden = isForbidden
    }

    // MARK: Lesen und laden

    /// Letzter Stand ohne Netz. Beschädigte oder veraltete Einträge zählen als nicht vorhanden.
    func peek<T: Codable>(_ type: T.Type, scope: String, key: String) -> Snapshot<T>? {
        let data = isMemoryOnly(scope) ? memory[id(scope, key)] : try? Data(contentsOf: file(scope, key))
        return data.flatMap { try? JSONDecoder().decode(Snapshot<T>.self, from: $0) }
    }

    /// Lädt neu, wenn der Stand älter als seine Frist ist oder `force` gilt; `prefetch` nimmt die Frist fürs Vorausladen.
    func refresh<T: Codable & Sendable>(_ type: T.Type, scope: String, key: String, policy: CachePolicy, force: Bool = false,
                                        prefetch: Bool = false, fetch: @escaping @Sendable () async throws -> T) async -> Entry<T> {
        let id = self.id(scope, key)
        let task: Task<Data, Error>
        if let current = running[id] {
            task = current.task
        } else {
            let saved = peek(type, scope: scope, key: key)
            if prefetch, policy.prefetchMinutes == nil { return Entry(snapshot: saved) }
            if !force, let saved, policy.isFresh(savedAt: saved.savedAt, now: now(), prefetch: prefetch) { return Entry(snapshot: saved) }
            let token = UUID()
            task = Task { try await self.load(token: token, scope: scope, key: key, fetch: fetch) }
            running[id] = (token: token, task: task)
        }
        do {
            let data = try await task.value
            let fresh = try JSONDecoder().decode(Snapshot<T>.self, from: data)
            return Entry(snapshot: fresh)
        } catch is CancellationError {
            // Bereich geleert oder Datensatz inzwischen neu geladen: kein Fehler, es gilt der aktuelle Stand.
            return Entry(snapshot: peek(type, scope: scope, key: key))
        } catch {
            return Entry(snapshot: peek(type, scope: scope, key: key), failure: isForbidden(error) ? .forbidden : .network, error: error)
        }
    }

    private func load<T: Codable & Sendable>(token: UUID, scope: String, key: String, fetch: @Sendable () async throws -> T) async throws -> Data {
        await acquire()
        defer { release() }
        let id = self.id(scope, key)
        let result: Result<T, Error>
        do {
            try Task.checkCancellation()
            result = .success(try await fetch())
        } catch { result = .failure(error) }
        guard running[id]?.token == token else { throw CancellationError() }
        running[id] = nil
        let data = try JSONEncoder().encode(Snapshot(value: try result.get(), savedAt: now()))
        write(data, scope: scope, key: key)
        return data
    }

    // MARK: Ändern

    /// Speichert einen Wert, der nicht über `refresh` kam (z. B. als gelesen markiert). Ohne `savedAt` gilt jetzt.
    func put<T: Codable>(_ value: T, scope: String, key: String, savedAt: Date? = nil) {
        guard let data = try? JSONEncoder().encode(Snapshot(value: value, savedAt: savedAt ?? now())) else { return }
        write(data, scope: scope, key: key)
        // Reihenfolge für `prune`.
        if let savedAt, !isMemoryOnly(scope) {
            try? FileManager.default.setAttributes([.modificationDate: savedAt], ofItemAtPath: file(scope, key).path)
        }
    }

    /// Nach einem Schreibvorgang: Ein noch laufender älterer Abruf wird verworfen, das nächste `refresh` lädt wirklich neu.
    func invalidate(scope: String, key: String) {
        running.removeValue(forKey: id(scope, key))?.task.cancel()
    }

    func clear(scope: String) {
        let prefix = scope + "/"
        for (id, entry) in running where id.hasPrefix(prefix) {
            entry.task.cancel()
            running[id] = nil
        }
        memory = memory.filter { !$0.key.hasPrefix(prefix) }
        try? FileManager.default.removeItem(at: folder(scope))
    }

    func setPersistent(_ persistent: Bool, scope: String) {
        if persistent { memoryOnly.remove(scope); return }
        if memoryOnly.insert(scope).inserted { try? FileManager.default.removeItem(at: folder(scope)) }
    }

    /// Behält von den Einträgen mit diesem Anfang nur die zuletzt gespeicherten.
    func prune(scope: String, prefix: String, keep: Int) {
        let key: URLResourceKey = .contentModificationDateKey
        let files = (try? FileManager.default.contentsOfDirectory(at: folder(scope), includingPropertiesForKeys: [key])) ?? []
        let dated = files.filter { $0.lastPathComponent.hasPrefix(prefix) }
            .map { ($0, (try? $0.resourceValues(forKeys: [key]).contentModificationDate) ?? .distantPast) }
        for (file, _) in dated.sorted(by: { $0.1 > $1.1 }).dropFirst(keep) { try? FileManager.default.removeItem(at: file) }
    }

    nonisolated func byteCount(scope: String) -> Int { MaterialStore.size(of: folder(scope)) }

    // MARK: Plätze

    /// Führt eine Übertragung außerhalb des Speichers (z. B. einen Download) auf einem der vier Plätze aus.
    func limited<R: Sendable>(_ work: @Sendable () async throws -> R) async rethrows -> R {
        await acquire()
        defer { release() }
        return try await work()
    }

    private func acquire() async {
        if freeSlots > 0 { freeSlots -= 1; return }
        await withCheckedContinuation { waiting.append($0) }
    }

    private func release() {
        if waiting.isEmpty { freeSlots += 1 } else { waiting.removeFirst().resume() }
    }

    // MARK: Dateien

    private nonisolated func id(_ scope: String, _ key: String) -> String { scope + "/" + key }
    private nonisolated func folder(_ scope: String) -> URL { directory.appendingPathComponent(scope, isDirectory: true) }
    private nonisolated func file(_ scope: String, _ key: String) -> URL { folder(scope).appendingPathComponent(key + ".json") }

    private func isMemoryOnly(_ scope: String) -> Bool { memoryOnly.contains { scope == $0 || scope.hasPrefix($0 + "/") } }

    private func write(_ data: Data, scope: String, key: String) {
        if isMemoryOnly(scope) { memory[id(scope, key)] = data; return }
        do {
            try FileManager.default.createDirectory(at: folder(scope), withIntermediateDirectories: true)
            #if os(iOS)
            var root = directory
            var attributes = URLResourceValues()
            attributes.isExcludedFromBackup = true
            try root.setResourceValues(attributes)
            try data.write(to: file(scope, key), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try data.write(to: file(scope, key), options: .atomic)
            #endif
        } catch { return } // Voller Speicher: der Wert ist trotzdem geladen, nur eben nicht für den nächsten Start.
    }
}

/// Übernahme der Zwischenspeicher bis 5.0.1. Danach sind sie leer und kosten beim nächsten Start nichts mehr.
extension SchoolStore {
    func adoptTimetable(_ old: TimetableCache = TimetableCache(), scope: String, server: String, school: String, username: String, weeks: [Int]) {
        for week in weeks where peek([SchoolLesson].self, scope: scope, key: "week-\(week)") == nil {
            guard let saved = old.load(server: server, school: school, username: username, week: week) else { continue }
            put(saved.lessons, scope: scope, key: "week-\(week)", savedAt: saved.savedAt)
        }
        if peek([UntisMessage].self, scope: scope, key: "messages") == nil, let saved = old.loadMessages(server: server, school: school, username: username) {
            put(saved.messages, scope: scope, key: "messages", savedAt: saved.savedAt)
        }
        old.clear(server: server, school: school, username: username)
    }

    func adoptEduvidual(_ old: EduvidualCache = EduvidualCache(), scope: String, profile: String, account: String) {
        func adopt<T: Codable>(_ type: T.Type, _ resource: String) -> T? {
            guard let saved = old.load(type, profile: profile, account: account, resource: resource) else { return nil }
            if peek(type, scope: scope, key: resource) == nil { put(saved.value, scope: scope, key: resource, savedAt: saved.savedAt) }
            return saved.value
        }
        for course in adopt([SchoolCourse].self, "courses") ?? [] { _ = adopt([SchoolCourseSection].self, "contents-\(course.id)") }
        _ = adopt([MoodleNotification].self, "notifications")
        try? old.clear(profile: profile)
    }
}
