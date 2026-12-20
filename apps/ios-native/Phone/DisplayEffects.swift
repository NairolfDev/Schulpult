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
    @AppStorage("accentColor") private var accentColor = "blue"
    @AppStorage("reduceMotion") private var reduceMotion = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    func body(content: Content) -> some View {
        let isDark = colorScheme == .dark
        let appearance = SchulpultAppearance(amoled: amoledDark, accentKey: accentColor)
        let still = DisplayOptions.motionReduced(setting: reduceMotion, system: systemReduceMotion)
        content
            .environment(\.schulpultAppearance, appearance)
            .scrollContentBackground(.hidden)
            .background { Theme.canvas(dark: isDark, amoled: amoledDark).ignoresSafeArea() }
            .transaction { if still { $0.animation = nil } }
            .onChange(of: amoledDark) { _, next in Self.refreshBars(dark: isDark, amoled: next) }
            .onChange(of: accentColor) { _, _ in Self.refreshBars(dark: isDark, amoled: amoledDark) }
            .onChange(of: colorScheme) { _, next in Self.refreshBars(dark: next == .dark, amoled: amoledDark) }
    }

    @MainActor private static func refreshBars(dark: Bool, amoled: Bool) {
        let surface = UIColor(Theme.surface(dark: dark, amoled: amoled))
        let border = UIColor(Theme.border(dark: dark, amoled: amoled))
        let tabs = UITabBarAppearance()
        tabs.configureWithOpaqueBackground()
        tabs.backgroundColor = surface
        tabs.shadowColor = border
        UITabBar.appearance().standardAppearance = tabs
        UITabBar.appearance().scrollEdgeAppearance = tabs
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                Self.updateTabBars(in: window, appearance: tabs)
            }
        }
    }

    @MainActor private static func updateTabBars(in view: UIView, appearance: UITabBarAppearance) {
        if let bar = view as? UITabBar {
            bar.standardAppearance = appearance
            bar.scrollEdgeAppearance = appearance
        }
        for subview in view.subviews {
            updateTabBars(in: subview, appearance: appearance)
        }
    }
}
