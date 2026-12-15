import Foundation

/// Startkarten wie in Flutter (`UserSettings.homeCardIds`).
enum HomeCard: String, CaseIterable, Identifiable {
    case now, day, news, absences, exams, changes, homework, eduvidual, holidays, messages
    var id: String { rawValue }

    func title(_ language: String) -> String {
        let en = language == "en"
        switch self {
        case .now: return en ? "Now" : "Jetzt"
        case .day: return en ? "Today" : "Heute"
        case .news: return en ? "News" : "Neuigkeiten"
        case .absences: return en ? "Absences" : "Fehlstunden"
        case .exams: return en ? "Exams" : "Prüfungen"
        case .changes: return en ? "Changes" : "Änderungen"
        case .homework: return en ? "Homework" : "Hausübungen"
        case .eduvidual: return en ? "Eduvidual" : "Eduvidual"
        case .holidays: return en ? "Holidays" : "Ferien"
        case .messages: return en ? "Messages" : "Nachrichten"
        }
    }

    var symbol: String {
        switch self {
        case .now: return "clock"
        case .day: return "calendar"
        case .news: return "newspaper"
        case .absences: return "person.badge.clock"
        case .exams: return "doc.text"
        case .changes: return "arrow.triangle.2.circlepath"
        case .homework: return "checklist"
        case .eduvidual: return "books.vertical"
        case .holidays: return "sun.max"
        case .messages: return "envelope"
        }
    }
}

/// Reihenfolge und Sichtbarkeit der Startkarten; Sync-Felder `homeCardOrder` und `homeHiddenCards` (JSON-Text einer Liste).
enum HomeCards {
    static let ids = HomeCard.allCases.map(\.rawValue)

    /// Bekannte Karten ohne Doppelte in der gegebenen Reihenfolge, fehlende bekannte hinten angehängt.
    static func order(_ raw: [String]?) -> [String] {
        var seen = Set<String>()
        let known = (raw ?? []).filter { ids.contains($0) && seen.insert($0).inserted }
        return known + ids.filter { !known.contains($0) }
    }

    static func hidden(_ raw: [String]?) -> [String] {
        var seen = Set<String>()
        return (raw ?? []).filter { ids.contains($0) && seen.insert($0).inserted }
    }

    static func visible(order: [String], hidden: [String]) -> [HomeCard] {
        Self.order(order).filter { !hidden.contains($0) }.compactMap(HomeCard.init(rawValue:))
    }

    /// JSON-Text einer Stringliste (wie `jsonEncode` in Dart); `nil` bei Unlesbarem.
    static func decode(_ text: String?) -> [String]? {
        guard let data = text?.data(using: .utf8), let list = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return nil }
        return list.map { ($0 as? String) ?? "\($0)" }
    }

    static func encode(_ list: [String]) -> String {
        (try? JSONSerialization.data(withJSONObject: list)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
    }
}

/// Daten für die Inhalte der Karten.
struct HomeInput {
    var lessons: [SchoolLesson] = []
    var exams: [UntisModuleItem] = []
    var homework: [UntisModuleItem] = []
    var homeworkDone: Set<Int> = []
    var absences: [AbsenceEntry]?
    var absenceLimit = 32
    var deadlines: [EduvidualDeadline] = []
    var school = SchoolCalendar()
    var messages: [UntisMessage] = []
    var news: [UntisNewsItem] = []
    /// Tag (yyyymmdd), für den `news` geladen wurde; nur die Neuigkeiten von heute werden gezeigt (wie Flutter `todayNews`).
    var newsDay = 0
}

enum HomeContent {
    private static func time(_ value: Int) -> String { String(format: "%02d:%02d", value / 100, value % 100) }

    private static func day(_ value: Int, _ language: String) -> String {
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let month = (value / 100 % 100 - 1)
        return language == "en" ? "\(value % 100) \(months.indices.contains(month) ? months[month] : "")" : "\(value % 100).\(value / 100 % 100)."
    }

    /// Zeilen einer Karte; leer, wenn es nichts zu zeigen gibt (die Karte bleibt dann verborgen).
    static func lines(_ card: HomeCard, _ input: HomeInput, now: Date, language: String, calendar: Calendar = .current) -> [String] {
        let en = language == "en"
        let today = AbsenceStats.number(now, calendar)
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        let clock = (parts.hour ?? 0) * 100 + (parts.minute ?? 0)
        func label(_ lesson: SchoolLesson) -> String { [lesson.subject, lesson.room].filter { !$0.isEmpty }.joined(separator: " · ") }
        let todays = input.lessons.filter { $0.date == today }.sorted { ($0.startTime, $0.id) < ($1.startTime, $1.id) }
        let held = todays.filter { $0.code != "cancelled" }

        switch card {
        case .now:
            if let current = held.first(where: { $0.startTime <= clock && clock < $0.endTime }) {
                return [(en ? "Now: " : "Jetzt: ") + label(current) + " (" + (en ? "until " : "bis ") + time(current.endTime) + ")"]
            }
            if let next = held.first(where: { $0.startTime > clock }) {
                return [(en ? "Next: " : "Als Nächstes: ") + label(next) + " (" + time(next.startTime) + ")"]
            }
            return todays.isEmpty ? [] : [en ? "No more lessons today." : "Heute keine weiteren Stunden."]
        case .day:
            return todays.prefix(10).map { lesson in
                let suffix = lesson.code == "cancelled" ? (en ? " – cancelled" : " – entfällt") : (lesson.code == "irregular" ? (en ? " – changed" : " – geändert") : "")
                return "\(time(lesson.startTime)) \(label(lesson))\(suffix)"
            }
        case .absences:
            guard let entries = input.absences else { return [] }
            let year = input.school.schoolYear(containing: now, calendar: calendar)
            let summary = AbsenceStats.summary(entries, year: year, calendar: calendar, school: input.school)
            return [en ? "Open: \(summary.openHours) of \(input.absenceLimit) hours" : "Offen: \(summary.openHours) von \(input.absenceLimit) Stunden"]
        case .exams:
            return input.exams.filter { $0.date >= today }.sorted { ($0.date, $0.startTime) < ($1.date, $1.startTime) }.prefix(3).map { exam in
                let name = [exam.subject, exam.name.isEmpty ? (exam.subject.isEmpty ? exam.title : "") : exam.name].filter { !$0.isEmpty }.joined(separator: " – ")
                return "\(day(exam.date, language)) \(name)"
            }
        case .changes:
            return input.lessons.filter { $0.date >= today && ($0.code == "cancelled" || $0.code == "irregular") }
                .sorted { ($0.date, $0.startTime) < ($1.date, $1.startTime) }.prefix(5).map { lesson in
                    let kind = lesson.code == "cancelled" ? (en ? "Cancelled" : "Entfall") : (en ? "Change" : "Änderung")
                    return "\(kind): \(lesson.subject), \(day(lesson.date, language)) \(time(lesson.startTime))"
                }
        case .homework:
            return input.homework.filter { !$0.completed && !input.homeworkDone.contains($0.rawID) && $0.date >= today }
                .sorted { ($0.date, $0.rawID) < ($1.date, $1.rawID) }.prefix(4).map { item in
                    let text = item.details.first.map { ": " + ($0.split(separator: "\n").first.map(String.init) ?? $0) } ?? ""
                    return "\(day(item.date, language)) \(item.title)\(text)"
                }
        case .eduvidual:
            return input.deadlines.filter { $0.isOpen(at: now) }.sorted { ($0.due, $0.id) < ($1.due, $1.id) }.prefix(3).map { item in
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: en ? "en" : "de"); formatter.calendar = calendar; formatter.timeZone = calendar.timeZone
                formatter.dateStyle = .short; formatter.timeStyle = .short
                return "\(item.name) · \(formatter.string(from: item.due))"
            }
        case .holidays:
            let ahead = input.school.holidays.filter { $0.end >= today }.sorted { $0.start < $1.start }
            guard let next = ahead.first else { return [] }
            if next.start <= today { return [(en ? "Holidays until " : "Ferien bis ") + day(next.end, language)] }
            return [(en ? "Next holidays: " : "Nächste Ferien: ") + day(next.start, language) + " – " + day(next.end, language)]
        case .messages:
            let unread = UntisMessages.unreadCount(input.messages)
            guard !input.messages.isEmpty else { return [] }
            let newest = UntisMessages.sorted(input.messages.filter { !$0.isRead }).first
            let head = unread == 0 ? (en ? "No unread messages" : "Keine ungelesenen Nachrichten") : (en ? "\(unread) unread" : "\(unread) ungelesen")
            return [head] + (newest.map { [$0.subject.isEmpty ? "–" : $0.subject] } ?? [])
        case .news:
            guard input.newsDay == today else { return [] }
            return input.news.prefix(3).flatMap { item -> [String] in
                let subject = item.subject.trimmingCharacters(in: .whitespacesAndNewlines)
                let text = UntisMessages.plainText(item.text)
                return [subject == card.title(language) ? "" : subject, text].filter { !$0.isEmpty }
            }
        }
    }
}
