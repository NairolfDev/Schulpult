import Foundation

/// Fehlzeiten-Einstellungen im Einstellungsdokument (`users/{uid}/schulpult/settings`) im Format der Flutter-App:
/// je Feld `{t, v}` mit `v` als JSON-Text des Werts (`"32"`, `"7"`, `"true"`).
struct AbsenceSettings: Equatable {
    static let thresholdRange = 1...500
    static let deadlineRange = 1...60
    var thresholdHours: Int
    var excuseDays: Int
    var remindExcuse: Bool

    func clamped() -> Self {
        Self(thresholdHours: min(max(thresholdHours, Self.thresholdRange.lowerBound), Self.thresholdRange.upperBound),
             excuseDays: min(max(excuseDays, Self.deadlineRange.lowerBound), Self.deadlineRange.upperBound),
             remindExcuse: remindExcuse)
    }
}

enum AbsenceSettingsSync {
    typealias Entry = LanguageSync.Entry
    static let thresholdKey = "absenceThresholdHours"
    static let deadlineKey = "excuseDeadlineDays"
    static let remindKey = "remindExcuse"
    static let keys = [thresholdKey, deadlineKey, remindKey]

    static func wire(_ settings: AbsenceSettings) -> [String: String] {
        let value = settings.clamped()
        return [thresholdKey: String(value.thresholdHours), deadlineKey: String(value.excuseDays), remindKey: value.remindExcuse ? "true" : "false"]
    }

    /// Wie bei der Sprache: Ein Fehlschlag lässt Änderung und Zeitstempel erhalten, `finish` folgt erst nach Erfolg.
    struct State {
        private var shadow: [String: Entry] = [:]
        private var pending: [String: Entry] = [:]
        private var observed: [String: String]?

        mutating func prepare(_ local: AbsenceSettings, now: Int64) -> [String: Entry] {
            let current = AbsenceSettingsSync.wire(local)
            for (key, value) in current where observed?[key] != value {
                pending[key] = Entry(timestamp: observed == nil ? 0 : now, value: value)
            }
            observed = current
            return shadow.merging(pending) { _, new in new }
        }

        mutating func finish(_ merged: [String: Entry], fallback: AbsenceSettings) -> AbsenceSettings {
            let result = AbsenceSettingsSync.settings(from: merged, fallback: fallback)
            shadow = merged
            pending = [:]
            observed = AbsenceSettingsSync.wire(result)
            return result
        }
    }

    /// Je Feld gewinnt der neuere Zeitstempel; bei Gleichstand der entfernte Wert.
    static func merge(local: [String: Entry], remote: [String: Entry]) -> [String: Entry] {
        SettingsWire.merge(local: local, remote: remote, keys: keys)
    }

    /// Unlesbare oder unzulässige entfernte Werte lassen den lokalen Wert stehen und werden nicht überschrieben.
    static func settings(from entries: [String: Entry], fallback: AbsenceSettings) -> AbsenceSettings {
        func number(_ key: String, _ range: ClosedRange<Int>, _ fallback: Int) -> Int {
            guard let text = entries[key]?.value, let value = Int(text), range.contains(value) else { return fallback }
            return value
        }
        let remind: Bool
        switch entries[remindKey]?.value {
        case "true": remind = true
        case "false": remind = false
        default: remind = fallback.remindExcuse
        }
        let base = fallback.clamped()
        return AbsenceSettings(thresholdHours: number(thresholdKey, AbsenceSettings.thresholdRange, base.thresholdHours),
                               excuseDays: number(deadlineKey, AbsenceSettings.deadlineRange, base.excuseDays), remindExcuse: remind)
    }

    static func read(document: [String: Any]) -> [String: Entry] { SettingsWire.read(document: document, keys: keys) }

    /// Nur geänderte Felder; `updateMask` und `currentDocument` schützen parallele Änderungen. `nil`, wenn nichts zu schreiben ist.
    static func changes(merged: [String: Entry], remote: [String: Entry]) -> [String: Entry] {
        SettingsWire.changes(merged: merged, remote: remote, keys: keys)
    }
}

/// Gemeinsamer Schreibaufruf für Felder des Einstellungsdokuments.
enum SettingsWire {
    static func commit(name: String, document: [String: Any], changes: [String: LanguageSync.Entry]) -> [String: Any]? {
        guard !changes.isEmpty else { return nil }
        var fields: [String: Any] = [:]
        for (key, entry) in changes {
            let value: [String: Any] = entry.value.map { ["stringValue": $0] } ?? ["nullValue": NSNull()]
            fields[key] = ["mapValue": ["fields": ["t": ["integerValue": String(entry.timestamp)], "v": value]]]
        }
        let precondition: [String: Any] = (document["updateTime"] as? String).map { ["updateTime": $0] } ?? ["exists": false]
        return ["writes": [[
            "update": ["name": name, "fields": fields],
            "updateMask": ["fieldPaths": changes.keys.sorted().map { "`\($0)`" }],
            "currentDocument": precondition,
        ]]]
    }
}

extension SettingsWire {
    typealias Entry = LanguageSync.Entry

    /// Je Feld gewinnt der neuere Zeitstempel; bei Gleichstand der entfernte Wert.
    static func merge(local: [String: Entry], remote: [String: Entry], keys: [String]) -> [String: Entry] {
        var result = remote
        for (key, entry) in local where keys.contains(key) {
            if let other = remote[key], other.timestamp >= entry.timestamp { continue }
            result[key] = entry
        }
        return result
    }

    /// Felder `{t, v}` des Einstellungsdokuments, nur die genannten Schlüssel.
    static func read(document: [String: Any], keys: [String]) -> [String: Entry] {
        guard let fields = document["fields"] as? [String: Any] else { return [:] }
        var result: [String: Entry] = [:]
        for key in keys {
            guard let wrapped = fields[key] as? [String: Any], let map = wrapped["mapValue"] as? [String: Any],
                  let entry = map["fields"] as? [String: Any], let time = entry["t"] as? [String: Any],
                  let rawTime = time["integerValue"] as? String, let timestamp = Int64(rawTime),
                  abs(Double(timestamp)) <= 9_007_199_254_740_991, let value = entry["v"] as? [String: Any] else { continue }
            if let text = value["stringValue"] as? String { result[key] = Entry(timestamp: timestamp, value: text) }
            else if value["nullValue"] is NSNull { result[key] = Entry(timestamp: timestamp, value: nil) }
        }
        return result
    }

    static func changes(merged: [String: Entry], remote: [String: Entry], keys: [String]) -> [String: Entry] {
        merged.filter { keys.contains($0.key) && remote[$0.key] != $0.value }
    }
}
