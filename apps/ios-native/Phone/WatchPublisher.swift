import Foundation
import WatchConnectivity

/// Zusatzdaten für die Uhr: nächste Prüfung, Fehlstundensumme und nächste Eduvidual-Abgabe.
struct WatchExtras: Equatable {
    var exam: WatchExam?
    var abs: WatchAbsence?
    var due: WatchExam?
}

@MainActor
final class WatchPublisher: NSObject, WCSessionDelegate {
    static let shared = WatchPublisher()

    private let session: WCSession?
    private var pendingPayload: String?
    private var lastTimestamp = Date.distantPast
    private var extras = WatchExtras()
    private static let pendingClearKey = "watch_pending_clear"

    override private init() {
        session = WCSession.isSupported() ? .default : nil
        super.init()
        // Ein nicht zugestelltes Löschen überlebt einen Neustart der App.
        pendingPayload = UserDefaults.standard.string(forKey: Self.pendingClearKey)
        session?.delegate = self
        session?.activate()
    }

    func publish(lessons: [SchoolLesson], language: String, extras newExtras: WatchExtras? = nil, merge: Bool = true) {
        if let newExtras { extras = newExtras }
        enqueue(days: WatchPayload.days(from: lessons, merge: merge), language: language)
    }

    func clear(language: String) {
        extras = WatchExtras()
        enqueue(days: [], language: language, cleared: true)
    }

    private func enqueue(days: [WatchDay], language: String, cleared: Bool = false) {
        let timestamp = max(Date(), lastTimestamp.addingTimeInterval(0.002))
        lastTimestamp = timestamp
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let payload = WatchPayload(v: WatchPayload.version, at: formatter.string(from: timestamp),
                                   lang: language, profile: nil, days: days, abs: extras.abs, exam: extras.exam, due: extras.due,
                                   cleared: cleared ? true : nil, look: Look.of(UserDefaults.standard.string(forKey: "look")).rawValue)
        guard let data = try? JSONEncoder().encode(payload), data.count < 90_000,
              let text = String(data: data, encoding: .utf8) else { return }
        pendingPayload = text
        if cleared { UserDefaults.standard.set(text, forKey: Self.pendingClearKey) }
        else { UserDefaults.standard.removeObject(forKey: Self.pendingClearKey) }
        flush()
    }

    private func flush() {
        guard let session, session.activationState == .activated,
              session.isPaired, session.isWatchAppInstalled, let pendingPayload else { return }
        do {
            try session.updateApplicationContext(["units": pendingPayload])
            if pendingPayload == UserDefaults.standard.string(forKey: Self.pendingClearKey) {
                UserDefaults.standard.removeObject(forKey: Self.pendingClearKey)
            }
            self.pendingPayload = nil
        } catch {
            // Retry the latest snapshot when the watch session changes.
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        Task { @MainActor in flush() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        Task { @MainActor in self.session?.activate() }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in flush() }
    }
}
