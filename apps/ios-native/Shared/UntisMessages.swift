import Foundation

struct UntisMessageAttachment: Codable, Equatable, Identifiable {
    var id = 0
    var name = ""
    var url = ""

    /// Nur HTTPS-Adressen werden extern geöffnet; sonst bleibt der Weg über die WebUntis-Webseite.
    var openableURL: URL? {
        guard let url = URL(string: url.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https", url.host?.isEmpty == false else { return nil }
        return url
    }
}

/// Nachricht aus dem WebUntis-Posteingang (`/rest/view/v1/messages`), Feldnamen wie in Flutter (`UntisMessage`).
struct UntisMessage: Codable, Equatable, Identifiable {
    let id: Int
    var subject = ""
    var sender = ""
    var sentDateTime: Date?
    /// Vorschau, nach dem Öffnen der volle Text; kann HTML sein.
    var body = ""
    var isRead = false
    var fullLoaded = false
    var hasAttachments = false
    var attachments: [UntisMessageAttachment] = []
}

enum UntisMessages {
    enum ParseError: Error { case invalidResponse }

    private static func text(_ value: Any?) -> String {
        if let value = value as? String { return value }
        if let value = value as? NSNumber { return value.stringValue }
        return ""
    }

    private static func int(_ value: Any?) -> Int {
        if let value = value as? Int { return value }
        return Int(text(value).trimmingCharacters(in: .whitespaces)) ?? 0
    }

    private static func bool(_ value: Any?) -> Bool? {
        if let value = value as? Bool { return value }
        switch text(value).lowercased() { case "true", "1": return true; case "false", "0": return false; default: return nil }
    }

    static func date(_ value: Any?) -> Date? {
        if let number = value as? Int, number > 10_000_000 {
            return Calendar(identifier: .gregorian).date(from: DateComponents(year: number / 10000, month: number / 100 % 100, day: number % 100))
        }
        let raw = text(value).trimmingCharacters(in: .whitespaces)
        guard !raw.isEmpty else { return nil }
        let formatter = ISO8601DateFormatter()
        for options in [ISO8601DateFormatter.Options.withInternetDateTime, [.withInternetDateTime, .withFractionalSeconds]] {
            formatter.formatOptions = options
            if let date = formatter.date(from: raw) { return date }
        }
        // Ohne Zeitzone (z. B. 2026-12-14T08:30:00) gilt die lokale Zeit, wie bei Dart.
        for pattern in ["yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd"] {
            let local = DateFormatter()
            local.locale = Locale(identifier: "en_US_POSIX")
            local.dateFormat = pattern
            if let date = local.date(from: raw) { return date }
        }
        return nil
    }

    private static func attachments(_ value: Any?) -> [UntisMessageAttachment] {
        (value as? [[String: Any]] ?? []).map {
            UntisMessageAttachment(id: int($0["id"]), name: text($0["name"] ?? $0["fileName"] ?? $0["displayName"]),
                                   url: text($0["src"] ?? $0["url"] ?? $0["downloadUrl"] ?? $0["link"]))
        }.filter { !$0.name.isEmpty || !$0.url.isEmpty }
    }

    private static func message(_ row: [String: Any]) -> UntisMessage? {
        let id = int(row["id"])
        guard id > 0 else { return nil }
        let rawSender = row["sender"]
        let sender = (rawSender as? [String: Any]).map { text($0["displayName"] ?? $0["name"]) } ?? text(rawSender)
        let list = attachments(row["attachments"] ?? row["storageAttachments"])
        let content = row["content"] ?? row["body"]
        return UntisMessage(id: id, subject: text(row["subject"]), sender: sender, sentDateTime: date(row["sentDateTime"]),
                            body: text(content ?? row["contentPreview"]),
                            isRead: bool(row["isMessageRead"] ?? row["isRead"]) ?? false,
                            fullLoaded: bool(row["fullLoaded"]) ?? (content != nil && row["contentPreview"] == nil),
                            hasAttachments: bool(row["hasAttachments"]) ?? !list.isEmpty, attachments: list)
    }

    /// Posteingang; akzeptiert `{data:…}`, eine Liste oder eines der Felder `incomingMessages`, `messages`, `items`, `rows`.
    /// Nachrichten mit Lesebestätigung liefert WebUntis getrennt in `readConfirmationMessages`.
    static func inbox(_ data: Data) throws -> [UntisMessage] {
        var root = try JSONSerialization.jsonObject(with: data)
        if let object = root as? [String: Any], let inner = object["data"] { root = inner }
        var rows: [[String: Any]]
        if let list = root as? [[String: Any]] { rows = list }
        else if let object = root as? [String: Any] {
            rows = ["incomingMessages", "messages", "items", "rows"].compactMap { object[$0] as? [[String: Any]] }.first ?? []
            rows += object["readConfirmationMessages"] as? [[String: Any]] ?? []
        } else { throw ParseError.invalidResponse }
        var seen = Set<Int>()
        return rows.compactMap(message).filter { seen.insert($0.id).inserted }
    }

    /// Nachricht mit vollem Text; der Server markiert sie beim Abruf als gelesen.
    static func opened(_ data: Data, _ current: UntisMessage) throws -> UntisMessage {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ParseError.invalidResponse }
        var result = current
        if let content = object["content"] ?? object["body"] { result.body = text(content) }
        let list = attachments(object["attachments"] ?? object["storageAttachments"])
        if !list.isEmpty { result.attachments = list; result.hasAttachments = true }
        result.isRead = true
        result.fullLoaded = true
        return result
    }

    /// Neueste zuerst, ohne Datum zuletzt.
    static func sorted(_ messages: [UntisMessage]) -> [UntisMessage] {
        messages.enumerated().sorted { a, b in
            switch (a.element.sentDateTime, b.element.sentDateTime) {
            case let (x?, y?): return x != y ? x > y : a.offset < b.offset
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.offset < b.offset
            }
        }.map(\.element)
    }

    /// Frische Liste, aber bereits geladene Volltexte und lokales „gelesen“ bleiben erhalten.
    static func merge(fresh: [UntisMessage], previous: [UntisMessage]) -> [UntisMessage] {
        let old = Dictionary(previous.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return fresh.map { message in
            guard let before = old[message.id] else { return message }
            var result = before.fullLoaded ? before : message
            result.isRead = message.isRead || before.isRead
            return result
        }
    }

    static func unreadCount(_ messages: [UntisMessage]) -> Int { messages.filter { !$0.isRead }.count }

    /// HTML als Klartext (Absätze und Listen bleiben erkennbar), wie `htmlToPlainText` in Flutter.
    static func plainText(_ html: String) -> String {
        var text = html
        if let links = try? NSRegularExpression(pattern: #"<a\s[^>]*href\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>"#, options: [.caseInsensitive, .dotMatchesLineSeparators]) {
            for match in links.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let whole = Range(match.range, in: text), let href = Range(match.range(at: 1), in: text), let inner = Range(match.range(at: 2), in: text) else { continue }
                let target = text[href].trimmingCharacters(in: .whitespaces)
                let label = String(text[inner]).replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
                text.replaceSubrange(whole, with: label.isEmpty || target.contains(label) || label.contains(target) ? target : "\(label) (\(target))")
            }
        }
        let steps: [(String, String)] = [
            ("(?i)<br\\s*/?>", "\n"), ("(?i)</p>|</div>|</li>", "\n"), ("(?i)<li[^>]*>", "• "), ("<[^>]+>", ""),
            ("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&amp;", "&"),
            ("[ \\t]+\\n", "\n"), ("\\n{3,}", "\n\n"),
        ]
        for (pattern, replacement) in steps { text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression) }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
