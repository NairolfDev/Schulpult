import Foundation

/// In WebUntis freigegebene Note (lib: UntisGrade in packages/schulpult_school).
struct UntisGrade: Codable, Equatable {
    var subject: String
    var date: Int
    var grade: Double
    var text = ""
    var examType = ""
}

enum UntisGradeParser {
    /// "2", "2,5", "2+" oder "3-" (1 bis 5); wie `UntisGrade.parseMark`.
    static func parseMark(_ raw: String) -> Double? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = text.replacingOccurrences(of: ",", with: ".").filter { $0.isNumber || $0 == "." }
        guard let number = Double(cleaned), number >= 1, number <= 5 else { return nil }
        if text.hasSuffix("+") { return min(5, max(1, number - 0.25)) }
        if text.hasSuffix("-") || text.hasSuffix("–") { return min(5, max(1, number + 0.25)) }
        return number
    }

    static func fromExam(_ exam: UntisModuleItem) -> UntisGrade? {
        guard let value = parseMark(exam.mark), !exam.subject.isEmpty else { return nil }
        return UntisGrade(subject: exam.subject.uppercased(), date: exam.date, grade: value, text: exam.name, examType: exam.examType)
    }

    /// Sammelt Objekte mit `mark` und `date` aus beliebigem JSON; das Fach kommt aus umgebenden `lesson`-Objekten.
    static func collect(_ data: Data) throws -> [UntisGrade] {
        let json = try JSONSerialization.jsonObject(with: data)
        var result: [UntisGrade] = []

        func text(_ value: Any?) -> String {
            if let value = value as? String { return value }
            if let value = value as? NSNumber { return value.stringValue }
            return ""
        }
        func subjectOf(_ raw: Any?) -> String {
            if let raw = raw as? String { return raw.split(separator: ",", omittingEmptySubsequences: false).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? "" }
            if let raw = raw as? [String: Any] {
                let name = [raw["name"], raw["shortName"], raw["subjects"]].compactMap { $0 }.first
                return subjectOf(text(name))
            }
            if let raw = raw as? [Any], let first = raw.first { return subjectOf(first) }
            return ""
        }
        func markValue(_ mark: Any?) -> Double? {
            if let number = mark as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() { return number.doubleValue }
            if let string = mark as? String { return Double(string.replacingOccurrences(of: ",", with: ".").filter { $0.isNumber || $0 == "." }) }
            if let map = mark as? [String: Any] {
                if let display = (map["markDisplayValue"] as? NSNumber)?.doubleValue, display > 0 { return display }
                if let name = Double(text(map["name"]).replacingOccurrences(of: ",", with: ".")) { return name }
                if let value = (map["markValue"] as? NSNumber)?.doubleValue, value > 0 { return value > 10 ? value / 100 : value }
            }
            return nil
        }
        func walk(_ node: Any, _ inherited: String) {
            if let list = node as? [Any] { list.forEach { walk($0, inherited) }; return }
            guard let map = node as? [String: Any] else { return }
            var subject = inherited
            if let lesson = map["lesson"] as? [String: Any] {
                let own = subjectOf(lesson["subjects"] ?? lesson["subject"])
                if !own.isEmpty { subject = own }
            }
            let own = subjectOf(map["subject"])
            if !own.isEmpty { subject = own }
            if map["mark"] != nil, let rawDate = map["date"] {
                let date: Int
                if let number = rawDate as? Int { date = number }
                else {
                    let digits = text(rawDate).replacingOccurrences(of: "-", with: "")
                    date = Int(String((digits + "00000000").prefix(8))) ?? 0
                }
                if let value = markValue(map["mark"]), value >= 1, value <= 5, !subject.isEmpty {
                    let type = map["examType"]
                    let typeName = (type as? [String: Any]).map { text($0["longname"] ?? $0["name"]) } ?? text(type)
                    result.append(UntisGrade(subject: subject.uppercased(), date: date, grade: value, text: text(map["text"]), examType: typeName))
                }
            }
            for value in map.values where value is [String: Any] || value is [Any] { walk(value, subject) }
        }
        walk(json, "")
        return result
    }
}

extension GradeCategory {
    /// Schätzt die Kategorie aus Art und Name einer Prüfung (wie `GradeCategory.infer`).
    static func infer(_ raw: String) -> GradeCategory {
        let t = raw.lowercased()
        if t.contains("schularbeit") || t.contains("klausur") || t.range(of: "\\bsa\\b", options: .regularExpression) != nil { return .schoolwork }
        if ["mündlich", "muendlich", "wiederholung", "oral"].contains(where: { t.contains($0) }) { return .oral }
        if t.contains("projekt") || t.contains("project") { return .project }
        if t.contains("hausübung") || t.contains("hü") || t.contains("homework") { return .homework }
        if t.contains("mitarbeit") || t.contains("participation") { return .participation }
        return .test
    }
}

extension GradeEntry {
    var hasResult: Bool { actualGrade != nil || actualPercent != nil }
}

/// Offene Frage zu einem Eintrag: Einschätzung nach der Prüfung, Ergebnis nach der Rückgabe.
struct GradePrompt: Identifiable, Equatable {
    enum Kind { case estimate, result }
    let entry: GradeEntry
    let kind: Kind
    var id: String { entry.id + (kind == .estimate ? ":e" : ":r") }
}

extension GradeBook {
    private func upserting(_ entry: GradeEntry) -> GradeBook {
        var next = self
        if let index = next.entries.firstIndex(where: { $0.id == entry.id }) { next.entries[index] = entry } else { next.entries.append(entry) }
        return next
    }

    private static func day(_ date: Date, _ calendar: Calendar) -> Int {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }

    /// Legt Einträge für beendete Prüfungen an, die noch nicht verfolgt werden (wie `GradeCalculator.syncExams`).
    func syncingExams(_ exams: [UntisModuleItem], now: Date, calendar: Calendar = .current, longNames: [String: String] = [:]) -> GradeBook {
        var next = self
        var tracked = Set(entries.compactMap(\.examId))
        for exam in exams {
            guard exam.rawID != 0, !tracked.contains(exam.rawID), !dismissedExamIds.contains(exam.rawID) else { continue }
            var parts = DateComponents()
            parts.year = exam.date / 10000; parts.month = exam.date / 100 % 100; parts.day = exam.date % 100
            parts.hour = exam.endTime / 100; parts.minute = exam.endTime % 100
            guard let end = calendar.date(from: parts), end <= now else { continue }
            let subject = exam.subject.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard !subject.isEmpty else { continue }
            var entry = GradeEntry()
            entry.id = "exam-\(exam.rawID)"
            entry.subject = subject
            entry.subjectLongName = longNames[subject] ?? ""
            entry.category = .infer("\(exam.examType) \(exam.name)")
            entry.title = exam.name.isEmpty ? exam.examType : exam.name
            entry.date = PlannerDates.string(end)
            entry.examId = exam.rawID
            entry.status = "awaitingEstimate"
            entry.source = "exam"
            next = next.upserting(entry)
            tracked.insert(exam.rawID)
        }
        return next
    }

    /// Trägt freigegebene Noten ein: gleiche Fach-und-Tag-Einträge ohne Ergebnis werden gefüllt, sonst entsteht ein neuer (wie `applyUntisGrades`).
    func applyingUntisGrades(_ grades: [UntisGrade], calendar: Calendar = .current, longNames: [String: String] = [:]) -> GradeBook {
        var next = self
        for grade in grades {
            let subject = grade.subject.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard !subject.isEmpty, grade.date != 0, grade.grade > 0 else { continue }
            let id = "wu-\(subject)-\(grade.date)-\(Self.stableHash(grade.text))"
            if let entry = next.entries.first(where: {
                $0.id == id || ($0.subject == subject && $0.status != "skipped"
                                && PlannerDates.date($0.date).map { Self.day($0, calendar) } == grade.date)
            }) {
                guard !entry.hasResult else { continue }
                var filled = entry
                filled.actualGrade = grade.grade
                filled.status = "done"
                next = next.upserting(filled)
                continue
            }
            var entry = GradeEntry()
            var parts = DateComponents()
            parts.year = grade.date / 10000; parts.month = grade.date / 100 % 100; parts.day = grade.date % 100
            entry.id = id
            entry.subject = subject
            entry.subjectLongName = longNames[subject] ?? ""
            entry.category = .infer("\(grade.examType) \(grade.text)")
            entry.title = grade.text.isEmpty ? grade.examType : grade.text
            entry.date = PlannerDates.string(calendar.date(from: parts) ?? Date())
            entry.actualGrade = grade.grade
            entry.status = "done"
            entry.source = "webuntis"
            next = next.upserting(entry)
        }
        return next
    }

    private static func stableHash(_ text: String) -> UInt32 {
        text.utf16.reduce(UInt32(5381)) { ($0 &* 33) &+ UInt32($1) }
    }

    /// Offene Fragen: Ergebnisfragen erst, wenn nach der Prüfung eine Stunde des Fachs stattfand (und nach der letzten Antwort „noch nicht zurück“).
    func prompts(lessons: [SchoolLesson], now: Date, calendar: Calendar = .current) -> [GradePrompt] {
        var result: [GradePrompt] = []
        for entry in entries {
            let date = PlannerDates.date(entry.date) ?? .distantPast
            if entry.status == "awaitingEstimate", date <= now { result.append(GradePrompt(entry: entry, kind: .estimate)); continue }
            guard entry.status == "awaitingResult" else { continue }
            let later = lessons.contains { lesson in
                guard lesson.code != "cancelled", lesson.subject.uppercased() == entry.subject else { return false }
                var parts = DateComponents()
                parts.year = lesson.date / 10000; parts.month = lesson.date / 100 % 100; parts.day = lesson.date % 100
                parts.hour = lesson.startTime / 100; parts.minute = lesson.startTime % 100
                guard let start = calendar.date(from: parts), start > date, start <= now else { return false }
                return entry.lastResultPromptDate.map { lesson.date > $0 } ?? true
            }
            if later { result.append(GradePrompt(entry: entry, kind: .result)) }
        }
        return result.sorted { (PlannerDates.date($0.entry.date) ?? .distantPast) < (PlannerDates.date($1.entry.date) ?? .distantPast) }
    }

    /// Zeitraum (yyyymmdd), dessen Stunden für Ergebnisfragen nötig sind: vom frühesten Eintrag, der auf sein Ergebnis wartet, bis heute.
    /// Nil, wenn nichts wartet. Höchstens ein Jahr zurück.
    func resultPromptRange(now: Date, calendar: Calendar = .current) -> (from: Int, through: Int)? {
        guard let first = entries.filter({ $0.status == "awaitingResult" }).compactMap({ PlannerDates.date($0.date) }).min() else { return nil }
        let floor = calendar.date(byAdding: .day, value: -365, to: now) ?? first
        func number(_ date: Date) -> Int {
            let c = calendar.dateComponents([.year, .month, .day], from: date)
            return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
        }
        return (number(max(first, floor)), number(now))
    }

    /// Entfernt einen Eintrag; bei Prüfungen merkt sich das Buch die Id, damit sie nicht wieder angelegt wird.
    func removing(ids: Set<String>) -> GradeBook {
        var next = self
        for entry in entries where ids.contains(entry.id) {
            if let exam = entry.examId, !next.dismissedExamIds.contains(exam) { next.dismissedExamIds.append(exam) }
        }
        next.entries.removeAll { ids.contains($0.id) }
        return next
    }
}

enum DayRange {
    /// Teilt einen Zeitraum (yyyymmdd, beide Grenzen eingeschlossen) in Abschnitte von höchstens `days` Tagen.
    static func chunks(from: Int, through: Int, days: Int = 35, calendar: Calendar = .current) -> [(from: Int, through: Int)] {
        func date(_ n: Int) -> Date? { calendar.date(from: DateComponents(year: n / 10000, month: n / 100 % 100, day: n % 100)) }
        func number(_ d: Date) -> Int {
            let c = calendar.dateComponents([.year, .month, .day], from: d)
            return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
        }
        guard days > 0, var start = date(from), let end = date(through), start <= end else { return [] }
        var result: [(Int, Int)] = []
        while start <= end {
            let last = min(calendar.date(byAdding: .day, value: days - 1, to: start) ?? end, end)
            result.append((number(start), number(last)))
            guard let next = calendar.date(byAdding: .day, value: 1, to: last) else { break }
            start = next
        }
        return result
    }
}
