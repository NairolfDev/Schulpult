import Foundation

/// Nachsichtiges Lesen von WebUntis- und Moodle-Antworten. Fehlendes ergibt leer oder 0, nie einen Absturz.
enum Loose {
    enum ParseError: Error { case invalidResponse }

    static func text(_ value: Any?) -> String {
        if let value = value as? String { return value }
        if let value = value as? NSNumber { return value.stringValue }
        return ""
    }

    static func int(_ value: Any?) -> Int {
        if let value = value as? Int { return value }
        return Int(text(value).trimmingCharacters(in: .whitespaces)) ?? 0
    }

    static func bool(_ value: Any?) -> Bool? {
        if let value = value as? Bool { return value }
        switch text(value).lowercased() { case "true", "1": return true; case "false", "0": return false; default: return nil }
    }

    /// Text ohne HTML.
    static func plain(_ value: Any?) -> String { UntisMessages.plainText(text(value)) }

    /// Sekunden seit 1970; 0 und Fehlendes sind „kein Zeitpunkt“.
    static func time(_ value: Any?) -> Date? {
        let seconds = int(value)
        return seconds > 0 ? Date(timeIntervalSince1970: Double(seconds)) : nil
    }

    static func rows(_ value: Any?) -> [[String: Any]] { (value as? [Any] ?? []).compactMap { $0 as? [String: Any] } }

    /// Name aus `{displayName}`, `{name}` oder reinem Text.
    static func name(_ value: Any?) -> String {
        guard let object = value as? [String: Any] else { return text(value) }
        return text(object["displayName"] ?? object["name"])
    }

    /// Objekt der Antwort, auch wenn es in `data` steckt. HTML und Listen sind keine Antwort dieser Schnittstelle.
    static func object(_ data: Data) throws -> [String: Any] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ParseError.invalidResponse }
        return root["data"] as? [String: Any] ?? root
    }

    /// Liste unter einem der Namen, auch direkt oder in `data`.
    static func list(_ data: Data, _ keys: String...) throws -> [[String: Any]] {
        var root = try JSONSerialization.jsonObject(with: data)
        if let object = root as? [String: Any], let inner = object["data"] { root = inner }
        if root is [Any] { return rows(root) }
        guard let object = root as? [String: Any] else { throw ParseError.invalidResponse }
        return rows(keys.compactMap { object[$0] as? [Any] }.first)
    }

    /// Moodle-Antwort als Objekt; eine Ausnahme von Moodle ist ein Fehler.
    static func moodle(_ data: Data) throws -> [String: Any] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["exception"] == nil, root["errorcode"] == nil else { throw ParseError.invalidResponse }
        return root
    }

    /// Pflichtliste einer Moodle-Antwort.
    static func moodle(_ data: Data, _ key: String) throws -> [[String: Any]] {
        guard let list = try moodle(data)[key] as? [Any] else { throw ParseError.invalidResponse }
        return rows(list)
    }
}

/// Moodle hat eine Anfrage beantwortet und abgelehnt; angewendet wurde nichts.
struct MoodleRejection: Error, Equatable, Sendable {
    let code: String
    let message: String
}
