import SwiftUI
import UIKit

@main
@MainActor
struct SchulpultPhoneApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("themeMode") private var themeMode = "system"
    @AppStorage("accentColor") private var accentColor = "blue"
    @AppStorage("compactDensity") private var compactDensity = false

    init() {
        _ = WatchPublisher.shared
        BackgroundCalendarRefresh.register()
        Self.styleBars()
    }

    /// Große fette Titel und Schulpult-Flächen in Navigations- und Tab-Leiste.
    private static func styleBars() {
        let nav = UINavigationBarAppearance()
        nav.configureWithTransparentBackground()
        nav.largeTitleTextAttributes = [.font: UIFont.systemFont(ofSize: 30, weight: .bold), .foregroundColor: UIColor(Theme.textPrimary)]
        nav.titleTextAttributes = [.font: UIFont.systemFont(ofSize: 17, weight: .semibold), .foregroundColor: UIColor(Theme.textPrimary)]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        let tabs = UITabBarAppearance()
        tabs.configureWithOpaqueBackground()
        tabs.backgroundColor = UIColor(Theme.surface)
        tabs.shadowColor = UIColor(Theme.border)
        UITabBar.appearance().standardAppearance = tabs
        UITabBar.appearance().scrollEdgeAppearance = tabs
    }

    var body: some Scene {
        WindowGroup {
            SchoolView()
                .modifier(DisplayEffectsModifier())
                .tint(AccentTint.color(accentColor))
                .environment(\.defaultMinListRowHeight, compactDensity ? 28 : 44)
                .preferredColorScheme(themeMode == "dark" ? .dark : (themeMode == "light" ? .light : nil))
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { BackgroundCalendarRefresh.schedule() }
        }
    }
}
