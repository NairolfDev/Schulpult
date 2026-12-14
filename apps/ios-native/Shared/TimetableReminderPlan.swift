import Foundation

struct TimetableReminder: Equatable {
    let id: String
    let at: Date
    let title: String
    let detail: String

    static func plan(_ lessons: [SchoolLesson], after now: Date, calendar: Calendar = .current,
                     language: String, briefingMinute: Int?, lead: Int?) -> [TimetableReminder] {
        let last = calendar.date(byAdding: .day, value: 8, to: calendar.startOfDay(for: now)) ?? now
        let german = language != "en"
        func at(_ date: Int, minute: Int) -> Date? {
            guard (0..<1440).contains(minute), date >= 19000101 && date <= 22001231 else { return nil }
            return calendar.date(from: DateComponents(year: date / 10000, month: date / 100 % 100, day: date % 100,
                                                     hour: minute / 60, minute: minute % 60))
        }
        func minute(_ time: Int) -> Int? {
            guard (0...2359).contains(time), time % 100 < 60 else { return nil }
            return time / 100 * 60 + time % 100
        }
        var result: [TimetableReminder] = []
        for (day, rows) in Dictionary(grouping: lessons, by: \.date) {
            guard let midnight = at(day, minute: 0), midnight >= calendar.startOfDay(for: now), midnight < last else { continue }
            let active = rows.filter { $0.code != "cancelled" }.sorted { ($0.startTime, $0.id) < ($1.startTime, $1.id) }
            if let briefingMinute, let delivery = at(day, minute: briefingMinute), delivery > now {
                var parts: [String] = []
                if let first = active.first, !first.room.isEmpty { parts.append(german ? "Erster Raum · \(first.room)" : "First room · \(first.room)") }
                let cancelled = rows.count - active.count
                if cancelled > 0 { parts.append(german ? "\(cancelled) entfallen" : "\(cancelled) cancelled") }
                let changed = active.filter { $0.code == "irregular" }.count
                if changed > 0 { parts.append(german ? "\(changed) geändert" : "\(changed) changed") }
                let count = german ? "\(active.count) Stunden" : "\(active.count) lessons"
                result.append(.init(id: "briefing.\(day)", at: delivery, title: german ? "Morgenübersicht" : "Morning briefing",
                                    detail: ([count] + parts).joined(separator: " · ")))
            }
            if let lead, (1...30).contains(lead) {
                var previous: SchoolLesson?
                var seen = Set<String>()
                for lesson in active {
                    guard let start = minute(lesson.startTime), let end = minute(lesson.endTime), end > start else { continue }
                    let id = "lesson.\(day).\(lesson.startTime).\(lesson.id)"
                    let slot = "\(lesson.startTime)|\(lesson.subject)|\(lesson.room)|\(lesson.teacher)"
                    guard seen.insert(slot).inserted else { continue }
                    let adjacent = previous.map { row in
                        let gap = start - (minute(row.endTime) ?? start)
                        return (0...15).contains(gap) && row.subject == lesson.subject && row.room == lesson.room && row.teacher == lesson.teacher && row.code == lesson.code
                    } ?? false
                    previous = lesson
                    guard !adjacent, let starts = at(day, minute: start) else { continue }
                    let delivery = starts.addingTimeInterval(-Double(lead * 60))
                    guard delivery > now else { continue }
                    let name = lesson.subject.isEmpty ? (german ? "Unterricht" : "Lesson") : lesson.subject
                    let detail = lesson.room.isEmpty ? name : "\(name) · \(lesson.room)"
                    result.append(.init(id: id, at: delivery, title: german ? "Nächste Stunde" : "Next lesson", detail: detail))
                }
            }
        }
        return Array(result.sorted { ($0.at, $0.id) < ($1.at, $1.id) }.prefix(32))
    }
}
