import Foundation
import UserNotifications

@MainActor
final class PlannerReminderScheduler: NSObject, UNUserNotificationCenterDelegate {
    static let shared = PlannerReminderScheduler()

    enum Result {
        case ready(Int), permissionRequired, failed, replaced
    }

    private static let scopes = ["school.", "extras."]
    private let center = UNUserNotificationCenter.current()
    private var revision: [String: UUID] = [:]
    private var additions: [String: (id: UUID, task: Task<Void, Error>)] = [:]
    private var activeProfile: String?

    private override init() {
        super.init()
        center.delegate = self
    }

    private func scopePrefix(_ profile: String) -> String { "schulpult.planner.\(profile)." }

    func activate(profile: String) { activeProfile = profile }

    func refresh(tasks: [PlannerTask], profile: String, language: String, requestPermission: Bool) async -> Result {
        let title = language == "en" ? "Task reminder" : "Aufgabenerinnerung"
        let planned = PlannerReminder.plan(tasks, after: .now).map {
            TimetableReminder(id: $0.taskID, at: $0.at, title: title, detail: $0.title)
        }
        // The original task identifiers have no category prefix.
        return await schedule(planned, profile: profile, scope: nil, requestPermission: requestPermission)
    }

    /// Prüfungen, Hausübungen, Entschuldigungsfristen und Eduvidual-Abgaben.
    func refreshExtras(_ planned: [TimetableReminder], profile: String, requestPermission: Bool) async -> Result {
        await schedule(planned, profile: profile, scope: "extras.", requestPermission: requestPermission)
    }

    func refreshTimetable(_ planned: [TimetableReminder], profile: String, requestPermission: Bool) async -> Result {
        await schedule(planned, profile: profile, scope: "school.", requestPermission: requestPermission)
    }

    private func schedule(_ planned: [TimetableReminder], profile: String, scope: String?, requestPermission: Bool) async -> Result {
        guard !Task.isCancelled, activeProfile == profile else { return .replaced }
        let version = UUID()
        let key = scopePrefix(profile)
        let category = key + (scope ?? "")
        revision[category] = version
        if let pending = additions[category] { _ = await pending.task.result }
        func owns(_ identifier: String) -> Bool {
            scope != nil ? identifier.hasPrefix(category) : identifier.hasPrefix(key) && !Self.scopes.contains { identifier.hasPrefix(key + $0) }
        }
        do {
            var status = await center.notificationSettings().authorizationStatus
            if status == .notDetermined, requestPermission, revision[category] == version {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
                status = await center.notificationSettings().authorizationStatus
            }
            guard !Task.isCancelled, revision[category] == version else { return .replaced }
            let pending = await center.pendingNotificationRequests().filter { owns($0.identifier) }
            guard !Task.isCancelled, revision[category] == version else { return .replaced }
            let allowed = status == .authorized || status == .provisional || status == .ephemeral
            let plannedIDs = allowed ? Set(planned.map { category + $0.id }) : Set<String>()
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { !plannedIDs.contains($0) })
            if !allowed { return planned.isEmpty ? .ready(0) : .permissionRequired }
            var scheduled = 0
            for entry in planned {
                guard !Task.isCancelled, revision[category] == version else { return .replaced }
                let delay = entry.at.timeIntervalSinceNow
                if delay < 1 { continue }
                let content = UNMutableNotificationContent()
                content.title = entry.title
                content.body = String(entry.detail.prefix(160))
                content.sound = .default
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
                let request = UNNotificationRequest(identifier: category + entry.id, content: content, trigger: trigger)
                let id = UUID()
                let addition = Task { try await center.add(request) }
                additions[category] = (id, addition)
                let result = await addition.result
                if additions[category]?.id == id { additions[category] = nil }
                try result.get()
                if revision[category] == version { scheduled += 1 }
            }
            return revision[category] == version ? .ready(scheduled) : .replaced
        } catch { return revision[category] == version ? .failed : .replaced }
    }

    func clear(profile: String) async {
        let version = UUID()
        let key = scopePrefix(profile)
        let categories = [key] + Self.scopes.map { key + $0 }
        categories.forEach { revision[$0] = version }
        if activeProfile == profile { activeProfile = nil }
        for category in categories {
            if let pending = additions[category] { _ = await pending.task.result }
        }
        let pending = await center.pendingNotificationRequests()
        let visible = await center.deliveredNotifications()
        guard categories.allSatisfy({ revision[$0] == version }) else { return }
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(key) })
        center.removeDeliveredNotifications(withIdentifiers: visible.map(\.request.identifier).filter { $0.hasPrefix(key) })
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                           withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}
