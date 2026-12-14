import Foundation
import WatchConnectivity

/// Receives the timetable the iPhone app sends with
/// `updateApplicationContext(["units": json, "v": 1])` and keeps the last copy,
/// so the watch app works without the phone nearby. A "cleared" snapshot
/// (sign-out, profile switch, watch sync turned off) deletes that copy.
@MainActor
final class SessionStore: NSObject, ObservableObject {
    @Published private(set) var payload: WatchPayload?

    private let storageKey = "units_watch_payload"
    private let clearedKey = "units_watch_cleared_at"
    private var clearedAt: Date?

    override init() {
        super.init()
        let defaults = UserDefaults.standard
        if defaults.object(forKey: clearedKey) != nil {
            clearedAt = Date(timeIntervalSince1970: defaults.double(forKey: clearedKey))
        }
        if let saved = defaults.string(forKey: storageKey) {
            if let restored = WatchPayload.decode(saved), restored.cleared != true,
               clearedAt.map({ restored.generatedAt > $0 }) ?? true {
                payload = restored
            } else {
                defaults.removeObject(forKey: storageKey)
            }
        }
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    fileprivate func apply(_ text: String?) {
        guard let text, let candidate = WatchPayload.decode(text) else { return }
        let defaults = UserDefaults.standard
        switch candidate.update(over: payload, clearedAt: clearedAt) {
        case .ignore:
            return
        case .replace:
            payload = candidate
            defaults.set(text, forKey: storageKey)
        case .clear:
            payload = nil
            clearedAt = candidate.generatedAt
            defaults.removeObject(forKey: storageKey)
            defaults.set(candidate.generatedAt.timeIntervalSince1970, forKey: clearedKey)
        }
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
