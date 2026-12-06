import Foundation
import WatchConnectivity

/// Receives the timetable the iPhone app sends with
/// `updateApplicationContext(["units": json, "v": 1])` and keeps the last copy,
/// so the watch app works without the phone nearby.
@MainActor
final class SessionStore: NSObject, ObservableObject {
    @Published private(set) var payload: WatchPayload?

    private let storageKey = "units_watch_payload"

    override init() {
        super.init()
        if let saved = UserDefaults.standard.string(forKey: storageKey) {
            payload = WatchPayload.decode(saved)
        }
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    fileprivate func apply(_ text: String?) {
        guard let text, let candidate = WatchPayload.decode(text) else { return }
        if let current = payload, candidate.generatedAt <= current.generatedAt { return }
        payload = candidate
        UserDefaults.standard.set(text, forKey: storageKey)
    }
}

extension SessionStore: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        let text = session.receivedApplicationContext["units"] as? String
        Task { @MainActor in self.apply(text) }
    }

    nonisolated func session(
        _ session: WCSession,
        didReceiveApplicationContext applicationContext: [String: Any]
    ) {
        let text = applicationContext["units"] as? String
        Task { @MainActor in self.apply(text) }
    }
}
