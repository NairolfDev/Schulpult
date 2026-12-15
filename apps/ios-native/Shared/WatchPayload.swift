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
    // Timetable dates are local; timestamps may also carry an ISO 8601 offset.
    static func parse(_ text: String) -> Date? {
        let pattern = #"^\d{4}-\d{2}-\d{2}(?:T\d{2}:\d{2}(?::\d{2}(?:\.\d{1,9})?)?(?:Z|[+-]\d{2}:\d{2})?)?$"#
        guard text.range(of: pattern, options: .regularExpression) != nil else { return nil }
        if text.hasSuffix("Z") || text.range(of: #"[+-]\d{2}:\d{2}$"#, options: .regularExpression) != nil {
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = iso.date(from: text) { return date }
            iso.formatOptions = [.withInternetDateTime]
            if let date = iso.date(from: text) { return date }
            // ISO offsets without seconds are accepted as well.
            let normalized = text.replacingOccurrences(of: #"(T\d{2}:\d{2})(Z|[+-]\d{2}:\d{2})$"#,
                                                       with: "$1:00$2", options: .regularExpression)
            return iso.date(from: normalized)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.isLenient = false
        if let dot = text.firstIndex(of: ".") {
            let count = text.distance(from: text.index(after: dot), to: text.endIndex)
            formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss." + String(repeating: "S", count: count)
        } else if text.count == 19 {
            formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        } else if text.count == 16 {
            formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        } else {
            formatter.dateFormat = "yyyy-MM-dd"
        }
        guard let date = formatter.date(from: text), formatter.string(from: date) == text else { return nil }
        return date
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
    /// Gesetzt, wenn die Uhr ihren lokalen letzten Stand löschen soll (Abmeldung, Profilwechsel, Uhrsync aus).
    var cleared: Bool? = nil

    var generatedAt: Date { WatchDate.parse(at) ?? .distantPast }
    var language: String? { lang == "de" || lang == "en" ? lang : nil }

    enum Update: Equatable { case ignore, replace, clear }

    /// Regeln für den lokalen letzten Stand der Uhr. Nur neuere Stände gelten; nach einem Löschen werden auch verspätete ältere
    /// Stände verworfen, damit die Daten eines abgemeldeten Profils nicht zurückkehren.
    func update(over current: WatchPayload?, clearedAt: Date?) -> Update {
        let stamp = generatedAt
        if let clearedAt, stamp <= clearedAt { return .ignore }
        if let current, stamp <= current.generatedAt { return .ignore }
        return cleared == true ? .clear : .replace
    }

    static func decode(_ text: String) -> WatchPayload? {
        guard let data = text.data(using: .utf8),
              let payload = try? JSONDecoder().decode(WatchPayload.self, from: data),
              payload.v == version,
              WatchDate.parse(payload.at) != nil,
              payload.days.allSatisfy({ day in
                  WatchDate.parse(day.date) != nil && day.lessons.allSatisfy { lesson in
                      guard let start = WatchDate.parse(lesson.s), let end = WatchDate.parse(lesson.e) else { return false }
                      return start < end
                  }
              }),
              payload.exam.map({ WatchDate.parse($0.date) != nil }) ?? true,
              payload.due.map({ WatchDate.parse($0.date) != nil }) ?? true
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
