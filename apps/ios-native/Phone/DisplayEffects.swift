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

/// Wirkung von `amoledDark` (reines Schwarz im dunklen Modus) und `reduceMotion` (keine Animationen, auch bei Systemeinstellung).
struct DisplayEffectsModifier: ViewModifier {
    @AppStorage("amoledDark") private var amoledDark = false
    @AppStorage("reduceMotion") private var reduceMotion = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    func body(content: Content) -> some View {
        let amoled = DisplayOptions.usesAmoled(setting: amoledDark, dark: colorScheme == .dark)
        let still = DisplayOptions.motionReduced(setting: reduceMotion, system: systemReduceMotion)
        // Schulpult-Fläche (hell/dunkel/AMOLED) hinter allen Listen; AMOLED steckt im Farbwert `Theme.canvas`.
        _ = amoled
        content
            .scrollContentBackground(.hidden)
            .background { Theme.canvas.ignoresSafeArea() }
            .transaction { if still { $0.animation = nil } }
    }
}
