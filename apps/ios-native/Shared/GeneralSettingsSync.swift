import Foundation

/// Weitere Einstellungen des Dokuments `users/{uid}/schulpult/settings` (Feldnamen und JSON-Text wie in Flutter `UserSettings.toJson`):
/// Erinnerungen und Startkarten. Geräteeigenes (`calendarSync`, `syncToWatch`, App-Sperre, …) wird nie synchronisiert.
enum GeneralSettingsSync {
    typealias Entry = LanguageSync.Entry

    /// `choice`: Text aus einer festen Liste, im Dokument als JSON-Text (`"dark"`, mit Anführungszeichen) wie bei Flutters `jsonEncode`.
    enum Kind { case bool, int(ClosedRange<Int>), choice([String]), cardOrder, cardHidden }
    struct Field { let key: String; let kind: Kind; let fallback: String }

    /// JSON-Text einer Auswahl; die Werte sind feste ASCII-Wörter ohne Sonderzeichen außer `/`, das Dart nicht maskiert.
    static func quote(_ value: String) -> String { "\"" + value + "\"" }

    static func unquote(_ text: String?) -> String? {
        guard let data = text?.data(using: .utf8), let value = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) as? String else { return nil }
        return value
    }

    private static func choice(_ key: String, _ options: [String]) -> Field { Field(key: key, kind: .choice(options), fallback: quote(options[0])) }
    private static func flag(_ key: String, _ fallback: Bool) -> Field { Field(key: key, kind: .bool, fallback: fallback ? "true" : "false") }

    /// Weitere Felder von `UserSettings` (Flutter). Geräteeigenes (Abgleich, App-Sperre, Proxy, Updates, Kalender, Uhr) fehlt absichtlich;
    /// `languageCode` und die Fehlzeiten-Felder laufen über ihren eigenen Abgleich.
    static let displayFields: [Field] = [
        choice("themeMode", ["system", "light", "dark"]),
        choice("look", Look.allCases.map(\.rawValue)),
        choice("accentColor", ["blue", "teal", "green", "orange", "pink", "system"]),
        choice("subjectColorSource", ["units", "webuntis"]),
        flag("compactDensity", false),
        choice("defaultTimetableView", ["week", "day"]),
        flag("mergeDoubleLessons", true),
        flag("dimPastLessons", true),
        choice("timeAxisMode", ["time", "periods"]),
        flag("showLegend", true),
        flag("preferLongTeacherNames", false),
        Field(key: "startTab", kind: .choice(StartTab.ids), fallback: quote(StartTab.fallback)),
        flag("notifyCancellations", true),
        flag("notifySubstitutions", true),
        flag("notifyRoomChanges", true),
        flag("notifyNewExams", true),
        flag("gradePromptsEnabled", true),
        flag("remindTodos", true),
        flag("liveLesson", false),
        flag("amoledDark", false),
        Field(key: "accentHue", kind: .int(0...359), fallback: "221"),
        flag("reduceMotion", false),
        flag("haptics", true),
    ]

    static let fields: [Field] = displayFields + [
        Field(key: "remindBriefing", kind: .bool, fallback: "false"),
        Field(key: "remindBriefingMinutes", kind: .int(0...1439), fallback: "405"),
        Field(key: "remindNextLesson", kind: .bool, fallback: "false"),
        Field(key: "remindNextLessonLead", kind: .int(1...30), fallback: "5"),
        Field(key: "remindExams", kind: .bool, fallback: "true"),
        Field(key: "remindExamDays", kind: .int(1...7), fallback: "1"),
        Field(key: "remindHomework", kind: .bool, fallback: "true"),
        Field(key: "remindEveningMinutes", kind: .int(0...1439), fallback: "1080"),
        Field(key: "homeCardOrder", kind: .cardOrder, fallback: HomeCards.encode(HomeCards.ids)),
        Field(key: "homeHiddenCards", kind: .cardHidden, fallback: "[]"),
    ]
    static let keys = fields.map(\.key)

    /// Gültiger Wert in kanonischer Schreibweise; Zahlen werden wie in Flutter auf den Bereich begrenzt, Unlesbares ergibt `nil`.
    static func canonical(_ field: Field, _ text: String?) -> String? {
        guard let text else { return nil }
        switch field.kind {
        case .bool:
            return text == "true" || text == "false" ? text : nil
        case .int(let range):
            guard let number = Double(text), number.isFinite, abs(number) < 1e9 else { return nil }
            return String(min(max(Int(number), range.lowerBound), range.upperBound))
        case .choice(let options):
            return unquote(text).flatMap { options.contains($0) ? quote($0) : nil }
        case .cardOrder: return HomeCards.decode(text).map { HomeCards.encode(HomeCards.order($0)) }
        case .cardHidden: return HomeCards.decode(text).map { HomeCards.encode(HomeCards.hidden($0)) }
        }
    }

    /// Lokale Werte (kanonisch) → unveränderte Werte für den Abgleich; unlesbare lokale Werte werden durch den Standard ersetzt.
    static func wire(_ local: [String: String]) -> [String: String] {
        Dictionary(uniqueKeysWithValues: fields.map { ($0.key, canonical($0, local[$0.key]) ?? $0.fallback) })
    }

    /// Wie bei der Sprache: Ein Fehlschlag lässt Änderung und Zeitstempel erhalten; `finish` folgt erst nach Erfolg.
    /// Der erste Abgleich schreibt mit Zeitstempel 0, damit entfernte Werte gewinnen.
    struct State {
        private var shadow: [String: Entry] = [:]
        private var pending: [String: Entry] = [:]
        private var observed: [String: String]?

        mutating func prepare(_ local: [String: String], now: Int64) -> [String: Entry] {
            let current = GeneralSettingsSync.wire(local)
            for (key, value) in current where observed?[key] != value {
                pending[key] = Entry(timestamp: observed == nil ? 0 : now, value: value)
            }
            observed = current
            return shadow.merging(pending) { _, new in new }
        }

        mutating func finish(_ merged: [String: Entry], fallback: [String: String]) -> [String: String] {
            let result = GeneralSettingsSync.settings(from: merged, fallback: fallback)
            shadow = merged
            pending = [:]
            observed = result
            return result
        }
    }

    static func merge(local: [String: Entry], remote: [String: Entry]) -> [String: Entry] { SettingsWire.merge(local: local, remote: remote, keys: keys) }
    static func read(document: [String: Any]) -> [String: Entry] { SettingsWire.read(document: document, keys: keys) }
    static func changes(merged: [String: Entry], remote: [String: Entry]) -> [String: Entry] { SettingsWire.changes(merged: merged, remote: remote, keys: keys) }

    /// Entfernte Werte, soweit lesbar; sonst bleibt der lokale.
    static func settings(from entries: [String: Entry], fallback: [String: String]) -> [String: String] {
        let base = wire(fallback)
        return Dictionary(uniqueKeysWithValues: fields.map { field in
            (field.key, canonical(field, entries[field.key]?.value) ?? base[field.key] ?? field.fallback)
        })
    }

}
