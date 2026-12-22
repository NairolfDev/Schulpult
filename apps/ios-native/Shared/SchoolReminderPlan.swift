import Foundation

/// Offene Eduvidual-Abgabe mit Frist (Moodle `duedate`, `cutoffdate`).
struct EduvidualDeadline: Codable, Equatable, Identifiable {
    let id: Int
    let course: String
    let name: String
    let due: Date
    let cutoff: Date?
    /// Moodle-Modul der Frist (`assign`, `quiz` …).
    var module = ""
}

extension EduvidualDeadline {
    /// Abgaben mit Frist aus `mod_assign_get_assignments`; `course` ist der Kursname.
    static func parse(_ data: Data, courseID: Int, course: String) throws -> [EduvidualDeadline] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let courses = root["courses"] as? [[String: Any]] else { throw MoodleModels.ParseError.invalidResponse }
        return courses.filter { ($0["id"] as? Int) == courseID }.flatMap { entry in
            (entry["assignments"] as? [[String: Any]] ?? []).compactMap { row -> EduvidualDeadline? in
                guard let id = row["id"] as? Int, let name = row["name"] as? String,
                      let due = (row["duedate"] as? NSNumber)?.doubleValue, due > 0 else { return nil }
                let cutoff = (row["cutoffdate"] as? NSNumber)?.doubleValue ?? 0
                return EduvidualDeadline(id: id, course: course, name: name, due: Date(timeIntervalSince1970: due),
                                         cutoff: cutoff > 0 ? Date(timeIntervalSince1970: cutoff) : nil)
            }
        }
    }

    /// Alle Fristen aus einer Abfrage (`core_calendar_get_action_events_by_timesort`), früheste zuerst.
    static func parseEvents(_ data: Data) throws -> [EduvidualDeadline] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let events = root["events"] as? [[String: Any]] else { throw MoodleModels.ParseError.invalidResponse }
        return events.compactMap { row -> EduvidualDeadline? in
            guard let id = row["id"] as? Int, let time = ((row["timesort"] ?? row["timestart"]) as? NSNumber)?.doubleValue, time > 0 else { return nil }
            let course = (row["course"] as? [String: Any])?["fullname"] as? String ?? ""
            let activity = row["activityname"] as? String ?? ""
            return EduvidualDeadline(id: id, course: course, name: activity.isEmpty ? row["name"] as? String ?? "" : activity,
                                     due: Date(timeIntervalSince1970: time), cutoff: nil, module: row["modulename"] as? String ?? "")
        }.sorted { ($0.due, $0.id) < ($1.due, $1.id) }
    }

    /// Wie Flutter `EduvidualState.open`: Fristen in der Zukunft oder bis 14 Tage überfällig, solange abgebbar.
    func isOpen(at now: Date) -> Bool {
        if due > now { return true }
        if let cutoff, cutoff < now { return false }
        return now.timeIntervalSince(due) <= 14 * 86_400
    }

    /// Nächste offene Frist für die Uhr (Fach = Kurs, Titel = Aufgabe).
    static func nextWatchDue(_ items: [EduvidualDeadline], at now: Date, calendar: Calendar = .current) -> WatchExam? {
        guard let item = items.filter({ $0.isOpen(at: now) }).min(by: { ($0.due, $0.id) < ($1.due, $1.id) }) else { return nil }
        let parts = calendar.dateComponents([.year, .month, .day], from: item.due)
        let date = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        guard WatchDate.parse(date) != nil else { return nil }
        return WatchExam(date: date, sub: item.course, title: item.name)
    }
}

struct SchoolReminderSettings: Equatable {
    var exams = true
    var examDays = 1
    var homework = true
    var excuse = true
    var excuseDays = 7
    var eveningMinute = 1080
}

/// Prüfungen, Hausübungen, Entschuldigungsfristen und Eduvidual-Abgaben; Regeln wie lib/core/services/reminder_planner.dart.
enum SchoolReminderPlan {
    static func plan(exams: [UntisModuleItem], homework: [UntisModuleItem], absences: [AbsenceEntry],
                     deadlines: [EduvidualDeadline], settings: SchoolReminderSettings, homeworkDone: Set<Int> = [], after now: Date,
                     calendar: Calendar = .current, language: String, limit: Int = 24) -> [TimetableReminder] {
        let german = language != "en"
        let today = AbsenceStats.number(now, calendar)
        let evening = (0..<1440).contains(settings.eveningMinute) ? settings.eveningMinute : 1080
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: german ? "de" : "en")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .none

        func eve(of day: Int, daysBefore: Int) -> Date? {
            guard let date = AbsenceStats.dayDate(day, calendar),
                  let before = calendar.date(byAdding: .day, value: -daysBefore, to: date) else { return nil }
            return calendar.date(bySettingHour: evening / 60, minute: evening % 60, second: 0, of: before)
        }
        var result: [TimetableReminder] = []
        func add(_ id: String, _ at: Date?, _ title: String, _ detail: String) {
            if let at, at > now { result.append(.init(id: id, at: at, title: title, detail: detail)) }
        }

        if settings.exams, (1...7).contains(settings.examDays) {
            for exam in exams where exam.date >= today {
                let name = exam.subject.isEmpty ? exam.title : exam.subject
                guard !name.isEmpty, let day = AbsenceStats.dayDate(exam.date, calendar) else { continue }
                let n = settings.examDays
                let title = german ? (n == 1 ? "\(name) morgen" : "\(name) in \(n) Tagen")
                                   : (n == 1 ? "\(name) tomorrow" : "\(name) in \(n) days")
                var parts: [String] = []
                if !exam.title.isEmpty, exam.title != name { parts.append(exam.title) }
                parts.append(formatter.string(from: day))
                if exam.startTime > 0 { parts.append(String(format: "%02d:%02d", exam.startTime / 100, exam.startTime % 100)) }
                add("exam.\(exam.id).\(exam.date)", eve(of: exam.date, daysBefore: n), title, parts.joined(separator: " · "))
            }
        }

        if settings.homework {
            let open = homework.filter { !$0.completed && !homeworkDone.contains($0.rawID) && $0.date >= today }
            for (due, rows) in Dictionary(grouping: open, by: \.date) {
                var seen = Set<String>()
                let subjects = rows.map(\.title).filter { !$0.isEmpty && seen.insert($0).inserted }.joined(separator: ", ")
                let body = rows.map { row in row.details.first.map { text in "\(row.title): \(text)" } ?? row.title }.joined(separator: "\n")
                add("homework.\(due)", eve(of: due, daysBefore: 1),
                    german ? "Hausaufgaben: \(subjects)" : "Homework: \(subjects)", body)
            }
            for item in deadlines where item.isOpen(at: now) && item.due > now
                && item.due <= (calendar.date(byAdding: .day, value: 30, to: calendar.startOfDay(for: now)) ?? now) {
                let stamp = Int(item.due.timeIntervalSince1970 / 60)
                let time = DateFormatter()
                time.locale = formatter.locale; time.calendar = calendar; time.timeZone = calendar.timeZone
                time.dateStyle = .medium; time.timeStyle = .short
                let body = [item.course, (german ? "Fällig " : "Due ") + time.string(from: item.due)].filter { !$0.isEmpty }.joined(separator: " · ")
                let dayNumber = AbsenceStats.number(item.due, calendar)
                let eveningAt = eve(of: dayNumber, daysBefore: 1)
                add("eduvidual.evening.\(item.id).\(stamp)", eveningAt,
                    german ? "Abgabe morgen: \(item.name)" : "Due tomorrow: \(item.name)", body)
                let soon = item.due.addingTimeInterval(-7200)
                if let eveningAt, soon > eveningAt {
                    add("eduvidual.soon.\(item.id).\(stamp)", soon,
                        german ? "Abgabe in 2 Stunden: \(item.name)" : "Due in 2 hours: \(item.name)", body)
                }
            }
        }

        if settings.excuse {
            var groups: [Int: [AbsenceEntry]] = [:]
            for entry in absences where entry.status == .open {
                guard let deadline = AbsenceStats.deadline(entry, defaultDays: settings.excuseDays, calendar: calendar),
                      deadline >= today else { continue }
                groups[deadline, default: []].append(entry)
            }
            for (deadline, rows) in groups {
                let days = Set(rows.map(\.start)).sorted().compactMap { AbsenceStats.dayDate($0, calendar) }.map { formatter.string(from: $0) }
                add("excuse.\(deadline)", eve(of: deadline, daysBefore: 1),
                    german ? "Entschuldigungsfrist morgen" : "Excuse deadline tomorrow", days.joined(separator: ", "))
            }
        }
        return Array(result.sorted { ($0.at, $0.id) < ($1.at, $1.id) }.prefix(limit))
    }
}
