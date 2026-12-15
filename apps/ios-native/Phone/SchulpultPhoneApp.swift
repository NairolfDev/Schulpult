import SwiftUI

@main
@MainActor
struct SchulpultPhoneApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("themeMode") private var themeMode = "system"

    init() {
        _ = WatchPublisher.shared
        BackgroundCalendarRefresh.register()
    }

    var body: some Scene {
        WindowGroup {
            SchoolView()
                .tint(Color(red: 37 / 255, green: 99 / 255, blue: 235 / 255))
                .preferredColorScheme(themeMode == "dark" ? .dark : (themeMode == "light" ? .light : nil))
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { BackgroundCalendarRefresh.schedule() }
        }
    }
}
