import SwiftUI
import UIKit

/// Akzentfarbe aus `accentColor` (Blau, Türkis, Grün, Orange, Pink); `system` und Unbekanntes folgen der Systemfarbe.
enum AccentTint {
    static func color(_ key: String) -> Color? {
        guard DisplayOptions.accent(key, dark: false) != nil else { return nil }
        return Color(UIColor { traits in
            let value = DisplayOptions.accent(key, dark: traits.userInterfaceStyle == .dark) ?? 0x2563EB
            return UIColor(red: CGFloat(value >> 16 & 255) / 255, green: CGFloat(value >> 8 & 255) / 255, blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }
}

/// Kurze Rückmeldung; folgt dem Schalter `haptics` (Standard an, wie in Flutter).
enum Haptics {
    @MainActor static func tap() {
        guard UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}
