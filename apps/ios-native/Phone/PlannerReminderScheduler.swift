import Foundation
import UserNotifications

@MainActor
final class PlannerReminderScheduler: NSObject, UNUserNotificationCenterDelegate {
    static let shared = PlannerReminderScheduler()

    enum Result {
        case ready(Int), permissionRequired, failed, replaced
    }

    private let center = UNUserNotificationCenter.current()
    private var revision: [String: UUID] = [:]
    private var additions: [String: (id: UUID, task: Task<Void, Error>)] = [:]
    private var activeProfile: String?

    private override init() {
        super.init()
        center.delegate = self
    }

    private func prefix(_ profile: String) -> String { "schulpult.planner.\(profile)." }

    func activate(profile: String) { activeProfile = profile }

    func refresh(tasks: [PlannerTask], profile: String, language: String, requestPermission: Bool) async -> Result {
        guard !Task.isCancelled, activeProfile == profile else { return .replaced }
        let version = UUID()
        revision[profile] = version
        if let pending = additions[profile] { _ = await pending.task.result }
        let planned = PlannerReminder.plan(tasks, after: .now)
        do {
            var status = await center.notificationSettings().authorizationStatus
            if status == .notDetermined, requestPermission, !planned.isEmpty, revision[profile] == version {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
                status = await center.notificationSettings().authorizationStatus
            }
            guard !Task.isCancelled, revision[profile] == version else { return .replaced }
            let key = prefix(profile)
            let pending = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(key) }
            guard !Task.isCancelled, revision[profile] == version else { return .replaced }
            let allowed = status == .authorized || status == .provisional || status == .ephemeral
            let plannedIDs = allowed ? Set(planned.map { key + $0.taskID }) : Set<String>()
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { !plannedIDs.contains($0) })
            if !allowed { return planned.isEmpty ? .ready(0) : .permissionRequired }
            var scheduled = 0
            for entry in planned {
                guard !Task.isCancelled, revision[profile] == version else { return .replaced }
                let delay = entry.at.timeIntervalSinceNow
                if delay < 1 { continue }
                let content = UNMutableNotificationContent()
                content.title = language == "en" ? "Task reminder" : "Aufgabenerinnerung"
                content.body = String(entry.title.prefix(160))
                content.sound = .default
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
                let request = UNNotificationRequest(identifier: key + entry.taskID, content: content, trigger: trigger)
                let id = UUID()
                let addition = Task { try await center.add(request) }
                additions[profile] = (id, addition)
                let result = await addition.result
                if additions[profile]?.id == id { additions[profile] = nil }
                try result.get()
                if revision[profile] == version { scheduled += 1 }
            }
            return revision[profile] == version ? .ready(scheduled) : .replaced
        } catch { return revision[profile] == version ? .failed : .replaced }
    }

    func clear(profile: String) async {
        let version = UUID()
        revision[profile] = version
        if activeProfile == profile { activeProfile = nil }
        if let pending = additions[profile] { _ = await pending.task.result }
        let key = prefix(profile)
        let pending = await center.pendingNotificationRequests()
        let visible = await center.deliveredNotifications()
        guard revision[profile] == version else { return }
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(key) })
        center.removeDeliveredNotifications(withIdentifiers: visible.map(\.request.identifier).filter { $0.hasPrefix(key) })
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                           withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}
