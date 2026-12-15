import Foundation

/// Kalenderabgleich im Hintergrund (iOS `BGAppRefreshTask`): was geladen wird und wann ein Ergebnis in den Kalender darf.
enum BackgroundCalendar {
    static let identifier = "dev.nairolf.schulpult.nativepreview.calendar-refresh"
    /// iOS entscheidet selbst, wann die Aufgabe tatsächlich läuft; das ist nur der früheste Zeitpunkt.
    static let minimumInterval: TimeInterval = 4 * 3600
    static let horizonDays = 45

    struct Span: Equatable { let from: Int; let through: Int }

    /// Zwei Wochen Stundenplan (diese und nächste, Montag bis Sonntag) sowie Prüfungen und Hausübungen der nächsten 45 Tage.
    static func spans(now: Date, calendar: Calendar = .current) -> (weeks: [Span], ahead: Span) {
        var monday = calendar
        monday.firstWeekday = 2
        monday.minimumDaysInFirstWeek = 4
        let start = monday.dateInterval(of: .weekOfYear, for: now)?.start ?? monday.startOfDay(for: now)
        func number(_ date: Date) -> Int { AbsenceStats.number(date, calendar) }
        func add(_ days: Int, _ date: Date) -> Date { calendar.date(byAdding: .day, value: days, to: date) ?? date }
        let weeks = [0, 7].map { Span(from: number(add($0, start)), through: number(add($0 + 6, start))) }
        return (weeks, Span(from: number(now), through: number(add(horizonDays, now))))
    }

    /// Wünsche für den Kalender oder `nil`, wenn ein WebUntis-Bereich fehlt: Dann würde der Abgleich fehlende Einträge
    /// als zurückgenommen („Abgesagt: …“) markieren. Fehlende Eduvidual-Fristen lassen deren Einträge unberührt.
    static func entries(now: Date, german: Bool, lessons: [SchoolLesson]?, exams: [UntisModuleItem]?, homework: [UntisModuleItem]?,
                        deadlines: [EduvidualDeadline]?, subjectNames: [String: String], calendar: Calendar = .current) -> [CalendarEntry]? {
        guard let lessons, let exams, let homework else { return nil }
        let today = AbsenceStats.number(now, calendar)
        return CalendarSync.desired(now: now, german: german, lessons: lessons.filter { $0.date >= today }, exams: exams, homework: homework,
                                    deadlines: deadlines ?? [], subjectNames: subjectNames, calendar: calendar)
    }

    /// Sprache wie in der App: `system` folgt der Gerätesprache.
    static func isGerman(_ setting: String?, preferred: [String] = Locale.preferredLanguages) -> Bool {
        if setting == "en" { return false }
        if setting == "de" { return true }
        return preferred.first?.lowercased().hasPrefix("en") != true
    }
}
