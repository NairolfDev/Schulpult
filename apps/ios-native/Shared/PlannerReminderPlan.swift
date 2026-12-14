import Foundation

struct PlannerReminder: Equatable {
    let taskID: String
    let at: Date
    let title: String

    static func plan(_ tasks: [PlannerTask], after now: Date, limit: Int = 24) -> [PlannerReminder] {
        guard limit > 0 else { return [] }
        let sorted = tasks.compactMap { task -> PlannerReminder? in
            guard !task.done, !task.id.isEmpty, let at = PlannerDates.date(task.remindAt), at > now else { return nil }
            let title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }
            return PlannerReminder(taskID: task.id, at: at, title: title)
        }.sorted { ($0.at, $0.taskID) < ($1.at, $1.taskID) }
        var seen = Set<String>()
        return Array(sorted.filter { seen.insert($0.taskID).inserted }.prefix(limit))
    }
}
