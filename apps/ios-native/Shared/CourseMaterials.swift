import Foundation

/// Kursfortschritt aus der Moodle-Abschlussverfolgung (nur Aktivitäten mit aktivierter Verfolgung zählen).
struct CourseProgress: Equatable {
    let done: Int
    let total: Int
    var fraction: Double { total == 0 ? 0 : Double(done) / Double(total) }

    init(done: Int, total: Int) { self.done = done; self.total = total }

    init(_ sections: [SchoolCourseSection]) {
        let tracked = sections.flatMap(\.activities).filter { ($0.tracking ?? 0) > 0 }
        // Moodle zählt erledigt, bestanden und nicht bestanden als abgeschlossen.
        self.init(done: tracked.filter { (1...3).contains($0.state ?? 0) }.count, total: tracked.count)
    }
}

/// Materialdateien aus Kursen: Offline-Kopien im App-Speicher, je Profil, mit Größenlimits.
struct MaterialStore {
    enum StoreError: Error, Equatable { case tooLarge, quotaExceeded, invalidName }

    static let maxFileBytes = 25 * 1024 * 1024
    private let directory: URL

    /// Bis 5.0.1 lagen die Dateien im Cache-Ordner, den iOS jederzeit leeren darf; sie ziehen einmal um.
    private static let standardDirectory: URL = {
        let name = "SchulpultMaterials-v1", files = FileManager.default
        let target = URL.applicationSupportDirectory.appendingPathComponent(name, isDirectory: true)
        let old = URL.cachesDirectory.appendingPathComponent(name, isDirectory: true)
        if !files.fileExists(atPath: target.path), files.fileExists(atPath: old.path) {
            try? files.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
            try? files.moveItem(at: old, to: target)
        }
        return target
    }()

    init(directory: URL? = nil) {
        self.directory = directory ?? Self.standardDirectory
    }

    /// Dateiname ohne Pfadanteile; leer, wenn nichts Brauchbares bleibt.
    static func safeName(_ name: String) -> String {
        let last = name.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? ""
        let cleaned = last.filter { !$0.isNewline && $0 != "\0" }.trimmingCharacters(in: .whitespaces)
        return cleaned == "." || cleaned == ".." ? "" : cleaned
    }

    private func folder(_ profile: String) -> URL { directory.appendingPathComponent(profile, isDirectory: true) }

    /// Eindeutiger Ort einer Datei: Kurs und Adresse gehen in den Ordnernamen ein, damit gleiche Namen sich nicht überschreiben.
    func location(profile: String, key: String, name: String) -> URL? {
        let safe = Self.safeName(name)
        guard !safe.isEmpty, !profile.isEmpty, !profile.contains("/") else { return nil }
        return folder(profile).appendingPathComponent(EduvidualCache.profileKey(server: key, school: "", username: ""), isDirectory: true)
            .appendingPathComponent(safe)
    }

    func exists(profile: String, key: String, name: String) -> Bool {
        location(profile: profile, key: key, name: name).map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }

    /// Liegt die Datei schon in der Fassung vor, die die Lehrkraft zuletzt hochgeladen hat (`modified` in Sekunden)?
    func isCurrent(profile: String, key: String, name: String, modified: Int?) -> Bool {
        guard let url = location(profile: profile, key: key, name: name),
              let saved = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date else { return false }
        return saved.timeIntervalSince1970 >= Double(modified ?? 0)
    }

    func save(_ data: Data, profile: String, key: String, name: String, modified: Int? = nil,
              limitMb: Int = FilePrefetch.standardLimitMb) throws -> URL {
        guard let url = location(profile: profile, key: key, name: name) else { throw StoreError.invalidName }
        guard data.count <= Self.maxFileBytes else { throw StoreError.tooLarge }
        let existing = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard totalBytes() - existing + data.count <= limitMb * 1024 * 1024 else { throw StoreError.quotaExceeded }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var excluded = directory
        var attributes = URLResourceValues()
        attributes.isExcludedFromBackup = true
        try? excluded.setResourceValues(attributes)
        #else
        try data.write(to: url, options: .atomic)
        #endif
        // Das Dateidatum ist die Fassung der Lehrkraft; so hängt der Vergleich nicht an der Geräteuhr.
        if let modified, modified > 0 {
            try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: Double(modified))], ofItemAtPath: url.path)
        }
        return url
    }

    func totalBytes(profile: String? = nil) -> Int {
        Self.size(of: profile.map(folder) ?? directory)
    }

    func clear(profile: String? = nil) throws {
        do { try FileManager.default.removeItem(at: profile.map(folder) ?? directory) }
        catch CocoaError.fileNoSuchFile { return }
    }

    static func size(of url: URL) -> Int {
        guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) else { return 0 }
        var total = 0
        for case let file as URL in walker {
            let values = try? file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            if values?.isRegularFile == true { total += values?.fileSize ?? 0 }
        }
        return total
    }

    /// „1,5 MB“ bzw. „1.5 MB“.
    static func format(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}
