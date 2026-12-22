import SwiftUI
import UIKit

/// Untere Leiste in den Farben des Looks. Die Leiste von iOS lässt sich so nicht färben, deshalb ist sie ausgeblendet.
struct LookTabBar: View {
    let selection: AppDest
    let language: String
    let unread: Int
    let onSelect: (AppDest) -> Void
    @State private var keyboard = false

    private static let tabs: [AppDest] = [.home, .plan, .tasks, .grades, .more]

    var body: some View {
        VStack(spacing: 0) {
            // Über der Tastatur ist kein Platz für die Leiste, wie bei der von iOS.
            if !keyboard {
                HStack(spacing: 2) { ForEach(Self.tabs, id: \.self) { item in button(item) } }
                    .padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 4)
                    .frame(maxWidth: .infinity)
                    .background(Theme.paint.nav, ignoresSafeAreaEdges: .bottom)
                    .overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) }
                    .accessibilityElement(children: .contain)
                    .accessibilityAddTraits(.isTabBar)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboard = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboard = false }
    }

    private func button(_ item: AppDest) -> some View {
        let paint = Theme.paint, selected = selection == item
        let count = item == .more ? unread : 0
        return Button { Haptics.tap(); onSelect(item) } label: {
            VStack(spacing: 3) {
                Image(systemName: item.symbol).font(.system(size: 20, weight: .semibold)).frame(height: 24)
                    .overlay(alignment: .topTrailing) { if count > 0 { CountBadge(count: count).offset(x: 14, y: -5) } }
                Text(item.title(language)).font(paint.text(13, selected ? 700 : 600, relativeTo: .caption)).lineLimit(1).minimumScaleFactor(0.6)
            }
            .foregroundStyle(selected ? paint.onNavActive : paint.onNav)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Theme.control.fill(selected ? paint.navActive : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Fünf Ziele nebeneinander: Die Schrift wächst nur begrenzt, langes Drücken zeigt sie groß.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityShowsLargeContentViewer { Label(item.title(language), systemImage: item.symbol) }
        .accessibilityLabel(item.title(language))
        .accessibilityValue(count > 0 ? (language == "en" ? "\(count) unread" : "\(count) ungelesen") : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Anzahl ungelesener Nachrichten.
struct CountBadge: View {
    let count: Int

    var body: some View {
        Text("\(count)").font(Theme.font(.caption, .bold).monospacedDigit()).foregroundStyle(Theme.canvas).lineLimit(1).fixedSize()
            .padding(.horizontal, 6).frame(minWidth: 20, minHeight: 20)
            .background(Capsule().fill(Theme.cancelled))
    }
}

/// Erneutes Antippen des aktiven Reiters: zurück zur ersten Seite, dort ganz nach oben.
@MainActor
enum TabRoot {
    static func pop() {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
        guard let root = windows.first(where: { $0.isKeyWindow })?.rootViewController,
              let tabs = find(UITabBarController.self, in: root),
              let navigation = tabs.selectedViewController.flatMap({ find(UINavigationController.self, in: $0) }) else { return }
        if navigation.viewControllers.count > 1 {
            navigation.popToRootViewController(animated: true)
        } else if let scroll = scrollView(in: navigation.view) {
            scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: -scroll.adjustedContentInset.top), animated: true)
        }
    }

    private static func find<T: UIViewController>(_ type: T.Type, in controller: UIViewController) -> T? {
        if let match = controller as? T { return match }
        for child in controller.children { if let match = find(type, in: child) { return match } }
        return nil
    }

    /// Erste senkrecht scrollende Ansicht; die Leisten mit Pillen scrollen nur waagrecht.
    private static func scrollView(in view: UIView) -> UIScrollView? {
        if let scroll = view as? UIScrollView, scroll.contentSize.height > scroll.bounds.height { return scroll }
        for child in view.subviews { if let match = scrollView(in: child) { return match } }
        return nil
    }
}
