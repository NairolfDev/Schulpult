import Foundation

struct SchoolLogin: Codable {
    let server, school, username, password: String
    var secret: String? = nil
}

struct SchoolLesson: Codable, Identifiable {
    let id: Int
    let date: Int
    let startTime: Int
    let endTime: Int
    let subject: String
    let room: String
    let teacher: String
    let code: String?
    /// Langname der Lehrkraft (WebUntis longname) für „Lange Lehrernamen“. Optional, damit ältere Zwischenspeicher lesbar bleiben.
    var teacherLong: String? = nil
    /// Klassen der Stunde (WebUntis-Kennungen).
    var classes: [Int]? = nil
}

struct SchoolCourse: Codable, Identifiable {
    let id: Int
    let title: String
}

struct SchoolCourseSection: Codable, Identifiable {
    let id: Int
    let name: String
    var activities: [SchoolCourseActivity]
    // Optional, damit ältere Zwischenspeicher lesbar bleiben.
    /// Einleitung des Abschnitts als HTML.
    var summary: String? = nil
    /// Warum der ganze Abschnitt gesperrt ist.
    var hint: String? = nil
}

struct SchoolCourseFile: Codable, Identifiable, Equatable, Sendable {
    let name: String
    let size: Int
    let url: String
    /// Unterordner in einem Ordner-Kurselement, z. B. `/Arbeitsblätter/`.
    var path: String? = nil
    /// Letzte Änderung auf dem Server (`timemodified`, Sekunden seit 1970).
    var modified: Int? = nil
    var id: String { url }
}

struct SchoolCourseActivity: Codable, Identifiable {
    let id: Int
    let name: String
    /// Moodle-Abschlussverfolgung: 0 keine, 1 manuell, 2 automatisch. Optional, damit ältere Zwischenspeicher lesbar bleiben.
    var tracking: Int? = nil
    /// Moodle-Abschlussstatus: 0 offen, 1 erledigt, 2 bestanden, 3 nicht bestanden.
    var state: Int? = nil
    var files: [SchoolCourseFile]? = nil
    /// Moodle-Modulname: `resource`, `folder`, `url`, `assign`, …
    var module: String? = nil
    /// Seite der Aktivität auf Eduvidual (für den Browser, nie mit Token).
    var pageURL: String? = nil
    /// Ziel einer `url`-Aktivität.
    var link: String? = nil
    /// Nummer der Aktivität selbst (`id` ist das Kursmodul).
    var instance: Int? = nil
    /// `false`: angekündigt, aber für dich gesperrt.
    var visible: Bool? = nil
    var hint: String? = nil
    /// Beschreibung als HTML, bei Textfeldern der ganze Inhalt.
    var text: String? = nil
    /// Kapitel eines Buchs in Lesereihenfolge.
    var chapters: [CourseChapter]? = nil
}

struct CourseChapter: Codable, Equatable, Sendable {
    let title: String
    let file: SchoolCourseFile
}

enum SchoolModels {
    enum ParseError: Error { case invalidResponse }

    static func lessons(from data: Data) throws -> [SchoolLesson] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ParseError.invalidResponse }
        let envelope = root["timetable_response"] as? [String: Any] ?? root
        guard envelope["error"] == nil, let rows = envelope["result"] as? [[String: Any]] else { throw ParseError.invalidResponse }
        return try rows.map { row in
            guard let id = row["id"] as? Int, let date = row["date"] as? Int,
                  let start = row["startTime"] as? Int, let end = row["endTime"] as? Int else { throw ParseError.invalidResponse }
            func name(_ key: String) -> String { (row[key] as? [[String: Any]])?.first?["name"] as? String ?? "" }
            let teacherLong = ((row["te"] as? [[String: Any]])?.first?["longname"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            let classes = Loose.rows(row["kl"]).map { Loose.int($0["id"]) }.filter { $0 > 0 }
            return SchoolLesson(id: id, date: date, startTime: start, endTime: end,
                                subject: name("su"), room: name("ro"), teacher: name("te"), code: row["code"] as? String, teacherLong: teacherLong,
                                classes: classes.isEmpty ? nil : classes)
        }.sorted { ($0.date, $0.startTime) < ($1.date, $1.startTime) }
    }

    static func courses(from data: Data) throws -> [SchoolCourse] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ParseError.invalidResponse }
        let envelope = root["courses_page"] as? [String: Any] ?? root
        guard envelope["exception"] == nil, envelope["errorcode"] == nil,
              let rows = envelope["courses"] as? [[String: Any]] else { throw ParseError.invalidResponse }
        return try rows.map { row in
            guard let id = row["id"] as? Int, let title = row["fullname"] as? String else { throw ParseError.invalidResponse }
            return SchoolCourse(id: id, title: title)
        }
    }

    static func courseContents(from data: Data) throws -> [SchoolCourseSection] {
        guard let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { throw ParseError.invalidResponse }
        return try rows.map { row in
            guard let id = row["id"] as? Int, let name = row["name"] as? String,
                  let modules = row["modules"] as? [[String: Any]] else { throw ParseError.invalidResponse }
            let activities = try modules.map { module -> SchoolCourseActivity in
                guard let id = module["id"] as? Int, let name = module["name"] as? String else { throw ParseError.invalidResponse }
                let data = module["completiondata"] as? [String: Any]
                let files = (module["contents"] as? [[String: Any]] ?? []).compactMap { file -> SchoolCourseFile? in
                    guard (file["type"] as? String) == "file", let name = file["filename"] as? String, !name.isEmpty,
                          let url = file["fileurl"] as? String else { return nil }
                    let path = (file["filepath"] as? String).flatMap { $0.isEmpty || $0 == "/" ? nil : $0 }
                    return SchoolCourseFile(name: name, size: (file["filesize"] as? Int) ?? 0, url: url, path: path, modified: file["timemodified"] as? Int)
                }
                let hint = Loose.plain(module["availabilityinfo"]), text = Loose.text(module["description"])
                let chapters = module["modname"] as? String == "book" ? CourseModels.chapters(module["contents"], files: files) : []
                let link = (module["contents"] as? [[String: Any]] ?? []).first { ($0["type"] as? String) == "url" }?["fileurl"] as? String
                return SchoolCourseActivity(id: id, name: name, tracking: module["completion"] as? Int, state: data?["state"] as? Int,
                                            files: files.isEmpty ? nil : files, module: module["modname"] as? String,
                                            pageURL: module["url"] as? String, link: link, instance: module["instance"] as? Int,
                                            visible: Loose.bool(module["uservisible"]), hint: hint.isEmpty ? nil : hint,
                                            text: text.isEmpty ? nil : text, chapters: chapters.isEmpty ? nil : chapters)
            }
            let summary = Loose.text(row["summary"]), hint = Loose.plain(row["availabilityinfo"])
            return SchoolCourseSection(id: id, name: name, activities: activities, summary: summary.isEmpty ? nil : summary,
                                       hint: Loose.bool(row["uservisible"]) == false ? hint : nil)
        }
    }
}

struct MoodleItem: Codable, Identifiable {
    let id: Int
    let title: String
    let detail: String
    let kind: String
    var link: String? = nil
}

struct MoodleSubmission: Codable {
    let state: String
    let grade: String?
}

enum MoodleModels {
    enum ParseError: Error { case invalidResponse }
    private static func root(_ data: Data) throws -> [String: Any] {
        guard let value = try JSONSerialization.jsonObject(with: data) as? [String: Any], value["exception"] == nil, value["errorcode"] == nil else { throw ParseError.invalidResponse }
        return value
    }
    static func assignments(_ data: Data) throws -> [MoodleItem] {
        let envelope = try root(data)
        let value = envelope["assignments"] as? [String: Any] ?? envelope
        guard let courses = value["courses"] as? [[String: Any]] else { throw ParseError.invalidResponse }
        return courses.flatMap { course in
            (course["assignments"] as? [[String: Any]] ?? []).compactMap { row in
                guard let id = row["id"] as? Int, let name = row["name"] as? String else { return nil }
                let due = row["duedate"] as? Double ?? 0
                return MoodleItem(id: id, title: name, detail: due > 0 ? Date(timeIntervalSince1970: due).formatted(date: .abbreviated, time: .shortened) : "", kind: "assignment")
            }
        }
    }
    static func submission(_ data: Data) throws -> MoodleSubmission {
        let value = try root(data)
        let last = value["lastattempt"] as? [String: Any] ?? [:]
        let sub = last["submission"] as? [String: Any] ?? last["teamsubmission"] as? [String: Any] ?? [:]
        let feedback = value["feedback"] as? [String: Any] ?? [:]
        return MoodleSubmission(state: sub["status"] as? String ?? "open", grade: feedback["gradefordisplay"] as? String)
    }
    static func items(_ data: Data, key: String, kind: String, idKey: String = "id", titleKey: String = "name") throws -> [MoodleItem] {
        let value = try root(data)
        guard let rows = value[key] as? [[String: Any]] else { throw ParseError.invalidResponse }
        return rows.compactMap { row in
            guard let id = row[idKey] as? Int else { return nil }
            // Tests laufen im Browser: Link zur Startseite der Aktivität, nur für Tests.
            let link = kind == "quiz" ? (row["coursemodule"] as? Int).map { "https://www.eduvidual.at/mod/quiz/view.php?id=\($0)" } : nil
            return MoodleItem(id: id, title: row[titleKey] as? String ?? "", detail: row["userfullname"] as? String ?? row["state"] as? String ?? "", kind: kind, link: link)
        }
    }
    static func posts(_ data: Data) throws -> [MoodleItem] {
        let value = try root(data)
        guard let rows = value["posts"] as? [[String: Any]] else { throw ParseError.invalidResponse }
        return rows.filter { ($0["isdeleted"] as? Bool) != true }.compactMap { row in
            guard let id = row["id"] as? Int else { return nil }
            let author = (row["author"] as? [String: Any])?["fullname"] as? String ?? ""
            let message = (row["message"] as? String ?? "").replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            return MoodleItem(id: id, title: row["subject"] as? String ?? "", detail: [author, message].filter { !$0.isEmpty }.joined(separator: "\n"), kind: "post")
        }
    }

    static func forums(_ data: Data) throws -> [MoodleItem] {
        guard let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { throw ParseError.invalidResponse }
        return rows.compactMap { row in
            guard let id = row["id"] as? Int, let name = row["name"] as? String else { return nil }
            return MoodleItem(id: id, title: name, detail: "", kind: "forum")
        }
    }
}

struct MoodleGrade: Codable, Identifiable {
    let id: Int
    let name: String
    let grade: String
    let range: String
    let percent: String
    let feedback: String
}

struct MoodleNotification: Codable, Identifiable {
    let id: Int
    let subject: String
    let text: String
    let created: Date?
    var read: Bool
}

extension MoodleModels {
    static func siteUserID(_ data: Data) throws -> Int {
        let envelope = try root(data)
        let info = envelope["site_info"] as? [String: Any] ?? envelope
        guard info["exception"] == nil, info["errorcode"] == nil,
              let id = info["userid"] as? Int, id > 0 else { throw ParseError.invalidResponse }
        return id
    }

    static func grades(_ data: Data) throws -> [MoodleGrade] {
        let value = try root(data)
        guard let users = value["usergrades"] as? [[String: Any]] else { throw ParseError.invalidResponse }
        guard let user = users.first else { return [] }
        guard let rows = user["gradeitems"] as? [[String: Any]] else { throw ParseError.invalidResponse }
        return rows.enumerated().map { index, row in
            MoodleGrade(id: index, name: row["itemname"] as? String ?? "", grade: row["gradeformatted"] as? String ?? "", range: row["rangeformatted"] as? String ?? "", percent: row["percentageformatted"] as? String ?? "", feedback: row["feedback"] as? String ?? "")
        }
    }

    static func notifications(_ data: Data) throws -> [MoodleNotification] {
        let envelope = try root(data)
        let value = (envelope["notifications"] as? [String: Any])?["response"] as? [String: Any] ?? envelope
        guard let rows = value["notifications"] as? [[String: Any]] else { throw ParseError.invalidResponse }
        return try rows.map { row in
            guard let id = row["id"] as? Int, id > 0 else { throw ParseError.invalidResponse }
            let short = row["smallmessage"] as? String ?? ""
            let timestamp = row["timecreated"] as? Double ?? 0
            return MoodleNotification(id: id, subject: row["subject"] as? String ?? "", text: short.isEmpty ? (row["fullmessage"] as? String ?? "") : short, created: timestamp > 0 ? Date(timeIntervalSince1970: timestamp) : nil, read: row["read"] as? Bool ?? false)
        }
    }

    static func validateMarkedRead(_ data: Data, id: Int) throws {
        let value = try root(data)
        guard value["notificationid"] as? Int == id, (value["warnings"] as? [[String: Any]] ?? []).isEmpty else { throw ParseError.invalidResponse }
    }
}
