import Foundation

// Mirrors packages/units_watch_payload (see its README for the JSON format).

enum LessonState: String, Codable {
    case normal, cancelled, changed, exam, extra

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = LessonState(rawValue: raw) ?? .normal
    }
}

enum WatchDate {
    static let dateTime: DateFormatter = formatter("yyyy-MM-dd'T'HH:mm")
    static let date: DateFormatter = formatter("yyyy-MM-dd")

    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = format
        return f
    }

    static func parse(_ text: String) -> Date? {
        dateTime.date(from: String(text.prefix(16))) ?? date.date(from: String(text.prefix(10)))
    }
}

struct WatchLesson: Codable, Hashable, Identifiable {
    let s: String
    let e: String
    let sub: String
    let name: String?
    let room: String?
    let teacher: String?
    let st: LessonState?
    let c: Int64?
    let note: String?

    var id: String { s + "|" + sub + "|" + (st?.rawValue ?? "") }
    var start: Date { WatchDate.parse(s) ?? .distantPast }
    var end: Date { WatchDate.parse(e) ?? .distantPast }
    var state: LessonState { st ?? .normal }
    var isCancelled: Bool { state == .cancelled }

    func isCurrent(at now: Date) -> Bool { start <= now && end > now }

    func progress(at now: Date) -> Double {
        let total = end.timeIntervalSince(start)
        guard total > 0 else { return 0 }
        return min(max(now.timeIntervalSince(start) / total, 0), 1)
    }

    var place: String {
        [room ?? "", teacher ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct WatchDay: Codable, Hashable, Identifiable {
    let date: String
    let lessons: [WatchLesson]

    var id: String { date }
    var day: Date { WatchDate.parse(date) ?? .distantPast }
    var allCancelled: Bool { lessons.allSatisfy { $0.isCancelled } }
}

struct WatchAbsence: Codable, Hashable {
    let hours: Int
    let limit: Int

    enum CodingKeys: String, CodingKey {
        case hours = "h"
        case limit = "max"
    }

    /// 0 fine, 1 attention (≥ 50 %), 2 warning (≥ 75 %), 3 limit reached.
    var level: Int {
        guard limit > 0 else { return 0 }
        let ratio = Double(hours) / Double(limit)
        if ratio >= 1 { return 3 }
        if ratio >= 0.75 { return 2 }
        if ratio >= 0.5 { return 1 }
        return 0
    }
}

struct WatchExam: Codable, Hashable {
    let date: String
    let sub: String
    let title: String?

    var day: Date { WatchDate.parse(date) ?? .distantPast }
}

struct WatchPayload: Codable {
    static let version = 1

    let v: Int
    let at: String
    let lang: String?
    let profile: String?
    let days: [WatchDay]
    let abs: WatchAbsence?
    let exam: WatchExam?
    /// Next open Eduvidual deadline (sub = course, title = assignment).
    let due: WatchExam?

    var generatedAt: Date { WatchDate.parse(at) ?? .distantPast }
    var language: String { lang == "de" ? "de" : "en" }

    static func decode(_ text: String) -> WatchPayload? {
        guard let data = text.data(using: .utf8),
              let payload = try? JSONDecoder().decode(WatchPayload.self, from: data),
              payload.v >= 1, payload.v <= version
        else { return nil }
        return payload
    }

    struct Now {
        var current: WatchLesson?
        var next: WatchLesson?
        var day: WatchDay?
    }

    /// Current/next lesson and the day to list (same rules as the Dart side).
    func state(at now: Date, calendar: Calendar = .current) -> Now {
        let today = calendar.startOfDay(for: now)
        var result = Now()
        for day in days.sorted(by: { $0.date < $1.date }) {
            let date = calendar.startOfDay(for: day.day)
            if date < today { continue }
            let isToday = date == today
            for lesson in day.lessons.sorted(by: { $0.s < $1.s }) where !lesson.isCancelled {
                if isToday && lesson.isCurrent(at: now) {
                    if result.current == nil { result.current = lesson }
                } else if lesson.start > now, result.next == nil {
                    result.next = lesson
                }
            }
            let hasLeft = day.lessons.contains { !$0.isCancelled && $0.end > now }
            if result.day == nil, isToday ? hasLeft : !day.allCancelled {
                result.day = day
            }
            if result.next != nil && result.day != nil { break }
        }
        return result
    }

    func days(from now: Date, calendar: Calendar = .current) -> [WatchDay] {
        let today = calendar.startOfDay(for: now)
        return days
            .filter { calendar.startOfDay(for: $0.day) >= today }
            .sorted { $0.date < $1.date }
    }
}
