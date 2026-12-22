import Foundation

enum UntisModule: String, CaseIterable, Identifiable {
    case exams, homeworks, absences
    var id: String { rawValue }
    func title(_ language: String) -> String {
        switch self {
        case .exams: return language == "en" ? "Exams" : "Prüfungen"
        case .homeworks: return language == "en" ? "Homework" : "Hausaufgaben"
        case .absences: return language == "en" ? "Absences" : "Abwesenheiten"
        }
    }
}

struct UntisModuleItem: Codable, Identifiable {
    let id: String
    let title: String
    let date: Int
    let details: [String]
    let subject: String
    let startTime: Int
    var completed = false
    var rawID = 0
    var endTime = 0
    var name = ""
    var examType = ""
    var mark = ""
}

enum UntisModuleParser {
    enum ParseError: Error { case invalidResponse }
    static func parse(_ data: Data, module: UntisModule) throws -> [UntisModuleItem] {
        let root = try JSONSerialization.jsonObject(with: data)
        let candidate = (root as? [String: Any])?["data"] ?? root
        let object = candidate as? [String: Any]
        let keys = [module.rawValue, "items", "rows"]
        let list = (candidate as? [[String: Any]]) ?? keys.compactMap { object?[$0] as? [[String: Any]] }.first
        guard let list else { throw ParseError.invalidResponse }
        func string(_ value: Any?) -> String {
            if let value = value as? String { return value }
            if let value = value as? NSNumber { return value.stringValue }
            if let value = value as? [String: Any] { return string(value["name"] ?? value["longName"] ?? value["longname"]) }
            return ""
        }
        func number(_ value: Any?) -> Int { Int(string(value)) ?? 0 }
        let lessons = (object?["lessons"] as? [[String: Any]] ?? []).reduce(into: [Int: String]()) { $0[number($1["id"])] = string($1["subject"]) }
        let teachers = (object?["teachers"] as? [[String: Any]] ?? []).reduce(into: [Int: String]()) { $0[number($1["id"])] = string($1) }
        let records = (object?["records"] as? [[String: Any]] ?? []).reduce(into: [Int: String]()) { $0[number($1["homeworkId"])] = teachers[number($1["teacherId"])] }
        return list.enumerated().map { index, item in
            let date: Int
            let title: String
            var details: [String]
            switch module {
            case .exams:
                date = number(item["date"] ?? item["examDate"])
                title = string(item["name"]).isEmpty ? string(item["subject"]) : string(item["name"])
                let grade = item["grade"] as? [String: Any]
                details = [string(item["subject"]), string(item["text"]), string(grade?["mark"] ?? grade?["name"] ?? grade?["markDisplayValue"] ?? item["grade"])]
            case .homeworks:
                date = number(item["dueDate"])
                let subject = string(item["subject"])
                title = subject.isEmpty ? (lessons[number(item["lessonId"])] ?? "") : subject
                details = [string(item["text"]), string(item["remark"]), string(item["teacher"]).isEmpty ? (records[number(item["id"])] ?? "") : string(item["teacher"])]
            case .absences:
                date = number(item["startDate"])
                title = string(item["reason"] ?? item["reasonName"])
                details = [string(item["text"]), string(item["excuseStatus"])]
            }
            return UntisModuleItem(id: "\(number(item["id"]))-\(index)", title: title, date: date,
                                   details: details.filter { !$0.isEmpty && $0 != title },
                                   subject: string(item["subject"]), startTime: number(item["startTime"]),
                                   completed: item["completed"] as? Bool ?? false, rawID: number(item["id"]),
                                   endTime: number(item["endTime"]), name: module == .exams ? string(item["name"]) : "",
                                   examType: module == .exams ? string(item["examType"]) : "",
                                   mark: module == .exams ? Self.examMark(item["grade"]) : "")
        }
    }

    static func nextWatchExam(_ items: [UntisModuleItem], from today: Int) -> WatchExam? {
        items.sorted { ($0.date, $0.startTime) < ($1.date, $1.startTime) }.lazy.compactMap { item -> WatchExam? in
            guard item.date >= today else { return nil }
            let date = String(format: "%04d-%02d-%02d", item.date / 10000, item.date / 100 % 100, item.date % 100)
            let subject = item.subject.isEmpty ? item.title : item.subject
            guard WatchDate.parse(date) != nil, !subject.isEmpty else { return nil }
            return WatchExam(date: date, sub: subject, title: item.title == subject ? nil : item.title)
        }.first
    }
}

extension UntisModuleParser {
    /// Angezeigte Note einer Prüfung (wie `UntisExam._examGrade`).
    static func examMark(_ raw: Any?) -> String {
        func text(_ value: Any?) -> String {
            if let value = value as? String { return value }
            if let value = value as? NSNumber { return value.stringValue }
            return ""
        }
        guard let map = raw as? [String: Any] else { return text(raw).trimmingCharacters(in: .whitespacesAndNewlines) }
        let value = (map["mark"] as? [String: Any]).map { $0["name"] } ?? (map["name"] ?? map["markDisplayValue"])
        return text(value).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Prüfungsliste: kommende zuerst (nächste oben), vergangene darunter (jüngste oben).
enum ExamList {
    static func split(_ items: [UntisModuleItem], today: Int) -> (upcoming: [UntisModuleItem], past: [UntisModuleItem]) {
        let sorted = items.sorted { ($0.date, $0.startTime, $0.id) < ($1.date, $1.startTime, $1.id) }
        return (sorted.filter { $0.date >= today }, sorted.filter { $0.date < today }.reversed())
    }

    /// „heute“, „morgen“, „in 5 Tagen“; `nil` für vergangene oder unlesbare Tage. Beide Werte sind yyyymmdd.
    static func countdown(_ date: Int, today: Int, language: String, calendar: Calendar = .current) -> String? {
        guard let start = AbsenceStats.dayDate(today, calendar), let end = AbsenceStats.dayDate(date, calendar),
              let days = calendar.dateComponents([.day], from: start, to: end).day, days >= 0 else { return nil }
        let en = language == "en"
        switch days {
        case 0: return en ? "today" : "heute"
        case 1: return en ? "tomorrow" : "morgen"
        default: return en ? "in \(days) days" : "in \(days) Tagen"
        }
    }
}
