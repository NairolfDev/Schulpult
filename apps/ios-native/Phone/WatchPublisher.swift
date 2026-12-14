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

    func publish(lessons: [SchoolLesson], language: String, extras newExtras: WatchExtras? = nil) {
        if let newExtras { extras = newExtras }
        let grouped = Dictionary(grouping: lessons, by: \.date)
        let days = grouped.keys.sorted().compactMap { number -> WatchDay? in
            let date = String(format: "%04d-%02d-%02d", number / 10000, number / 100 % 100, number % 100)
            guard WatchDate.parse(date) != nil else { return nil }
            let rows = grouped[number, default: []].sorted { $0.startTime < $1.startTime }.compactMap { lesson -> WatchLesson? in
                guard let start = lessonDate(date, at: lesson.startTime), let end = lessonDate(date, at: lesson.endTime), start < end else { return nil }
                let state: LessonState
                switch lesson.code {
                case "cancelled": state = .cancelled
                case "irregular": state = .changed
                default: state = .normal
                }
                return WatchLesson(s: start, e: end, sub: lesson.subject, name: nil, room: lesson.room,
                                   teacher: lesson.teacher, st: state, c: nil, note: nil)
            }
            return WatchDay(date: date, lessons: rows)
        }
        enqueue(days: Array(days.prefix(7)), language: language)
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
                                   cleared: cleared ? true : nil)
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

    private func lessonDate(_ date: String, at time: Int) -> String? {
        guard (0..<24).contains(time / 100), (0..<60).contains(time % 100) else { return nil }
        return date + String(format: "T%02d:%02d", time / 100, time % 100)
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
