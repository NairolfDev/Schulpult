import CryptoKit
import Foundation

/// Lokale Offline-Entwürfe für Eduvidual-Abgaben. Der Inhalt ist mit AES-GCM verschlüsselt; der Schlüssel liegt im Schlüsselbund
/// (siehe `DraftKeyVault` im Phone-Ziel). Ein Entwurf wird nie automatisch hochgeladen oder abgegeben.
struct EduvidualDraft: Codable, Equatable {
    struct PendingFile: Codable, Equatable {
        let name: String
        let data: Data
    }

    var text: String?
    var files: [PendingFile] = []
    var removed: [String] = []
    var savedAt: Date

    var isEmpty: Bool { text == nil && files.isEmpty && removed.isEmpty }
    var byteCount: Int { (text?.utf8.count ?? 0) + files.reduce(0) { $0 + $1.data.count } }
}

struct EduvidualDraftStore {
    static let maximumBytes = 25 * 1024 * 1024
    private struct Envelope: Codable {
        let account: String
        let draft: EduvidualDraft
    }

    private let directory: URL
    private let key: SymmetricKey

    init(directory: URL = URL.applicationSupportDirectory.appendingPathComponent("SchulpultEduvidualDrafts-v1", isDirectory: true),
         key: SymmetricKey) {
        self.directory = directory
        self.key = key
    }

    static func makeKey() -> SymmetricKey { SymmetricKey(size: .bits256) }

    private func profile(_ profile: String) -> URL { directory.appendingPathComponent(profile, isDirectory: true) }

    private func file(_ profileKey: String, assignment: Int, kind: String) -> URL {
        profile(profileKey).appendingPathComponent("a\(assignment)-\(kind).draft")
    }

    /// `account` trennt Konten desselben Profils: Ein Entwurf eines anderen Kontos wird weder gelesen noch behalten.
    func load(profile key: String, account: String, assignment: Int, kind: String) -> EduvidualDraft? {
        let url = file(key, assignment: assignment, kind: kind)
        guard let sealed = try? Data(contentsOf: url) else { return nil }
        guard let box = try? AES.GCM.SealedBox(combined: sealed), let plain = try? AES.GCM.open(box, using: self.key),
              let envelope = try? JSONDecoder().decode(Envelope.self, from: plain), envelope.account == account else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return envelope.draft
    }

    @discardableResult
    func save(_ draft: EduvidualDraft, profile key: String, account: String, assignment: Int, kind: String) -> Bool {
        if draft.isEmpty { discard(profile: key, assignment: assignment, kind: kind); return true }
        guard draft.byteCount <= Self.maximumBytes,
              let plain = try? JSONEncoder().encode(Envelope(account: account, draft: draft)),
              let sealed = try? AES.GCM.seal(plain, using: self.key).combined else { return false }
        let url = file(key, assignment: assignment, kind: kind)
        do {
            try FileManager.default.createDirectory(at: profile(key), withIntermediateDirectories: true)
            #if os(iOS)
            var folder = directory
            var attributes = URLResourceValues()
            attributes.isExcludedFromBackup = true
            try folder.setResourceValues(attributes)
            try sealed.write(to: url, options: [.atomic, .completeFileProtection])
            #else
            try sealed.write(to: url, options: .atomic)
            #endif
            return true
        } catch { return false }
    }

    func discard(profile key: String, assignment: Int, kind: String) {
        try? FileManager.default.removeItem(at: file(key, assignment: assignment, kind: kind))
    }

    /// Alle Entwürfe einer Aufgabe, deren Art so beginnt (die Seiten eines Tests).
    func discardAll(profile key: String, assignment: Int, kindPrefix: String) {
        let files = (try? FileManager.default.contentsOfDirectory(at: profile(key), includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix("a\(assignment)-\(kindPrefix)") { try? FileManager.default.removeItem(at: file) }
    }

    func clear(profile key: String) throws {
        do { try FileManager.default.removeItem(at: profile(key)) }
        catch CocoaError.fileNoSuchFile { return }
    }
}
