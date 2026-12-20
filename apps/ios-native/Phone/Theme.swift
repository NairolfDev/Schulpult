import SwiftUI
import UIKit

/// Schulpult-Design wie `lib/core/theme/app_theme.dart` (siehe docs/native/DESIGN.md). Kein Lila, Akzent Blau.
enum Theme {
    private static func rgb(_ value: UInt32, alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat(value >> 16 & 255) / 255, green: CGFloat(value >> 8 & 255) / 255, blue: CGFloat(value & 255) / 255, alpha: alpha)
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

    static let canvas = dynamic(0xF5F6FA, 0x0B0D14, amoled: 0x000000)
    static let surface = dynamic(0xFFFFFF, 0x141722, amoled: 0x0A0B10)
    static let nested = dynamic(0xEEF0F6, 0x1C2030, amoled: 0x15171F)
    static let border = dynamic(0xE3E6EE, 0x272C3D, amoled: 0x22252F)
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

extension View {
    /// Karte: Fläche, dünner Rand, Radius 22, keine Schatten.
    func schulpultCard(padding: CGFloat = 16, fill: Color = Theme.surface) -> some View {
        self.padding(padding)
            .background(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).stroke(Theme.border, lineWidth: 1))
    }

    func canvasBackground() -> some View {
        background(Theme.canvas.ignoresSafeArea())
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
            .background(Circle().fill(LinearGradient(colors: [Theme.blue, Theme.teal], startPoint: .topLeading, endPoint: .bottomTrailing)))
    }
}

/// Pille für Auswahl (Wochentag, Filter).
struct PillLabel: View {
    let text: String
    var selected = false
    var body: some View {
        Text(text).font(.subheadline.weight(.semibold))
            .foregroundStyle(selected ? Color.white : Theme.textPrimary)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(Capsule().fill(selected ? Theme.blue : Color.clear))
    }
}

/// Zeile für Karten mit Symbol (Mehr-Menü, Seitenleiste).
struct IconTile: View {
    let symbol: String
    var color: Color = Theme.blue
    var body: some View {
        Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(color)
            .frame(width: 36, height: 36)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(color.opacity(0.12)))
    }
}
