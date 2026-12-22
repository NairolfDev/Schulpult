import SwiftUI
import UIKit

/// Kurze Rückmeldung; folgt dem Schalter `haptics` (Standard an, wie in Flutter).
enum Haptics {
    @MainActor static func tap() {
        guard UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

/// Wirkung von `look`, `amoledDark` (reines Schwarz im dunklen Modus) und `reduceMotion` (keine Animationen, auch bei Systemeinstellung).
struct DisplayEffectsModifier: ViewModifier {
    @AppStorage("look") private var look = Look.linie.rawValue
    @AppStorage("amoledDark") private var amoledDark = false
    @AppStorage("reduceMotion") private var reduceMotion = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    func body(content: Content) -> some View {
        let still = DisplayOptions.motionReduced(setting: reduceMotion, system: systemReduceMotion)
        content
            .font(Theme.font(.body))
            .tint(Theme.accent)
            .scrollContentBackground(.hidden)
            .background { Theme.canvas.ignoresSafeArea() }
            .transaction { if still { $0.animation = nil } }
            .onAppear { LookBars.apply() }
            .onChange(of: look) { _, _ in apply() }
            .onChange(of: amoledDark) { _, _ in apply() }
            .onChange(of: typeSize) { _, _ in LookBars.apply() }
    }

    private func apply() {
        LookState.shared.apply(Look.of(look), amoled: amoledDark)
        LookBars.apply()
    }
}

/// Navigationsleisten und Umschalter von UIKit im gewählten Look. Hell und Dunkel folgen den Farben von selbst.
@MainActor
enum LookBars {
    static func apply() {
        let paint = Theme.paint
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = UIColor(paint.bar)
        bar.shadowColor = paint.look == .linie ? UIColor(paint.header) : .clear
        bar.titleTextAttributes = [.font: font(Looks.titleFace(paint.look), 18, .headline), .foregroundColor: UIColor(paint.onBar)]
        bar.largeTitleTextAttributes = [.font: font(Looks.titleFace(paint.look), 30, .largeTitle), .foregroundColor: UIColor(paint.onBar)]
        style(UINavigationBar.appearance(), bar)

        let segment: [NSAttributedString.Key: Any] = [.font: font(Looks.textFace(paint.look, weight: 600), 14, .subheadline),
                                                      .foregroundColor: UIColor(paint.text1)]
        let selected = segment.merging([.foregroundColor: UIColor(paint.onAccent)]) { $1 }
        style(UISegmentedControl.appearance(), segment, selected, paint)

        // Bereits sichtbare Leisten übernehmen `appearance()` nicht von selbst.
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                visit(window) { view in
                    if let view = view as? UINavigationBar { style(view, bar) }
                    if let view = view as? UISegmentedControl { style(view, segment, selected, paint) }
                }
            }
        }
    }

    private static func style(_ view: UINavigationBar, _ appearance: UINavigationBarAppearance) {
        view.standardAppearance = appearance
        view.scrollEdgeAppearance = appearance
        view.compactAppearance = appearance
    }

    private static func style(_ view: UISegmentedControl, _ normal: [NSAttributedString.Key: Any], _ selected: [NSAttributedString.Key: Any],
                              _ paint: LookPaint) {
        view.backgroundColor = UIColor(paint.nested)
        view.selectedSegmentTintColor = UIColor(paint.accent)
        view.setTitleTextAttributes(normal, for: .normal)
        view.setTitleTextAttributes(selected, for: .selected)
    }

    private static func visit(_ view: UIView, _ change: (UIView) -> Void) {
        change(view)
        for child in view.subviews { visit(child, change) }
    }

    /// Leisten haben eine feste Höhe, deshalb wächst die Schrift dort nur begrenzt mit.
    private static func font(_ name: String, _ size: CGFloat, _ style: UIFont.TextStyle) -> UIFont {
        let base = UIFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: .bold)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base, maximumPointSize: size * 1.35)
    }
}
