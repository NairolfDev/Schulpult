import Foundation

/// Entwurf einer Nachricht samt der Auskunft, ob ein früherer Versuch vielleicht angekommen ist.
struct StoredMessageDraft: Codable, Equatable {
    var draft = UntisMessageDraft()
    var unclear = false
}

/// Ein Nachrichten-Entwurf auf dem Gerät, verschlüsselt wie die Entwürfe der Abgaben. Bleibt bei Neustart und „Zwischenspeicher leeren“.
struct MessageDraftBox {
    private let store: EduvidualDraftStore?
    private let profile: String
    private let account: String
    private let id: Int
    private let kind: String

    /// Eigener Bereich, damit „Eduvidual trennen“ keine WebUntis-Entwürfe löscht.
    static func untisProfile(_ scope: String) -> String { scope + "-untis" }

    /// WebUntis: neue Nachricht oder Antwort auf `reply`.
    @MainActor static func untis(_ data: SchoolData, reply: Int?) -> MessageDraftBox {
        MessageDraftBox(store: data.persistent && !data.scope.isEmpty ? DraftKeyVault.store() : nil, profile: untisProfile(data.scope),
                        account: data.scope, id: reply ?? 0, kind: "message")
    }

    /// Unterhaltung in Eduvidual.
    @MainActor static func eduvidual(_ data: SchoolData, conversation: Int) -> MessageDraftBox {
        MessageDraftBox(store: data.keepFiles && !data.eduScope.isEmpty ? DraftKeyVault.store() : nil, profile: data.scope,
                        account: data.eduScope, id: conversation, kind: "chat")
    }

    /// `false`, wenn Entwürfe hier gar nicht gespeichert werden.
    var isAvailable: Bool { store != nil }

    func load() -> StoredMessageDraft? {
        guard let saved = store?.load(profile: profile, account: account, assignment: id, kind: kind), let text = saved.text,
              var result = try? JSONDecoder().decode(StoredMessageDraft.self, from: Data(text.utf8)) else { return nil }
        result.draft.files = saved.files.map { UntisFile(name: $0.name, data: $0.data) }
        return result
    }

    @discardableResult
    func save(_ value: StoredMessageDraft) -> Bool {
        guard let store else { return false }
        if value.draft.isEmpty { discard(); return true }
        var bare = value
        bare.draft.files = []
        guard let data = try? JSONEncoder().encode(bare) else { return false }
        return store.save(EduvidualDraft(text: String(decoding: data, as: UTF8.self), files: value.draft.files.map { .init(name: $0.name, data: $0.data) }, savedAt: Date()),
                          profile: profile, account: account, assignment: id, kind: kind)
    }

    func discard() { store?.discard(profile: profile, assignment: id, kind: kind) }
}
