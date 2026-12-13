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
}

struct SchoolCourse: Identifiable {
    let id: Int
    let title: String
}

struct SchoolCourseSection: Identifiable {
    let id: Int
    let name: String
    let activities: [SchoolCourseActivity]
}

struct SchoolCourseActivity: Identifiable {
    let id: Int
    let name: String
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
            return SchoolLesson(id: id, date: date, startTime: start, endTime: end,
                                subject: name("su"), room: name("ro"), teacher: name("te"), code: row["code"] as? String)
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
            let activities = try modules.map { module in
                guard let id = module["id"] as? Int, let name = module["name"] as? String else { throw ParseError.invalidResponse }
                return SchoolCourseActivity(id: id, name: name)
            }
            return SchoolCourseSection(id: id, name: name, activities: activities)
        }
    }
}
