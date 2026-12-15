import CryptoKit
import Foundation

struct EduvidualCache {
    struct Snapshot<T: Codable>: Codable {
        let value: T
        let savedAt: Date
    }

    final class Scope {
        let profile: String
        let account: String
        private let cache: EduvidualCache
        private var active = true

        init(profile: String, account: String, cache: EduvidualCache = EduvidualCache()) {
            self.profile = profile
            self.account = account
            self.cache = cache
        }

        func invalidate() { active = false }

        /// Profil und Konto, solange der Zugang gilt; danach `nil`, damit nichts mehr gelesen oder geschrieben wird.
        var identity: (profile: String, account: String)? { active ? (profile, account) : nil }

        func load<T: Codable>(_ type: T.Type, resource: String) -> Snapshot<T>? {
            guard active else { return nil }
            return cache.load(type, profile: profile, account: account, resource: resource)
        }

        func save<T: Codable>(_ value: T, resource: String, at: Date = Date()) {
            guard active else { return }
            cache.save(value, profile: profile, account: account, resource: resource, at: at)
        }
    }

    private static let maximumFileBytes = 2_000_000
    private static let maximumDetailEntries = 50
    private let directory: URL

    init(directory: URL = URL.cachesDirectory.appendingPathComponent("SchulpultEduvidual-v1", isDirectory: true)) {
        self.directory = directory
    }

    static func profileKey(server: String, school: String, username: String) -> String {
        let fields = [server.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                      school.trimmingCharacters(in: .whitespacesAndNewlines),
                      username.trimmingCharacters(in: .whitespacesAndNewlines)]
        return digest(fields)
    }

    private static func digest(_ fields: [String]) -> String {
        let identity = fields.map { "\($0.utf8.count):\($0)" }.joined()
        return SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func profile(_ key: String) -> URL {
        directory.appendingPathComponent(key, isDirectory: true)
    }

    private func file(_ key: String, account: String, resource: String) -> URL {
        let name = Self.digest([account, resource])
        return profile(key).appendingPathComponent(name + ".json")
    }

    func load<T: Codable>(_ type: T.Type, profile key: String, account: String, resource: String) -> Snapshot<T>? {
        let url = file(key, account: account, resource: resource)
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size <= Self.maximumFileBytes,
              let data = try? Data(contentsOf: url), data.count <= Self.maximumFileBytes else { return nil }
        return try? JSONDecoder().decode(Snapshot<T>.self, from: data)
    }

    func save<T: Codable>(_ value: T, profile key: String, account: String, resource: String, at: Date = Date()) {
        guard let data = try? JSONEncoder().encode(Snapshot(value: value, savedAt: at)),
              data.count <= Self.maximumFileBytes else { return }

        let url = file(key, account: account, resource: resource)
        let folder = url.deletingLastPathComponent()
        let files = FileManager.default
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            #if os(iOS)
            var excluded = profile(key)
            var attributes = URLResourceValues()
            attributes.isExcludedFromBackup = true
            try excluded.setResourceValues(attributes)
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            #else
            try data.write(to: url, options: .atomic)
            #endif
            let overview = file(key, account: account, resource: "courses")
            let paths = try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])
            let dated = paths.filter { $0.lastPathComponent != overview.lastPathComponent }.map { path in
                let modified = try? path.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                return (path, modified ?? .distantPast)
            }
            let oldest = dated.sorted { $0.1 > $1.1 }.dropFirst(Self.maximumDetailEntries)
            for (path, _) in oldest { try files.removeItem(at: path) }
        } catch { return }
    }

    func clear(profile key: String) throws {
        do { try FileManager.default.removeItem(at: profile(key)) }
        catch CocoaError.fileNoSuchFile { return }
    }
}

extension EduvidualCache {
    /// Belegter Speicher des Zwischenspeichers (alle Profile oder eines).
    func byteCount(profile key: String? = nil) -> Int {
        MaterialStore.size(of: key.map { directory.appendingPathComponent($0, isDirectory: true) } ?? directory)
    }

    func clearAll() throws {
        do { try FileManager.default.removeItem(at: directory) }
        catch CocoaError.fileNoSuchFile { return }
    }
}
