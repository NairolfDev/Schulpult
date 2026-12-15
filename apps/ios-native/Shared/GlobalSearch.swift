import Foundation

/// Gruppen der globalen Suche in Anzeigereihenfolge (lib/core/services/search_index.dart, soweit Daten auf dem Gerät liegen).
enum SearchKind: Int, CaseIterable {
    case todo, exam, homework, course, subject, note, grade, message, material
    func title(_ language: String) -> String {
        let de = ["Aufgaben", "Prüfungen", "Hausaufgaben", "Kurse", "Fächer", "Notizen", "Noten", "Nachrichten", "Materialien"]
        let en = ["Tasks", "Exams", "Homework", "Courses", "Subjects", "Notes", "Grades", "Messages", "Materials"]
        return (language == "en" ? en : de)[rawValue]
    }
}

struct SearchHit: Identifiable, Equatable {
    let kind: SearchKind
    let title: String
    let subtitle: String
    let score: Int
    let id: String
    /// Treffer im WebUntis-Posteingang (sonst Eduvidual); bestimmt, welcher Reiter sich öffnet.
    var isUntisMessage: Bool { id.hasPrefix("\(kind.rawValue):untis-") }
}

/// Materialdatei eines Kurses für die Suche (aus dem Offline-Stand der Kursinhalte).
struct SearchMaterial: Equatable {
    let course: String
    let activity: String
    let file: SchoolCourseFile
}

struct SearchSources {
    var todos: [PlannerTask] = []
    var exams: [UntisModuleItem] = []
    var homeworks: [UntisModuleItem] = []
    var courses: [SchoolCourse] = []
    var lessons: [SchoolLesson] = []
    var notes: [String: String] = [:]
    var grades: [GradeEntry] = []
    var messages: [MoodleNotification] = []
    var materials: [SearchMaterial] = []
    /// Posteingang von WebUntis (Betreff, Absender, Text); erscheint in der Gruppe „Nachrichten“ neben denen von Eduvidual.
    var untisMessages: [UntisMessage] = []
}

enum SearchIndex {
    /// Kleinbuchstaben ohne Umlaute und Akzente („ß“ wird zu „ss“).
    static func normalize(_ text: String) -> String {
        text.replacingOccurrences(of: "ß", with: "ss").folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
    }

    /// Wertung der Felder (wichtigstes zuerst); 0 = kein Treffer. Jedes Suchwort muss ein Feld treffen.
    static func score(_ query: String, _ fields: [String]) -> Int {
        let words = normalize(query).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return 0 }
        let normalized = fields.map(normalize)
        var total = 0
        for word in words {
            var best = 0
            for (index, field) in normalized.enumerated() where !field.isEmpty {
                let weight = index == 0 ? 3 : (index == 1 ? 2 : 1)
                let value: Int
                if field == word { value = 100 }
                else if field.hasPrefix(word) { value = 60 }
                else if field.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: { $0.hasPrefix(word) }) { value = 40 }
                else if word.count >= 2, field.contains(word) { value = 20 }
                else { value = 0 }
                best = max(best, value * weight)
            }
            if best == 0 { return 0 }
            total += best
        }
        return total
    }

    static func search(_ query: String, _ sources: SearchSources, today: Int, perKind: Int = 6) -> [SearchHit] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        var hits: [SearchHit] = []
        func add(_ kind: SearchKind, _ id: String, title: String, subtitle: String = "", fields: [String], bonus: Int = 0) {
            let value = score(query, fields)
            if value > 0 { hits.append(SearchHit(kind: kind, title: title, subtitle: subtitle, score: value + bonus, id: kind.rawValue.description + ":" + id)) }
        }
        for task in sources.todos {
            add(.todo, task.id, title: task.title, subtitle: task.subject ?? "", fields: [task.title, task.subject ?? "", task.note ?? ""], bonus: task.done ? 0 : 5)
        }
        for exam in sources.exams {
            add(.exam, exam.id, title: exam.title.isEmpty ? exam.subject : exam.title, subtitle: exam.subject, fields: [exam.title, exam.subject] + exam.details, bonus: exam.date >= today ? 10 : 0)
        }
        for work in sources.homeworks {
            add(.homework, work.id, title: work.details.first ?? work.title, subtitle: work.subject.isEmpty ? work.title : work.subject,
                fields: [work.details.first ?? "", work.title, work.subject] + Array(work.details.dropFirst()), bonus: work.date >= today ? 5 : 0)
        }
        for course in sources.courses { add(.course, String(course.id), title: course.title, fields: [course.title]) }
        for subject in Set(sources.lessons.map(\.subject)).subtracting([""]) { add(.subject, subject, title: subject, fields: [subject]) }
        for (key, text) in sources.notes {
            let parts = key.split(separator: ":", omittingEmptySubsequences: false)
            let subject = parts.count == 4 && parts[0] == "L" ? String(parts[2]) : (key.hasPrefix("S:") ? String(key.dropFirst(2)) : "")
            add(.note, key, title: text.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? text, subtitle: subject, fields: [text, subject])
        }
        for grade in sources.grades {
            add(.grade, grade.id, title: [grade.subject, grade.title].filter { !$0.isEmpty }.joined(separator: " · "),
                subtitle: grade.category.rawValue, fields: [grade.title, grade.subject, grade.subjectLongName])
        }
        for message in sources.messages {
            add(.message, String(message.id), title: message.subject.isEmpty ? message.text : message.subject, subtitle: message.subject.isEmpty ? "" : message.text,
                fields: [message.subject, message.text], bonus: message.read ? 0 : 5)
        }
        for message in sources.untisMessages {
            let body = UntisMessages.plainText(message.body)
            add(.message, "untis-\(message.id)", title: message.subject.isEmpty ? body : message.subject, subtitle: message.sender,
                fields: [message.subject, message.sender, body], bonus: message.isRead ? 0 : 5)
        }
        for material in sources.materials {
            add(.material, material.file.url, title: material.file.name, subtitle: [material.course, material.activity].filter { !$0.isEmpty }.joined(separator: " · "),
                fields: [material.file.name, material.activity, material.course])
        }
        var perGroup: [SearchKind: Int] = [:]
        return hits.sorted { ($0.score, $1.id) > ($1.score, $0.id) }.filter { hit in
            let count = perGroup[hit.kind, default: 0]
            guard count < perKind else { return false }
            perGroup[hit.kind] = count + 1
            return true
        }
    }

    /// Gruppen nach bestem Treffer, bei Gleichstand nach Reihenfolge der Arten.
    static func grouped(_ hits: [SearchHit]) -> [(SearchKind, [SearchHit])] {
        Dictionary(grouping: hits, by: \.kind).map { ($0.key, $0.value) }
            .sorted { ($0.1[0].score, $1.0.rawValue) > ($1.1[0].score, $0.0.rawValue) }
    }
}
