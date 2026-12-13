import SwiftUI

@main
@MainActor
struct SchulpultPhoneApp: App {
    init() {
        _ = WatchPublisher.shared
    }

    var body: some Scene {
        WindowGroup {
            SchoolView()
                .tint(Color(red: 37 / 255, green: 99 / 255, blue: 235 / 255))
        }
    }
}
