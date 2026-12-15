import Foundation

/// Planner rules shared with Flutter (lib/core/services/planner_logic.dart, NoteKeys, PlannerStore).
enum PlannerLogic {
    static func lessonNoteKey(date: Int, subject: String, start: Int) -> String { "L:\(date):\(subject.uppercased()):\(start)" }
    static func subjectNoteKey(_ subject: String) -> String { "S:" + subject.uppercased() }

    /// Trimmed text is stored; empty text removes the note (like Flutter's setNote).
    static func settingNote(_ data: PlannerData, key: String, text: String) -> PlannerData {
        var next = data
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { next.notes.removeValue(forKey: key) } else { next.notes[key] = trimmed }
        return next
    }

    static func settingHomework(_ data: PlannerData, id: Int, done: Bool) -> PlannerData {
        var next = data
        next.homeworkDone.removeAll { $0 == id }
        if done { next.homeworkDone.append(id) }
        return next
    }

    static func isHomeworkDone(_ data: PlannerData, id: Int, completedInUntis: Bool) -> Bool {
        completedInUntis || data.homeworkDone.contains(id)
    }

    /// Days for [sessions] study sessions before the exam: spread evenly, the last on the day before.
    static func studyDays(today: Date, exam: Date, sessions: Int = 4, calendar: Calendar = .current) -> [Date] {
        let start = calendar.startOfDay(for: today)
        let examDay = calendar.startOfDay(for: exam)
        let days = calendar.dateComponents([.day], from: start, to: examDay).day ?? 0
        guard days > 0 else { return [] }
        let count = min(max(sessions, 1), days)
        var result: [Date] = []
        for index in 0..<count {
            let offset = (index + 1) * days / count - 1
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
            if result.last != day { result.append(day) }
        }
        return result
    }

    static func hasStudyPlan(_ data: PlannerData, examID: Int) -> Bool { data.todos.contains { $0.examId == examID } }

    static func removingStudyPlan(_ data: PlannerData, examID: Int) -> PlannerData {
        var next = data
        next.todos.removeAll { $0.examId == examID }
        return next
    }

    /// To-dos preparing for an exam on [examDate] (yyyymmdd). The last step is the final review.
    static func studyPlan(examID: Int, subject: String, text: String, examDate: Int, today: Date, sessions: Int = 4,
                          calendar: Calendar = .current, language: String, newID: () -> String = { UUID().uuidString }) -> [PlannerTask] {
        var parts = DateComponents()
        parts.year = examDate / 10000; parts.month = examDate / 100 % 100; parts.day = examDate % 100
        guard let exam = calendar.date(from: parts) else { return [] }
        let days = studyDays(today: today, exam: exam, sessions: sessions, calendar: calendar)
        let name = subject.isEmpty ? (language == "en" ? "Exam" : "Prüfung") : subject
        return days.enumerated().map { index, day in
            var task = PlannerTask()
            task.id = newID()
            task.title = index == days.count - 1 && days.count > 1
                ? (language == "en" ? "\(name): final review" : "\(name): wiederholen")
                : (language == "en" ? "\(name): study (\(index + 1)/\(days.count))" : "\(name): lernen (\(index + 1)/\(days.count))")
            task.subject = subject.isEmpty ? nil : subject
            task.due = PlannerDates.string(day)
            task.note = text.isEmpty ? nil : text
            task.examId = examID
            task.createdAt = PlannerDates.string(today)
            return task
        }
    }
}
