import Foundation

/// Lehrstoff, Hausübungen, Notizen und Anhänge einer Stunde (`calendar-entry/detail`).
struct LessonExtra: Codable, Equatable, Sendable {
    var topic = ""
    var notes = ""
    var homework: [String] = []
    var files: [UntisMessageAttachment] = []

    var isEmpty: Bool { topic.isEmpty && notes.isEmpty && homework.isEmpty && files.isEmpty }

    static func parse(_ data: Data) throws -> LessonExtra {
        var root = try Loose.object(data)
        for key in ["calendarEntries", "entries", "items"] where root[key] is [Any] {
            guard let first = Loose.rows(root[key]).first else { return LessonExtra() }
            root = first
            break
        }
        func plain(_ value: Any?) -> String { (value as? [String: Any]).map { Loose.plain($0["text"] ?? $0["name"]) } ?? Loose.plain(value) }
        func files(_ value: Any?) -> [UntisMessageAttachment] {
            Loose.rows(value).map { row in
                let id = Loose.text(row["id"])
                return UntisMessageAttachment(id: Loose.int(row["id"]), name: Loose.text(row["name"] ?? row["fileName"]),
                                              url: Loose.text(row["url"] ?? row["downloadUrl"]), storageID: UntisFile.isID(id) ? id : nil)
            }.filter { !$0.name.isEmpty }
        }
        let tasks = Loose.rows(root["homeworks"])
        return LessonExtra(topic: [root["teachingContent"], root["lessonTopic"], root["topic"]].map(plain).first { !$0.isEmpty } ?? "",
                           notes: [root["notesAll"], root["lessonInfo"]].map(plain).first { !$0.isEmpty } ?? "",
                           homework: tasks.map { [plain($0["text"]), plain($0["remark"])].filter { !$0.isEmpty }.joined(separator: " – ") }.filter { !$0.isEmpty },
                           files: files(root["attachments"]) + tasks.flatMap { files($0["attachments"]) })
    }

    /// `yyyy-MM-ddTHH:mm:00` aus Tag (yyyymmdd) und Uhrzeit (hhmm).
    static func stamp(day: Int, time: Int) -> String {
        String(format: "%04d-%02d-%02dT%02d:%02d:00", day / 10000, day / 100 % 100, day % 100, time / 100, time % 100)
    }
}

struct OfficeHour: Codable, Equatable, Sendable {
    let teacher: String
    /// Wochentag oder Datum, wie die Schule es liefert.
    let when: String
    let start: String
    let end: String
    let room: String
    var email: String? = nil

    /// `955` und `2026-12-16T09:55` werden `09:55`.
    private static func clock(_ value: Any?) -> String {
        let text = Loose.text(value)
        if let at = text.firstIndex(of: "T") {
            let time = String(text[text.index(after: at)...].prefix(5))
            return time.range(of: #"^\d{2}:\d{2}$"#, options: .regularExpression) == nil ? "" : time
        }
        let number = Loose.int(value)
        return (1..<2400).contains(number) && number % 100 < 60 ? String(format: "%02d:%02d", number / 100, number % 100) : ""
    }

    /// Unbekannte Zeilen werden übersprungen.
    static func parse(_ data: Data) throws -> [OfficeHour] {
        try Loose.list(data, "hours", "officeHours", "rows").compactMap { row -> OfficeHour? in
            let teacher = Loose.name(row["teacherName"] ?? row["displayNameTeacher"])
            let from = row["startDateTime"] ?? row["startTime"], start = clock(from)
            guard !teacher.isEmpty, !start.isEmpty else { return nil }
            var when = Loose.text(row["dayName"])
            if when.isEmpty, let range = Loose.text(from).range(of: #"^\d{4}-\d{2}-\d{2}"#, options: .regularExpression) { when = String(Loose.text(from)[range]) }
            let email = Loose.text(row["email"])
            return OfficeHour(teacher: teacher, when: when, start: start, end: clock(row["endDateTime"] ?? row["endTime"]),
                              room: Loose.text(row["room"] ?? row["displayNameRooms"]), email: email.isEmpty ? nil : email)
        }
    }

    static func classes(_ data: Data) throws -> [UntisClass] {
        try Loose.list(data, "classes", "klassen").compactMap { row -> UntisClass? in
            let id = Loose.int(row["id"]), name = Loose.text(row["label"] ?? row["name"] ?? row["displayName"])
            return id > 0 && !name.isEmpty ? UntisClass(id: id, name: name) : nil
        }
    }
}

struct UntisClass: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    let name: String

    /// Die eigene Klasse: die häufigste in den eigenen Stunden, sofern die Schule sie anbietet.
    static func own(_ classes: [UntisClass], lessons: [SchoolLesson]) -> UntisClass? {
        var counts: [Int: Int] = [:]
        for id in lessons.flatMap({ $0.classes ?? [] }) { counts[id, default: 0] += 1 }
        return classes.filter { counts[$0.id] != nil }.max { (counts[$0.id] ?? 0, $1.id) < (counts[$1.id] ?? 0, $0.id) }
    }
}

/// Klassendienst, Befreiung oder Klassenbucheintrag. Das Format ist unbestätigt: Es zählt nur, was sicher erkannt wird.
struct SchoolRecord: Codable, Equatable, Sendable {
    let title: String
    /// yyyymmdd
    let from: Int
    let to: Int
    let text: String

    private static func day(_ value: Any?) -> Int {
        let number = Int(Loose.text(value).prefix(10).replacingOccurrences(of: "-", with: "")) ?? 0
        return (20_000_101...29_991_231).contains(number) ? number : 0
    }

    private static func label(_ values: Any?...) -> String { values.map { Loose.plain(Loose.name($0)) }.first { !$0.isEmpty } ?? "" }

    private static func record(from: Int, to: Int, title: String, text: String) -> SchoolRecord? {
        guard from > 0, !title.isEmpty || !text.isEmpty else { return nil }
        return SchoolRecord(title: title.isEmpty ? text : title, from: from, to: max(from, to), text: title.isEmpty ? "" : text)
    }

    /// Dienste und Befreiungen.
    static func dated(_ data: Data) throws -> [SchoolRecord] {
        try Loose.list(data, "classServices", "services", "exemptions", "rows", "items").compactMap { row -> SchoolRecord? in
            record(from: day(row["startDate"] ?? row["dateFrom"] ?? row["date"]), to: day(row["endDate"] ?? row["dateTo"]),
                   title: label(row["name"], row["serviceName"], row["studentName"], row["student"]),
                   text: label(row["text"], row["note"], row["reason"], row["reasonName"]))
        }.sorted { $0.from > $1.from }
    }

    /// Klassenbucheinträge aus `getClassregEvents` oder `classregevents`.
    static func register(_ data: Data) throws -> [SchoolRecord] {
        try Loose.list(data, "classRegEvents", "classregevents", "result", "events", "rows").compactMap { row -> SchoolRecord? in
            record(from: day(row["date"] ?? row["startDate"]), to: 0,
                   title: label(row["subject"], row["subjectname"], row["categoryName"], row["category"]), text: label(row["text"], row["reason"]))
        }.sorted { $0.from > $1.from }
    }
}
