import Foundation

/// Lokale Werte der synchronisierten Einstellungen in `UserDefaults` (dieselben Schlüssel wie `@AppStorage` und Flutter).
enum GeneralSettingsStore {
    static func read(_ defaults: UserDefaults = .standard) -> [String: String] {
        var values: [String: String] = [:]
        for field in GeneralSettingsSync.fields {
            switch field.kind {
            case .bool: values[field.key] = (defaults.object(forKey: field.key) as? Bool).map { $0 ? "true" : "false" }
            case .int: values[field.key] = (defaults.object(forKey: field.key) as? Int).map { String($0) }
            case .choice: values[field.key] = defaults.string(forKey: field.key).map(GeneralSettingsSync.quote)
            case .cardOrder, .cardHidden: values[field.key] = defaults.string(forKey: field.key)
            }
        }
        return GeneralSettingsSync.wire(values)
    }

    /// Schreibt nur geänderte Werte, damit Ansichten nicht ohne Grund neu zeichnen.
    static func apply(_ values: [String: String], to defaults: UserDefaults = .standard) {
        let current = read(defaults)
        for field in GeneralSettingsSync.fields {
            guard let text = GeneralSettingsSync.canonical(field, values[field.key]), text != current[field.key] else { continue }
            switch field.kind {
            case .bool: defaults.set(text == "true", forKey: field.key)
            case .int: if let number = Int(text) { defaults.set(number, forKey: field.key) }
            case .choice: if let value = GeneralSettingsSync.unquote(text) { defaults.set(value, forKey: field.key) }
            case .cardOrder, .cardHidden: defaults.set(text, forKey: field.key)
            }
        }
    }
}
