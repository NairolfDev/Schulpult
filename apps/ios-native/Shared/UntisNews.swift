import Foundation

/// „Neuigkeiten des Tages“ der Schule (`public/news/newsWidgetData`), Feldnamen wie in Flutter (`UntisNewsItem`).
struct UntisNewsItem: Codable, Equatable {
    var subject = ""
    /// Kann einfaches HTML enthalten.
    var text = ""
}

enum UntisNews {
    enum ParseError: Error { case invalidResponse }

    private static func text(_ value: Any?) -> String {
        if let value = value as? String { return value }
        if let value = value as? NSNumber { return value.stringValue }
        return ""
    }

    /// Akzeptiert `{data:…}`, eine Liste oder eines der Felder `messagesOfDay`, `messages`, `items`; leere Einträge fallen weg.
    static func parse(_ data: Data) throws -> [UntisNewsItem] {
        var root = try JSONSerialization.jsonObject(with: data)
        if let object = root as? [String: Any], let inner = object["data"], !(inner is NSNull) { root = inner }
        let rows: [[String: Any]]
        if let list = root as? [Any] { rows = list.compactMap { $0 as? [String: Any] } }
        else if let object = root as? [String: Any] {
            rows = ["messagesOfDay", "messages", "items"].compactMap { object[$0] as? [Any] }.first?.compactMap { $0 as? [String: Any] } ?? []
        } else { rows = [] }
        return rows.map { UntisNewsItem(subject: text($0["subject"]), text: text($0["text"])) }
            .filter { !$0.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}
