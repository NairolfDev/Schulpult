import Foundation

/// Nicht geheime Profilliste (Server, Schule, Benutzername). Passwörter liegen je Profil im Schlüsselbund.
struct ProfileEntry: Codable, Equatable, Identifiable {
    let id: String
    let server, school, username: String
}

struct ProfileRegistry: Codable, Equatable {
    var entries: [ProfileEntry] = []
    var activeId: String?

    var active: ProfileEntry? { entries.first { $0.id == activeId } }

    /// Fügt das Profil hinzu (oder aktualisiert es) und macht es aktiv.
    @discardableResult
    mutating func upsert(server: String, school: String, username: String) -> ProfileEntry {
        let entry = ProfileEntry(id: ProfileSync.profileId(server: server, school: school, user: username),
                                 server: server.trimmingCharacters(in: .whitespacesAndNewlines),
                                 school: school.trimmingCharacters(in: .whitespacesAndNewlines),
                                 username: username.trimmingCharacters(in: .whitespacesAndNewlines))
        if let index = entries.firstIndex(where: { $0.id == entry.id }) { entries[index] = entry } else { entries.append(entry) }
        activeId = entry.id
        return entry
    }

    @discardableResult
    mutating func activate(_ id: String) -> Bool {
        guard entries.contains(where: { $0.id == id }) else { return false }
        activeId = id
        return true
    }

    /// Entfernt genau dieses Profil. War es aktiv, wird das erste verbleibende aktiv (oder keines).
    @discardableResult
    mutating func remove(_ id: String) -> ProfileEntry? {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return nil }
        let removed = entries.remove(at: index)
        if activeId == id { activeId = entries.first?.id }
        return removed
    }
}

struct ProfileRegistryStore {
    var defaults: UserDefaults = .standard
    private let key = "profileRegistry-v1"

    func load() -> ProfileRegistry {
        guard let data = defaults.data(forKey: key), let value = try? JSONDecoder().decode(ProfileRegistry.self, from: data) else { return ProfileRegistry() }
        return value
    }
    func save(_ registry: ProfileRegistry) {
        if let data = try? JSONEncoder().encode(registry) { defaults.set(data, forKey: key) }
    }
}
