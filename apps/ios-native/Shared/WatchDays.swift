import Foundation

extension WatchPayload {
    static let maxDays = 7

    private static func localTime(_ date: String, _ time: Int) -> String? {
        guard (0..<24).contains(time / 100), (0..<60).contains(time % 100) else { return nil }
        return date + String(format: "T%02d:%02d", time / 100, time % 100)
    }

    /// Tage für die Uhr wie Flutter `WatchSyncService`: je Tag optional Doppelstunden zusammenfassen, parallele Gruppenstunden mit
    /// gleichem Beginn, Fach und Status zu einer Zeile verdichten, höchstens `maxDays` Tage.
    static func days(from lessons: [SchoolLesson], merge: Bool) -> [WatchDay] {
        var seen = Set<String>()
        let unique = lessons.filter { seen.insert("\($0.id)|\($0.date)|\($0.startTime)").inserted }
        let grouped = Dictionary(grouping: unique, by: \.date)
        var days: [WatchDay] = []
        for number in grouped.keys.sorted() {
            if days.count >= maxDays { break }
            let date = String(format: "%04d-%02d-%02d", number / 10000, number / 100 % 100, number % 100)
            guard WatchDate.parse(date) != nil else { continue }
            var slots = Set<String>()
            let rows = DisplayOptions.merge(grouped[number, default: []], enabled: merge).compactMap { lesson -> WatchLesson? in
                guard slots.insert("\(lesson.startTime)|\(lesson.subject)|\(lesson.code == "cancelled")").inserted,
                      let start = localTime(date, lesson.startTime), let end = localTime(date, lesson.endTime), start < end else { return nil }
                let state: LessonState
                switch lesson.code {
                case "cancelled": state = .cancelled
                case "irregular": state = .changed
                default: state = .normal
                }
                return WatchLesson(s: start, e: end, sub: lesson.subject, name: nil, room: lesson.room,
                                   teacher: lesson.teacher, st: state, c: nil, note: nil)
            }
            days.append(WatchDay(date: date, lessons: rows))
        }
        return days
    }
}
