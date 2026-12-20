import Foundation

/// Stammdaten-Eintrag aus WebUntis (Klasse 1, Lehrkraft 2, Fach 3, Raum 4) wie `UntisEntity` in Flutter.
struct UntisEntity: Codable, Identifiable, Equatable, Sendable {
    let id: Int
    let type: Int
    let name: String
    let longName: String
    var title: String { longName.isEmpty ? name : longName }
}

enum EntityKind: Int, CaseIterable {
    case teacher = 2, klasse = 1, room = 4, subject = 3
    /// JSON-RPC-Methode für die Stammdatenliste.
    var method: String {
        switch self {
        case .teacher: return "getTeachers"
        case .klasse: return "getKlassen"
        case .room: return "getRooms"
        case .subject: return "getSubjects"
        }
    }
    func title(_ language: String) -> String {
        let de = [2: "Lehrkräfte", 1: "Klassen", 4: "Räume", 3: "Fächer"]
        let en = [2: "Teachers", 1: "Classes", 4: "Rooms", 3: "Subjects"]
        return (language == "en" ? en : de)[rawValue] ?? ""
    }
}

enum MasterData {
    /// Anzeigegrenze der Trefferliste (wie in Flutter).
    static let limit = 200

    /// Liest das `result` von `getTeachers`, `getKlassen`, `getRooms` oder `getSubjects`; Einträge ohne Id oder Namen entfallen.
    static func entities(from result: Any?, kind: EntityKind) -> [UntisEntity] {
        (result as? [[String: Any]] ?? []).compactMap { row in
            guard let id = row["id"] as? Int else { return nil }
            let name = (row["name"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return nil }
            let long = (row["longName"] as? String ?? row["longname"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            return UntisEntity(id: id, type: kind.rawValue, name: name, longName: long)
        }
    }

    /// Alle Treffer nach Kürzel oder Langname (ohne Anzeigegrenze), nach Kürzel sortiert.
    static func filter(_ list: [UntisEntity], query: String) -> [UntisEntity] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let hits = q.isEmpty ? list : list.filter { $0.name.lowercased().contains(q) || $0.longName.lowercased().contains(q) }
        return hits.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    /// Nach Kürzel oder Langname filtern (ohne Groß-/Kleinschreibung), nach Kürzel sortieren, auf `limit` kürzen.
    static func search(_ list: [UntisEntity], query: String) -> [UntisEntity] {
        Array(filter(list, query: query).prefix(limit))
    }

    /// Prüft, ob ein Raum am angegebenen Tag (`yyyymmdd`) im Zeitfenster `[startTime, endTime)` (`HHMM`) frei ist.
    /// Entfallene Stunden blockieren den Raum nicht; direkt angrenzende Stunden (Ende == Start) überlappen nicht.
    static func isRoomFree(lessons: [SchoolLesson], date: Int, startTime: Int, endTime: Int) -> Bool {
        guard startTime < endTime else { return false }
        return !lessons.contains { lesson in
            lesson.date == date
                && lesson.code != "cancelled"
                && lesson.startTime < endTime
                && lesson.endTime > startTime
        }
    }
}

