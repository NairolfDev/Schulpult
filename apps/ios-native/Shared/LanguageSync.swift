import Foundation

/// The settings document stores each value as JSON text and a millisecond timestamp.
/// This helper only owns languageCode; other document fields are never included in writes.
enum LanguageSync {
    enum Language: String, CaseIterable { case de, en, system }
    struct Entry: Equatable {
        let timestamp: Int64
        let value: String?
    }

    /// A failed request leaves the pending edit and its original timestamp intact.
    struct State {
        private var shadow: Entry?
        private var pending: Entry?
        private var observed: Language?

        mutating func prepare(_ local: Language, now: Int64) -> Entry? {
            let wire = "\"\(local.rawValue)\""
            if observed == nil { pending = Entry(timestamp: 0, value: wire) }
            else if observed != local { pending = Entry(timestamp: now, value: wire) }
            observed = local
            return pending ?? shadow
        }

        mutating func finish(_ merged: Entry?, fallback: Language) -> Language {
            let result = LanguageSync.language(from: merged, fallback: fallback)
            shadow = merged
            pending = nil
            observed = result
            return result
        }
    }
    static func merge(local: Entry?, remote: Entry?) -> Entry? {
        guard let local else { return remote }
        guard let remote else { return local }
        return local.timestamp > remote.timestamp ? local : remote
    }

    static func language(from entry: Entry?, fallback: Language) -> Language {
        guard let value = entry?.value, let data = value.data(using: .utf8),
              let raw = try? JSONDecoder().decode(String.self, from: data),
              let language = Language(rawValue: raw) else { return fallback }
        return language
    }

    static func read(document: [String: Any]) -> Entry? {
        guard let fields = document["fields"] as? [String: Any],
              let language = fields["languageCode"] as? [String: Any],
              let map = language["mapValue"] as? [String: Any],
              let entry = map["fields"] as? [String: Any],
              let time = entry["t"] as? [String: Any],
              let rawTime = time["integerValue"] as? String,
              let timestamp = Int64(rawTime), abs(Double(timestamp)) <= 9_007_199_254_740_991,
              let value = entry["v"] as? [String: Any] else { return nil }
        if let text = value["stringValue"] as? String { return Entry(timestamp: timestamp, value: text) }
        if value["nullValue"] is NSNull { return Entry(timestamp: timestamp, value: nil) }
        return nil
    }

    /// Returns nil for no change; the caller must retry a failed precondition after re-reading.
    static func commit(name: String, document: [String: Any], merged: Entry?, remote: Entry?) -> [String: Any]? {
        guard let merged, merged != remote else { return nil }
        let value: [String: Any] = merged.value.map { ["stringValue": $0] } ?? ["nullValue": NSNull()]
        let precondition: [String: Any] = (document["updateTime"] as? String).map { ["updateTime": $0] } ?? ["exists": false]
        return ["writes": [[
            "update": ["name": name, "fields": ["languageCode": ["mapValue": ["fields": [
                "t": ["integerValue": String(merged.timestamp)], "v": value
            ]]]]],
            "updateMask": ["fieldPaths": ["`languageCode`"]],
            "currentDocument": precondition
        ]]]
    }
}
