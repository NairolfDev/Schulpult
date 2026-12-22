import Foundation

/// Was der Jetzt-Baustein zeigt. Reine Zeitlogik, in jedem Look gleich.
enum NowState {
    /// Stunde läuft: Minuten bis zum Ende, vergangene Minuten, Länge; `next` ist die nächste Stunde desselben Tags.
    case running(SchoolLesson, left: Int, elapsed: Int, total: Int, next: SchoolLesson?)
    /// Vor der ersten Stunde oder in einer Pause.
    case upcoming(SchoolLesson, minutes: Int)
    /// Heute kommt nichts mehr; `next` ist die erste Stunde des nächsten Schultags.
    case free(next: SchoolLesson?)

    /// Entfallene Stunden zählen nicht. `today` ist yyyymmdd, `time` HHMM.
    static func of(_ lessons: [SchoolLesson], today: Int, time: Int) -> NowState {
        let held = lessons.filter { $0.code != "cancelled" && $0.startTime < $0.endTime && $0.date >= today }
            .sorted { ($0.date, $0.startTime, $0.endTime, $0.subject) < ($1.date, $1.startTime, $1.endTime, $1.subject) }
        let now = DisplayOptions.minutes(time)
        if let lesson = held.first(where: { $0.date == today && $0.startTime <= time && time < $0.endTime }) {
            let start = DisplayOptions.minutes(lesson.startTime), end = DisplayOptions.minutes(lesson.endTime)
            return .running(lesson, left: end - now, elapsed: now - start, total: end - start,
                            next: held.first { $0.date == today && $0.startTime >= lesson.endTime })
        }
        if let lesson = held.first(where: { $0.date == today && $0.startTime > time }) {
            return .upcoming(lesson, minutes: DisplayOptions.minutes(lesson.startTime) - now)
        }
        return .free(next: held.first { $0.date > today })
    }

    var running: SchoolLesson? {
        guard case .running(let lesson, _, _, _, _) = self else { return nil }
        return lesson
    }

    /// Laufende oder als Nächstes kommende Stunde von heute.
    var lesson: SchoolLesson? {
        switch self {
        case .running(let lesson, _, _, _, _), .upcoming(let lesson, _): return lesson
        case .free: return nil
        }
    }

    /// Vergangener Anteil der laufenden Stunde, 0 bis 1.
    var progress: Double {
        guard case .running(_, _, let elapsed, let total, _) = self, total > 0 else { return 0 }
        return min(max(Double(elapsed) / Double(total), 0), 1)
    }

    /// Minuten bis zum Ende der laufenden oder zum Beginn der nächsten Stunde von heute.
    var minutes: Int? {
        switch self {
        case .running(_, let left, _, _, _): return left
        case .upcoming(_, let minutes): return minutes
        case .free: return nil
        }
    }
}

/// Wo in der Tagesliste „Du bist hier“ steht.
enum DayMarker: Equatable {
    /// In der laufenden Stunde (Zeilennummer).
    case inside(Int)
    /// In einer Pause, vor dieser Zeile.
    case before(Int)

    /// `lessons` ist ein Tag, nach Beginn sortiert. Vor der ersten und nach der letzten Stunde gibt es keine Marke.
    static func of(_ lessons: [SchoolLesson], today: Int, time: Int) -> DayMarker? {
        func held(_ lesson: SchoolLesson) -> Bool { lesson.date == today && lesson.code != "cancelled" }
        if let index = lessons.lastIndex(where: { held($0) && $0.startTime <= time && time < $0.endTime }) { return .inside(index) }
        guard lessons.contains(where: { held($0) && $0.endTime <= time }),
              let next = lessons.firstIndex(where: { held($0) && $0.startTime > time }) else { return nil }
        return .before(next)
    }
}

/// Texte des Jetzt-Bausteins, in jedem Look dieselben.
struct NowText {
    let language: String
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var free: String { tr("Frei", "Free") }
    var now: String { tr("Jetzt", "Now") }

    static func clock(_ time: Int) -> String { String(format: "%02d:%02d", time / 100, time % 100) }

    /// „25 Minuten“, ab 100 Minuten „2 Std 5 min“. Nie negativ.
    func duration(_ minutes: Int) -> String {
        let value = max(minutes, 0)
        if value >= 100 { return "\(value / 60) " + tr("Std", "h") + " \(value % 60) min" }
        return "\(value) " + (value == 1 ? tr("Minute", "minute") : tr("Minuten", "minutes"))
    }

    /// „noch 25 Minuten“; `short` für enge Stellen: „noch 25 min“.
    func left(_ minutes: Int, short: Bool = false) -> String {
        let text = short && max(minutes, 0) < 100 ? "\(max(minutes, 0)) min" : duration(minutes)
        return language == "en" ? text + " left" : "noch " + text
    }

    /// „Raum 112 bei Bauer“, ohne Raum oder Lehrkraft nur der andere Teil.
    func place(room: String, teacher: String) -> String {
        [room.isEmpty ? "" : tr("Raum ", "Room ") + room, teacher.isEmpty ? "" : tr("bei ", "with ") + teacher]
            .filter { !$0.isEmpty }.joined(separator: " ")
    }

    private func inRoom(_ lesson: SchoolLesson, _ name: String) -> String {
        lesson.room.isEmpty ? name : name + tr(" in Raum ", " in room ") + lesson.room
    }

    /// Worauf die Minuten zählen, bei „Frei“ die erste Stunde des nächsten Schultags. `name` liefert den Langnamen.
    func target(_ state: NowState, today: Int, name: (SchoolLesson) -> String) -> String {
        switch state {
        case .running(_, _, _, _, nil): return tr("bis Schulschluss", "until school is over")
        case .running(let lesson, _, _, _, let next?):
            let text = inRoom(next, name(next))
            return next.startTime == lesson.endTime ? tr("bis ", "until ") + text : tr("bis zur Pause, danach ", "until the break, then ") + text
        case .upcoming(let next, _): return tr("frei bis ", "free until ") + inRoom(next, name(next))
        case .free(nil): return ""
        case .free(let next?): return when(next, today: today) + ": " + inRoom(next, name(next))
        }
    }

    /// „Montag, 08:00“, ab einer Woche mit Datum; am selben Tag nur die Uhrzeit.
    func when(_ lesson: SchoolLesson, today: Int, calendar: Calendar = .current) -> String {
        let clock = Self.clock(lesson.startTime)
        guard lesson.date != today, let date = Self.date(lesson.date, calendar), let start = Self.date(today, calendar) else { return clock }
        let days = calendar.dateComponents([.day], from: start, to: date).day ?? 0
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: tr("de", "en"))
        formatter.dateFormat = days < 7 ? "EEEE" : tr("EEE, d. MMMM", "EEE, d MMMM")
        return formatter.string(from: date) + ", " + clock
    }

    private static func date(_ number: Int, _ calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: number / 10000, month: number / 100 % 100, day: number % 100))
    }
}
