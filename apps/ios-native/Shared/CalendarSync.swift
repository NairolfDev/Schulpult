import Foundation

/// Ein Eintrag, den Schulpult im eigenen Gerätekalender haben möchte (wie Flutter `CalendarEvent`).
struct CalendarEntry: Codable, Equatable {
    var key: String
    var title: String
    var details = ""
    var location = ""
    var start: Date
    var end: Date
    var allDay = false
    var alarmMinutes: Int?

    /// Stabiler Fingerabdruck der Inhalte; ändert sich nichts, wird nicht neu geschrieben.
    var hash: String {
        let fields: [String: Any] = ["title": title, "details": details, "location": location, "start": Int(start.timeIntervalSince1970 * 1000),
                                     "end": Int(end.timeIntervalSince1970 * 1000), "allDay": allDay, "alarm": alarmMinutes ?? -1]
        return (try? JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? key
    }

    /// Der Eintrag, nachdem die Quelle ihn zurückgenommen hat („Abgesagt: …“, ohne Erinnerung).
    func cancelled(german: Bool) -> CalendarEntry {
        CalendarEntry(key: key, title: (german ? "Abgesagt: " : "Cancelled: ") + title,
                      details: german ? "Von der Quelle abgesagt bzw. zurückgenommen." : "Withdrawn by the source.",
                      location: location, start: start, end: end, allDay: allDay)
    }
}

/// Was über einen geschriebenen Eintrag bekannt ist. `id == nil`: vom Nutzer gelöscht, wird nie neu angelegt.
struct TrackedCalendarEntry: Codable, Equatable {
    var id: String?
    var hash: String
    var entry: CalendarEntry
    var cancelled = false
}

enum CalendarSync {
    /// Prüfungen, Entfälle, Änderungen, späterer Beginn, Hausübungen und Eduvidual-Abgaben, die noch nicht zu Ende sind
    /// (Regeln wie `desiredCalendarEvents` in Flutter). Unabhängig von Anzeigeeinstellungen und Häkchen.
    static func desired(now: Date, german: Bool, lessons: [SchoolLesson] = [], exams: [UntisModuleItem] = [],
                        homework: [UntisModuleItem] = [], deadlines: [EduvidualDeadline] = [], subjectNames: [String: String] = [:],
                        calendar: Calendar = .current) -> [CalendarEntry] {
        func subjectName(_ short: String) -> String {
            let long = subjectNames[short.uppercased()] ?? ""
            return long.isEmpty ? short : long
        }
        func lines(_ parts: [String?]) -> String { parts.compactMap { $0 }.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.joined(separator: "\n") }
        func moment(_ day: Int, _ time: Int) -> Date? {
            guard let date = AbsenceStats.dayDate(day, calendar), (0...2359).contains(time), time % 100 < 60 else { return nil }
            return calendar.date(bySettingHour: time / 100, minute: time % 100, second: 0, of: date)
        }
        let source = german ? "Quelle" : "Source"
        var out: [CalendarEntry] = []

        for lesson in lessons {
            let cancelled = lesson.code == "cancelled"
            guard cancelled || lesson.code == "irregular", let start = moment(lesson.date, lesson.startTime),
                  let end = moment(lesson.date, lesson.endTime) else { continue }
            let prefix = cancelled ? (german ? "Entfall" : "Cancelled") : (german ? "Änderung" : "Change")
            out.append(CalendarEntry(key: "untis-\(cancelled ? "cancel" : "subst")-\(lesson.date)-\(lesson.startTime)-\(lesson.subject)",
                                     title: "\(prefix): \(subjectName(lesson.subject))",
                                     details: lines([cancelled || lesson.teacher.isEmpty ? nil : "\(german ? "Lehrkraft" : "Teacher"): \(lesson.teacher)", "\(source): WebUntis"]),
                                     location: lesson.room, start: start, end: end))
        }

        // Späterer Schulbeginn: die erste gehaltene Stunde eines Tages beginnt nach dem frühesten Beginn aller Tage.
        let byDay = Dictionary(grouping: lessons, by: \.date)
        if let first = lessons.map(\.startTime).min() {
            for (day, rows) in byDay.sorted(by: { $0.key < $1.key }) {
                guard let begin = rows.filter({ $0.code != "cancelled" }).map(\.startTime).min(), begin > first,
                      let start = moment(day, first), let end = moment(day, begin) else { continue }
                let at = String(format: "%d:%02d", begin / 100, begin % 100)
                out.append(CalendarEntry(key: "untis-late-\(day)", title: german ? "Später Schule" : "Later start",
                                         details: lines([german ? "Der Unterricht beginnt erst um \(at) Uhr." : "Lessons start at \(at).", "\(source): WebUntis"]),
                                         start: start, end: end, alarmMinutes: 60))
            }
        }

        for exam in exams where exam.date > 0 {
            guard let day = AbsenceStats.dayDate(exam.date, calendar) else { continue }
            let timed = exam.startTime > 0 && exam.endTime > exam.startTime
            let start = timed ? moment(exam.date, exam.startTime) ?? day : day
            let end = timed ? moment(exam.date, exam.endTime) ?? day : (calendar.date(byAdding: .day, value: 1, to: day) ?? day)
            let name = exam.name.isEmpty ? subjectName(exam.subject) : exam.name
            let type = exam.examType.isEmpty ? (german ? "Prüfung" : "Exam") : exam.examType
            out.append(CalendarEntry(key: "untis-exam-\(exam.rawID)-\(exam.date)", title: "\(type): \(name)",
                                     details: lines([exam.subject.isEmpty ? nil : "\(german ? "Fach" : "Subject"): \(subjectName(exam.subject))", "\(source): WebUntis"]),
                                     start: start, end: end, allDay: !timed))
        }

        for item in homework where item.date > 0 && item.rawID > 0 {
            guard let day = AbsenceStats.dayDate(item.date, calendar) else { continue }
            let subject = subjectName(item.title)
            let text = (item.details.first ?? "").split(separator: "\n", omittingEmptySubsequences: true).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
            out.append(CalendarEntry(key: "untis-hw-\(item.rawID)", title: (german ? "Abgabe: " : "Due: ") + (text.isEmpty ? subject : "\(subject) – \(text)"),
                                     details: lines([item.details.first, "\(source): WebUntis"]),
                                     start: day, end: calendar.date(byAdding: .day, value: 1, to: day) ?? day, allDay: true))
        }

        for item in deadlines {
            out.append(CalendarEntry(key: "edu-\(item.id)", title: (german ? "Abgabe: " : "Due: ") + item.name,
                                     details: lines(["\(german ? "Kurs" : "Course"): \(item.course)", "\(source): Eduvidual"]),
                                     start: item.due, end: item.due.addingTimeInterval(60)))
        }
        return out.filter { $0.end > now }
    }

    /// Bis 5.0.1 trugen Eduvidual-Fristen die Kennung der Aufgabe, jetzt die des Termins. Gleicher Titel und gleiche Zeit ist dieselbe
    /// Frist: der Eintrag zieht auf den neuen Schlüssel um, statt als abgesagt zu gelten und doppelt zu erscheinen.
    static func rekeyedDeadlines(_ tracked: [String: TrackedCalendarEntry], wanted: [String: CalendarEntry]) -> [String: TrackedCalendarEntry] {
        var result = tracked
        for entry in wanted.values where entry.key.hasPrefix("edu-") && tracked[entry.key] == nil {
            guard let old = result.first(where: { key, value in
                key.hasPrefix("edu-") && wanted[key] == nil && value.entry.title == entry.title && value.entry.start == entry.start
            }) else { continue }
            result[old.key] = nil
            result[entry.key] = old.value
        }
        return result
    }

    /// Gleicht den Kalender mit `desired` ab und liefert den neuen Stand. Fasst nie Einträge an, die Schulpult nicht angelegt hat;
    /// ein vom Nutzer gelöschter bleibt gelöscht. Entfällt ein Eintrag in der Quelle, wird er „Abgesagt: …“, solange er noch bevorsteht –
    /// aber nur, wenn die Quelle überhaupt etwas geliefert hat und (bei Stundeneinträgen) der Tag in `lessonDays` liegt.
    /// `upsert` legt an (id `nil`) oder aktualisiert und liefert die Id bzw. `nil`, wenn der Eintrag nicht mehr existiert. Wirft es, bleibt der
    /// Eintrag unverändert und wird beim nächsten Mal erneut versucht.
    static func sync(desired: [CalendarEntry], tracked: [String: TrackedCalendarEntry], now: Date, german: Bool, lessonDays: Set<Int> = [],
                     upsert: @escaping (CalendarEntry, String?) async throws -> String?) async -> [String: TrackedCalendarEntry] {
        var next: [String: TrackedCalendarEntry] = [:]
        let wanted = Dictionary(desired.map { ($0.key, $0) }, uniquingKeysWith: { _, last in last })
        let tracked = rekeyedDeadlines(tracked, wanted: wanted)
        func source(_ key: String) -> String { String(key.split(separator: "-", omittingEmptySubsequences: false).first ?? "") }
        let delivered = Set(wanted.keys.map(source))

        func apply(_ entry: CalendarEntry, old: TrackedCalendarEntry?, cancelled: Bool = false) async {
            if let old, old.id == nil || old.hash == entry.hash { next[entry.key] = old; return }
            do {
                let id = try await upsert(entry, old?.id)
                next[entry.key] = TrackedCalendarEntry(id: id, hash: entry.hash, entry: entry, cancelled: cancelled)
            } catch {
                if let old { next[entry.key] = old }
            }
        }

        for entry in wanted.values.sorted(by: { $0.key < $1.key }) { await apply(entry, old: tracked[entry.key]) }

        for (key, old) in tracked.sorted(by: { $0.key < $1.key }) where wanted[key] == nil {
            if old.entry.end <= now { continue } // vorbei: nicht mehr verfolgen, nichts ändern
            let parts = key.split(separator: "-", omittingEmptySubsequences: false)
            let lessonBased = key.hasPrefix("untis-cancel") || key.hasPrefix("untis-subst") || key.hasPrefix("untis-late")
            let day = parts.count > 2 ? Int(parts[2]) : nil
            let known = delivered.contains(source(key)) && (!lessonBased || day.map(lessonDays.contains) == true)
            if !known || old.cancelled { next[key] = old; continue }
            await apply(old.entry.cancelled(german: german), old: old, cancelled: true)
        }
        return next
    }
}
