import SwiftUI

@main
@MainActor
struct SchulpultPhoneApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("themeMode") private var themeMode = "system"
    @AppStorage("compactDensity") private var compactDensity = false

    init() {
        _ = WatchPublisher.shared
        BackgroundCalendarRefresh.register()
        LookBars.apply()
    }

    var body: some Scene {
        WindowGroup {
            SchoolView()
                .modifier(DisplayEffectsModifier())
                .environment(\.defaultMinListRowHeight, compactDensity ? 28 : 44)
                .preferredColorScheme(themeMode == "dark" ? .dark : (themeMode == "light" ? .light : nil))
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { BackgroundCalendarRefresh.schedule() }
        }
    }
}
