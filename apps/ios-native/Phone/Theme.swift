import Observation
import SwiftUI
import UIKit

/// Der gewählte Look. Jede Ansicht, die über `Theme` Farben oder Schriften liest, zeichnet sich bei einem Wechsel selbst neu.
@Observable
final class LookState {
    static let shared = LookState()
    private(set) var paint: LookPaint

    private init() {
        let defaults = UserDefaults.standard
        paint = Theme.makePaint(Look.of(defaults.string(forKey: "look")), amoled: defaults.bool(forKey: "amoledDark"))
    }

    func apply(_ look: Look, amoled: Bool) {
        guard paint.look != look || paint.amoled != amoled else { return }
        paint = Theme.makePaint(look, amoled: amoled)
    }
}

/// Zugriff auf den gewählten Look (Werte in `Looks`, Regeln in docs/native/DESIGN.md). Kein Lila.
enum Theme {
    static func uiColor(_ value: UInt32) -> UIColor {
        UIColor(red: CGFloat(value >> 16 & 255) / 255, green: CGFloat(value >> 8 & 255) / 255, blue: CGFloat(value & 255) / 255, alpha: 1)
    }

    /// Alle Farben eines Looks; sie folgen Hell und Dunkel von selbst.
    static func makePaint(_ look: Look, amoled: Bool) -> LookPaint {
        LookPaint(look: look, amoled: amoled) { light, dark in
            Color(uiColor: UIColor { traits in uiColor(traits.userInterfaceStyle == .dark ? dark : light) })
        }
    }

    static var paint: LookPaint { LookState.shared.paint }

    static var canvas: Color { paint.canvas }
    static var surface: Color { paint.surface }
    static var nested: Color { paint.nested }
    static var border: Color { paint.border }
    static var textPrimary: Color { paint.text1 }
    static var textSecondary: Color { paint.text2 }
    static var accent: Color { paint.accent }
    static var onAccent: Color { paint.onAccent }
    static var header: Color { paint.header }
    static var onHeader: Color { paint.onHeader }
    static var cancelled: Color { paint.cancelled }
    static var substitution: Color { paint.substitution }
    static var roomChange: Color { paint.roomChange }
    static var exam: Color { paint.exam }
    static var homework: Color { paint.homework }
    static var success: Color { paint.success }

    static var radius: CGFloat { paint.card }
    /// Form von Knöpfen, Feldern und Pillen.
    static var control: RoundedRectangle { RoundedRectangle(cornerRadius: paint.control, style: .continuous) }
    static var card: RoundedRectangle { RoundedRectangle(cornerRadius: paint.card, style: .continuous) }

    /// Seitenrand. Im Schulheft beginnt der Inhalt rechts vom Rand des Papiers.
    static var pageInsets: EdgeInsets { insets(vertical: 16) }
    static func insets(vertical: CGFloat = 0) -> EdgeInsets {
        EdgeInsets(top: vertical, leading: paint.look == .heft ? 42 : 20, bottom: vertical, trailing: paint.look == .heft ? 16 : 20)
    }

    // MARK: Schrift

    private static func size(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 32
        case .title: return 28
        case .title2: return 22
        case .title3: return 19
        case .headline, .body: return 17
        case .callout: return 16
        case .subheadline: return 15
        default: return 13
        }
    }

    private static func cut(_ weight: Font.Weight) -> Int {
        switch weight {
        case .semibold: return 600
        case .bold: return 700
        case .heavy: return 800
        case .black: return 900
        default: return 400
        }
    }

    /// Schrift des Looks in den Größen von iOS (mindestens 13), wächst mit der Systemeinstellung.
    static func font(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        let points = size(style), number = style == .headline && weight == .regular ? 600 : cut(weight)
        if number >= 700 {
            switch style {
            case .largeTitle, .title: return paint.title(points, relativeTo: style)
            case .title2, .title3: return paint.section(points, relativeTo: style)
            default: break
            }
        }
        return paint.text(points, number, relativeTo: style)
    }

    /// Feste Ausgangsgröße für Zahlen und Kürzel, die zu keiner Textart passen.
    static func font(size: CGFloat, _ weight: Font.Weight = .regular) -> Font { paint.text(size, cut(weight)) }

    /// Farbe einer Stunde nach WebUntis-Code.
    static func status(_ code: String?) -> Color? {
        switch code {
        case "cancelled": return cancelled
        case "irregular": return substitution
        default: return nil
        }
    }

    /// Farbe für Noten; die Zahl steht immer daneben.
    static func gradeColor(_ value: Double) -> Color {
        if value <= 2.5 { return success }
        if value <= 3.5 { return roomChange }
        if value <= 4.25 { return substitution }
        return cancelled
    }

    static func clock(_ time: Int) -> String { String(format: "%02d:%02d", time / 100, time % 100) }
}

private struct SchulpultCardModifier: ViewModifier {
    let padding: CGFloat
    let customFill: Color?

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Theme.card.fill(customFill ?? Theme.surface))
            .overlay {
                if Theme.paint.look != .block { Theme.card.strokeBorder(Theme.border, lineWidth: 1) }
            }
    }
}

/// Grund des Screens; im Schulheft kariertes Papier, auf Wunsch mit rotem Rand.
struct CanvasView: View {
    let paint: LookPaint
    var margin = false

    var body: some View {
        if paint.look == .heft {
            Canvas { context, size in
                var lines = Path()
                for x in stride(from: 0, through: size.width, by: 20) { lines.addRect(CGRect(x: x, y: 0, width: 1, height: size.height)) }
                for y in stride(from: 0, through: size.height, by: 20) { lines.addRect(CGRect(x: 0, y: y, width: size.width, height: 1)) }
                context.fill(lines, with: .color(paint.gridLine))
                if margin { context.fill(Path(CGRect(x: 30, y: 0, width: 2, height: size.height)), with: .color(paint.margin)) }
            }
            .background(paint.canvas)
            .accessibilityHidden(true)
        } else {
            paint.canvas
        }
    }
}

private struct CanvasBackgroundModifier: ViewModifier {
    let margin: Bool

    func body(content: Content) -> some View {
        content.background { CanvasView(paint: Theme.paint, margin: margin).ignoresSafeArea() }
    }
}

extension View {
    /// Karte: Fläche und dünner Rand (Farbblöcke ohne Rand), keine Schatten.
    func schulpultCard(padding: CGFloat = 16, fill: Color? = nil) -> some View {
        modifier(SchulpultCardModifier(padding: padding, customFill: fill))
    }

    func canvasBackground(margin: Bool = false) -> some View {
        modifier(CanvasBackgroundModifier(margin: margin))
    }

    /// Färbt den Streifen unter der Statusleiste, auch wenn darunter gescrollt wird.
    func statusStrip(_ color: Color) -> some View {
        overlay(alignment: .top) { Color.clear.frame(height: 0).background(color, ignoresSafeAreaEdges: .top) }
    }
}

extension View {
    /// Beschriftung eines Auswahlknopfs (Reiter, Filter): gefüllt, wenn gewählt; mindestens 44 hoch.
    func choice(_ selected: Bool) -> some View {
        font(Theme.font(.subheadline, .semibold))
            .foregroundStyle(selected ? Theme.onAccent : Theme.textPrimary)
            .padding(.horizontal, 14).padding(.vertical, 9).frame(minHeight: 44)
            .background(Theme.control.fill(selected ? Theme.accent : Theme.surface))
            .overlay(Theme.control.strokeBorder(selected ? Color.clear : Theme.border, lineWidth: 1))
            .contentShape(Rectangle())
    }

    /// Breiter Hauptknopf.
    func mainButton(enabled: Bool = true) -> some View {
        font(Theme.font(.headline, .bold)).foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity).padding(.vertical, 14).padding(.horizontal, 16)
            .background(Theme.control.fill(Theme.accent.opacity(enabled ? 1 : 0.45)))
            .contentShape(Rectangle())
    }
}

/// Formular im Look: Zeilen auf `surface`, Grund wie überall.
struct LookForm<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        Form { Group { content() }.listRowBackground(Theme.surface) }
            .scrollContentBackground(.hidden).canvasBackground()
    }
}

/// Liste im Look, sonst wie `LookForm`.
struct LookList<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        List { Group { content() }.listRowBackground(Theme.surface) }
            .scrollContentBackground(.hidden).canvasBackground()
    }
}

/// Kopf des Screens bis unter die Statusleiste: gelb im Linienplan, Papier im Heft, breite Schrift bei den Farbblöcken.
struct ScreenHeader<Trailing: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        let paint = Theme.paint
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(title).font(paint.title(paint.look == .block ? 27 : 30, relativeTo: .largeTitle)).foregroundStyle(paint.onHeader)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                trailing()
            }.frame(minHeight: 44)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle).font(paint.text(15, paint.look == .linie ? 600 : 400, relativeTo: .subheadline))
                    .foregroundStyle(paint.onHeaderSoft).lineLimit(2).padding(.trailing, 12)
            }
        }
        .padding(.leading, Theme.pageInsets.leading).padding(.trailing, 8).padding(.top, 12).padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(paint.look == .heft ? Color.clear : paint.header)
        .background(paint.look == .heft ? Color.clear : paint.bar, ignoresSafeAreaEdges: .top)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// Knopf mit Symbol (Suche, Aktualisieren, Pfeile), mindestens 44 mal 44.
struct IconButton: View {
    let symbol: String
    let label: String
    var color: Color? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                .foregroundStyle(color ?? Theme.textPrimary).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }
}

/// Avatar mit Initialen.
struct AvatarCircle: View {
    let name: String
    var size: CGFloat = 40

    static func initials(_ name: String) -> String {
        let parts = name.split(whereSeparator: { ".- _".contains($0) }).prefix(2)
        let text = parts.compactMap { $0.first.map { String($0).uppercased() } }.joined()
        return text.isEmpty ? "S" : text
    }
    var body: some View {
        Text(Self.initials(name)).font(.custom(Looks.textFace(Theme.paint.look, weight: 800), fixedSize: size * 0.4)).foregroundStyle(Theme.onAccent)
            .frame(width: size, height: size)
            .background(Circle().fill(Theme.accent))
    }
}

/// Symbol einer Zeile oder Karte (Mehr-Menü, Einstellungen).
struct IconTile: View {
    let symbol: String
    var color: Color? = nil

    var body: some View {
        Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(color ?? Theme.accent)
            .frame(width: 36, height: 36)
            .background(Theme.control.fill(Theme.nested))
    }
}
