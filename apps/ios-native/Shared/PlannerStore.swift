import Foundation
import CryptoKit

struct PlannerChecklistItem: Codable, Equatable {
    var text: String
    var done = false
}

struct PlannerTask: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var title = ""
    var subject: String? = nil
    var due: String? = nil
    var remindAt: String? = nil
    var done = false
    var doneAt: String? = nil
    var note: String? = nil
    var checklist: [PlannerChecklistItem]? = nil
    var examId: Int? = nil
    var createdAt = PlannerDates.string(Date())
}

struct PlannerData: Codable, Equatable {
    var todos: [PlannerTask] = []
    var notes: [String: String] = [:]
    var homeworkDone: [Int] = []
}

enum PlannerDates {
    static func string(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }
    static func date(_ string: String?) -> Date? {
        guard let string else { return nil }
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: string) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: string) { return date }
        // Flutter also writes local ISO-8601 values without a timezone.
        let local = DateFormatter()
        local.locale = Locale(identifier: "en_US_POSIX")
        local.timeZone = .current
        for format in ["yyyy-MM-dd'T'HH:mm:ss.SSSSSS", "yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd"] {
            local.dateFormat = format
            if let date = local.date(from: string) { return date }
        }
        return nil
    }
}

struct PlannerStore {
    private let directory: URL
    init(directory: URL = URL.applicationSupportDirectory.appendingPathComponent("SchulpultPlanner-v1", isDirectory: true)) {
        self.directory = directory
    }
    private func file(server: String, school: String, username: String) -> URL {
        let fields = [server.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), school.trimmingCharacters(in: .whitespacesAndNewlines), username.trimmingCharacters(in: .whitespacesAndNewlines)]
        let identity = fields.map { "\($0.utf8.count):\($0)" }.joined()
        let digest = SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(digest + ".json")
    }
    func load(server: String, school: String, username: String) throws -> PlannerData {
        try snapshot(server: server, school: school, username: username).value
    }
    func snapshot(server: String, school: String, username: String) throws -> ProfileSyncSnapshot<PlannerData> {
        let url = file(server: server, school: school, username: username)
        guard FileManager.default.fileExists(atPath: url.path) else { return .init(value: PlannerData()) }
        return try ProfileSyncSnapshot.decode(Data(contentsOf: url))
    }
    func save(_ data: PlannerData, server: String, school: String, username: String, recordEdits: Bool = true) throws {
        let current = try snapshot(server: server, school: school, username: username)
        var changes = current.editedAt
        if recordEdits {
            let before = try ProfileSync.values(book: GradeBook(), planner: current.value)
            let after = try ProfileSync.values(book: GradeBook(), planner: data)
            changes = ProfileSync.recordChanges(before: before, after: after, into: changes, now: Int64(Date().timeIntervalSince1970 * 1000))
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let payload = try JSONEncoder().encode(ProfileSyncSnapshot(value: data, editedAt: changes))
        let target = file(server: server, school: school, username: username)
        #if os(iOS)
        var folder = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        try payload.write(to: target, options: [.atomic, .completeFileProtection])
        #else
        try payload.write(to: target, options: .atomic)
        #endif
    }
    func clear(server: String, school: String, username: String) throws {
        let url = file(server: server, school: school, username: username)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}
