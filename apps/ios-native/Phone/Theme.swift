import SwiftUI
import UIKit

/// Reaktive Erscheinungseinstellungen (AMOLED und Akzentfarbe), damit Änderungen sofort ohne Neustart wirken.
struct SchulpultAppearance: Equatable {
    var amoled = false
    var accentKey = "blue"
}

private struct SchulpultAppearanceKey: EnvironmentKey {
    static let defaultValue = SchulpultAppearance()
}

extension EnvironmentValues {
    var schulpultAppearance: SchulpultAppearance {
        get { self[SchulpultAppearanceKey.self] }
        set { self[SchulpultAppearanceKey.self] = newValue }
    }
}

/// Schulpult-Design wie `lib/core/theme/app_theme.dart` (siehe docs/native/DESIGN.md). Kein Lila, Akzent Blau.
enum Theme {
    private static func rgb(_ value: UInt32, alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat(value >> 16 & 255) / 255, green: CGFloat(value >> 8 & 255) / 255, blue: CGFloat(value & 255) / 255, alpha: alpha)
    }

    private static func color(_ value: UInt32, alpha: Double = 1) -> Color {
        Color(red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255, opacity: alpha)
    }

    /// Dynamische Farbe für Hell und Dunkel; `amoled` ersetzt den dunklen Wert bei reinem Schwarz.
    static func dynamic(_ light: UInt32, _ dark: UInt32, amoled: UInt32? = nil, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        Color(UIColor { traits in
            if traits.userInterfaceStyle == .dark {
                let useBlack = amoled != nil && UserDefaults.standard.bool(forKey: "amoledDark")
                return rgb(useBlack ? amoled! : dark, alpha: darkAlpha)
            }
            return rgb(light, alpha: lightAlpha)
        })
    }

    // Reaktive Farb-Funktionen für sofortige Umschaltung (Hell / Dunkel / AMOLED / Akzentfarbe)
    static func canvas(dark: Bool, amoled: Bool) -> Color { color(dark ? (amoled ? 0x000000 : 0x0B0D14) : 0xF5F6FA) }
    static func surface(dark: Bool, amoled: Bool) -> Color { color(dark ? (amoled ? 0x0A0B10 : 0x141722) : 0xFFFFFF) }
    static func nested(dark: Bool, amoled: Bool) -> Color { color(dark ? (amoled ? 0x15171F : 0x1C2030) : 0xEEF0F6) }
    static func border(dark: Bool, amoled: Bool) -> Color { color(dark ? (amoled ? 0x22252F : 0x272C3D) : 0xE3E6EE) }
    static func accent(key: String, dark: Bool) -> Color {
        color(DisplayOptions.accent(key, dark: dark) ?? (dark ? 0x60A5FA : 0x2563EB))
    }
    static func onAccent(dark: Bool, amoled: Bool) -> Color { color(dark ? (amoled ? 0x000000 : 0x0B0D14) : 0xFFFFFF) }

    static var canvas: Color { dynamic(0xF5F6FA, 0x0B0D14, amoled: 0x000000) }
    static var surface: Color { dynamic(0xFFFFFF, 0x141722, amoled: 0x0A0B10) }
    static var nested: Color { dynamic(0xEEF0F6, 0x1C2030, amoled: 0x15171F) }
    static var border: Color { dynamic(0xE3E6EE, 0x272C3D, amoled: 0x22252F) }
    static let textPrimary = dynamic(0x0F1222, 0xF2F3F8)
    static let textSecondary = dynamic(0x545B6E, 0xA2A8BA)
    static let textTertiary = dynamic(0x8A90A2, 0x6E7488)
    static let cancelled = dynamic(0xDC2626, 0xF87171)
    static let substitution = dynamic(0xEA580C, 0xFB923C)
    static let roomChange = dynamic(0xD97706, 0xFBBF24)
    static let exam = dynamic(0xDB2777, 0xF472B6)
    static let special = dynamic(0xCA8A04, 0xFACC15)
    static let homework = dynamic(0x0284C7, 0x38BDF8)
    static let success = dynamic(0x16A34A, 0x4ADE80)
    static let blue = Color(red: 37 / 255, green: 99 / 255, blue: 235 / 255)
    static let teal = Color(red: 13 / 255, green: 148 / 255, blue: 136 / 255)
    /// Gewählte Akzentfarbe (Standard Blau); `system` und Unbekanntes fallen auf Blau zurück. Nie Lila.
    static var accent: Color {
        Color(UIColor { traits in
            let dark = traits.userInterfaceStyle == .dark
            let key = UserDefaults.standard.string(forKey: "accentColor") ?? "blue"
            let value = DisplayOptions.accent(key, dark: dark) ?? (dark ? 0x60A5FA : 0x2563EB)
            return rgb(value)
        })
    }
    /// Text-/Symbolfarbe auf `accent` (Weiß im Hellen, Dunkel im Dunkel-/AMOLED-Modus).
    static var onAccent: Color { dynamic(0xFFFFFF, 0x0B0D14, amoled: 0x000000) }
    /// Jetzt-Karte: Blau nach Teal.
    static let nowGradient = LinearGradient(colors: [blue, teal], startPoint: .topLeading, endPoint: .bottomTrailing)

    static let radius: CGFloat = 22
    static let pagePadding: CGFloat = 20

    /// Farbe einer Stunde nach WebUntis-Code.
    static func status(_ code: String?) -> Color? {
        switch code {
        case "cancelled": return cancelled
        case "irregular": return substitution
        default: return nil
        }
    }

    /// Farbe für Noten-Badges (Grün, Oliv, Bernstein, Orange, Rot — kein Lila).
    static func gradeColor(_ value: Double) -> Color {
        if value <= 1.75 { return success }
        if value <= 2.5 { return dynamic(0x65A30D, 0xA3E635) }
        if value <= 3.5 { return roomChange }
        if value <= 4.25 { return substitution }
        return cancelled
    }

    static func clock(_ time: Int) -> String { String(format: "%02d:%02d", time / 100, time % 100) }
}

/// Streifen, heller Hintergrund und Textfarbe eines Fachs.
struct SubjectTint {
    let stripe: Color
    let surface: Color
    let text: Color

    init(_ subject: String) {
        let hue = SubjectPalette.hues[SubjectPalette.index(for: subject)]
        stripe = Theme.dynamic(hue.0, hue.2)
        surface = Theme.dynamic(hue.0, hue.2, lightAlpha: 0.10, darkAlpha: 0.16)
        text = Theme.dynamic(hue.1, hue.3)
    }
}

private struct SchulpultCardModifier: ViewModifier {
    let padding: CGFloat
    let customFill: Color?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance

    func body(content: Content) -> some View {
        let dark = colorScheme == .dark
        let fill = customFill ?? Theme.surface(dark: dark, amoled: appearance.amoled)
        let stroke = Theme.border(dark: dark, amoled: appearance.amoled)
        content
            .padding(padding)
            .background(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).stroke(stroke, lineWidth: 1))
    }
}

private struct CanvasBackgroundModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance

    func body(content: Content) -> some View {
        content.background(Theme.canvas(dark: colorScheme == .dark, amoled: appearance.amoled).ignoresSafeArea())
    }
}

extension View {
    /// Karte: Fläche, dünner Rand, Radius 22, keine Schatten. Reagiert sofort auf Hell/Dunkel/AMOLED.
    func schulpultCard(padding: CGFloat = 16, fill: Color? = nil) -> some View {
        modifier(SchulpultCardModifier(padding: padding, customFill: fill))
    }

    func canvasBackground() -> some View {
        modifier(CanvasBackgroundModifier())
    }
}

/// Sauberer, abgerundeter Fortschrittsbalken ohne verzerrtes ScaleEffect.
struct CapsuleProgressBar: View {
    let value: Double
    var trackColor: Color = Color.white.opacity(0.28)
    var fillColor: Color = .white
    var height: CGFloat = 6

    var body: some View {
        let clamped = min(max(value, 0), 1)
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(trackColor)
                Capsule().fill(fillColor).frame(width: max(clamped > 0 ? height : 0, geo.size.width * clamped))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Große Überschrift mit Untertitel und Aktionen rechts.
struct ScreenHeader<Trailing: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 30, weight: .bold)).foregroundStyle(Theme.textPrimary)
                    .lineLimit(2).minimumScaleFactor(0.7)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.subheadline).foregroundStyle(Theme.textSecondary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// Runder Knopf mit Symbol (Suche, Aktualisieren, Pfeile).
struct IconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.textPrimary).frame(width: 40, height: 40).contentShape(Circle())
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }
}

/// Avatar-Kreis mit Initialen.
struct AvatarCircle: View {
    let name: String
    var size: CGFloat = 40
    private var initials: String {
        let parts = name.split(whereSeparator: { ".- _".contains($0) }).prefix(2)
        let text = parts.compactMap { $0.first.map { String($0).uppercased() } }.joined()
        return text.isEmpty ? "S" : text
    }
    var body: some View {
        Text(initials).font(.system(size: size * 0.4, weight: .bold)).foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(Theme.nowGradient))
    }
}

/// Pille für Auswahl (Wochentag, Filter). Reagiert sofort auf Akzentfarbe und AMOLED.
struct PillLabel: View {
    let text: String
    var selected = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance

    var body: some View {
        let dark = colorScheme == .dark
        let accent = Theme.accent(key: appearance.accentKey, dark: dark)
        let onAccent = Theme.onAccent(dark: dark, amoled: appearance.amoled)
        Text(text).font(.subheadline.weight(.semibold))
            .foregroundStyle(selected ? onAccent : Theme.textPrimary)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(Capsule().fill(selected ? accent : Color.clear))
    }
}

/// Zeile für Karten mit Symbol (Mehr-Menü, Seitenleiste). Reagiert sofort auf Akzentfarbe.
struct IconTile: View {
    let symbol: String
    var color: Color? = nil
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance

    var body: some View {
        let resolved = color ?? Theme.accent(key: appearance.accentKey, dark: colorScheme == .dark)
        Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(resolved)
            .frame(width: 36, height: 36)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(resolved.opacity(0.12)))
    }
}
