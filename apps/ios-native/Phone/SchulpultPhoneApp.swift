import SwiftUI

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
