import Foundation
import CryptoKit

/// Stores timetable snapshots separately for each WebUntis account and week.
struct TimetableCache {
    struct Snapshot: Codable {
        let lessons: [SchoolLesson]
        let savedAt: Date
    }

    private let directory: URL

    init(directory: URL = URL.cachesDirectory.appendingPathComponent("SchulpultTimetable-v1", isDirectory: true)) {
        self.directory = directory
    }

    fileprivate func profileDirectory(server: String, school: String, username: String) -> URL {
        // Length-prefixed fields avoid collisions; credentials are never included.
        let fields = [server.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                      school.trimmingCharacters(in: .whitespacesAndNewlines),
                      username.trimmingCharacters(in: .whitespacesAndNewlines)]
        let identity = fields.map { "\($0.utf8.count):\($0)" }.joined()
        let digest = SHA256.hash(data: Data(identity.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(name, isDirectory: true)
    }

    func load(server: String, school: String, username: String, week: Int) -> Snapshot? {
        let profile = profileDirectory(server: server, school: school, username: username)
        guard let data = try? Data(contentsOf: profile.appendingPathComponent("\(week).json")) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    func save(_ lessons: [SchoolLesson], server: String, school: String, username: String, week: Int, at: Date = Date()) {
        let profile = profileDirectory(server: server, school: school, username: username)
        guard let data = try? JSONEncoder().encode(Snapshot(lessons: lessons, savedAt: at)) else { return }
        try? FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
        try? data.write(to: profile.appendingPathComponent("\(week).json"), options: .atomic)
    }

    func clear(server: String, school: String, username: String) {
        try? FileManager.default.removeItem(at: profileDirectory(server: server, school: school, username: username))
    }
}

/// Posteingang je Konto, im selben Ordner wie die Wochen (wird mit ihnen zusammen gelöscht).
extension TimetableCache {
    struct MessageSnapshot: Codable {
        let messages: [UntisMessage]
        let savedAt: Date
    }

    func loadMessages(server: String, school: String, username: String) -> MessageSnapshot? {
        let file = profileDirectory(server: server, school: school, username: username).appendingPathComponent("messages.json")
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(MessageSnapshot.self, from: data)
    }

    func saveMessages(_ messages: [UntisMessage], server: String, school: String, username: String, at: Date = Date()) {
        let profile = profileDirectory(server: server, school: school, username: username)
        guard let data = try? JSONEncoder().encode(MessageSnapshot(messages: messages, savedAt: at)) else { return }
        try? FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
        try? data.write(to: profile.appendingPathComponent("messages.json"), options: .atomic)
    }
}

/// Neuigkeiten des Tages je Konto (offline lesbar); `day` ist der Tag (yyyymmdd), für den sie geladen wurden.
extension TimetableCache {
    struct NewsSnapshot: Codable {
        let items: [UntisNewsItem]
        let day: Int
        let savedAt: Date
    }

    func loadNews(server: String, school: String, username: String) -> NewsSnapshot? {
        let file = profileDirectory(server: server, school: school, username: username).appendingPathComponent("news.json")
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(NewsSnapshot.self, from: data)
    }

    func saveNews(_ items: [UntisNewsItem], day: Int, server: String, school: String, username: String, at: Date = Date()) {
        let profile = profileDirectory(server: server, school: school, username: username)
        guard let data = try? JSONEncoder().encode(NewsSnapshot(items: items, day: day, savedAt: at)) else { return }
        try? FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
        try? data.write(to: profile.appendingPathComponent("news.json"), options: .atomic)
    }
}
