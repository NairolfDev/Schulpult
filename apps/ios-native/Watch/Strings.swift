import Foundation

/// The watch app's texts in German and English (the phone app's language).
struct Strings {
    let language: String

    init(_ phoneLanguage: String?) {
        let code = phoneLanguage ?? Locale.preferredLanguages.first.map { String($0.prefix(2)) }
        language = code == "en" ? "en" : "de"
    }

    private var de: Bool { language == "de" }
    private var locale: Locale { Locale(identifier: de ? "de_DE" : "en_US") }

    var now: String { de ? "JETZT" : "NOW" }
    var next: String { de ? "ALS NÄCHSTES" : "UP NEXT" }
    var today: String { de ? "Heute" : "Today" }
    var tomorrow: String { de ? "Morgen" : "Tomorrow" }
    var cancelled: String { de ? "Entfall" : "Cancelled" }
    var allCancelled: String { de ? "Alles entfällt" : "All cancelled" }
    var doneToday: String { de ? "Unterricht aus" : "Done for today" }
    var exam: String { de ? "Prüfung" : "Exam" }
    /// Status als Wort, damit er nicht nur an der Farbe hängt.
    func word(for state: LessonState) -> String {
        switch state {
        case .normal: return ""
        case .cancelled: return cancelled
        case .changed: return de ? "Geändert" : "Changed"
        case .exam: return exam
        case .extra: return de ? "Zusätzlich" : "Extra"
        }
    }
    var noLessons: String { de ? "Keine Stunden" : "No lessons" }
    var absences: String { de ? "Fehlstunden" : "Absences" }
    var nextExam: String { de ? "Nächste Prüfung" : "Next exam" }
    var nextDeadline: String { de ? "Nächste Abgabe" : "Next deadline" }
    var emptyBody: String {
        de ? "Öffne Schulpult auf deinem iPhone. Der Stundenplan kommt dann automatisch auf die Uhr."
           : "Open Schulpult on your iPhone. Your timetable then appears here automatically."
    }
    var staleHint: String {
        de ? "Öffne Schulpult am iPhone, um zu aktualisieren." : "Open Schulpult on your iPhone to refresh."
    }

    func minutesLeft(_ minutes: Int) -> String { de ? "noch \(minutes) min" : "\(minutes) min left" }
    func thenLine(_ summary: String) -> String { de ? "Danach: \(summary)" : "Then: \(summary)" }

    func inMinutes(_ minutes: Int) -> String {
        if minutes < 60 { return "in \(minutes) min" }
        let h = minutes / 60, m = minutes % 60
        return m == 0 ? "in \(h) h" : "in \(h) h \(m) min"
    }

    func startsAt(_ time: String) -> String { de ? "ab \(time)" : "from \(time)" }
    func fromPhone(_ time: String) -> String { de ? "Vom iPhone · \(time)" : "From iPhone · \(time)" }

    func time(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    func shortDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.setLocalizedDateFormatFromTemplate("EEE d MMM")
        return f.string(from: date)
    }

    func dayLabel(_ day: Date, now: Date, calendar: Calendar = .current) -> String {
        let diff = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: day)
        ).day ?? 0
        if diff == 0 { return today }
        if diff == 1 { return tomorrow }
        return shortDate(day)
    }
}
