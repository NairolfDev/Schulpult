import Foundation

/// Termin aus dem Eduvidual-Kalender.
struct EduvidualEvent: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    let title: String
    let course: String
    let at: Date
    let place: String

    static func parse(_ data: Data) throws -> [EduvidualEvent] {
        try Loose.moodle(data, "events").compactMap { row -> EduvidualEvent? in
            let title = Loose.plain(row["name"])
            guard let at = Loose.time(row["timestart"]) ?? Loose.time(row["timesort"]), !title.isEmpty else { return nil }
            return EduvidualEvent(id: Loose.int(row["id"]), title: title, course: Loose.plain((row["course"] as? [String: Any])?["fullname"]), at: at,
                                  place: Loose.plain(row["location"]))
        }.sorted { ($0.at, $0.id) < ($1.at, $1.id) }
    }
}

struct EduvidualCourseGrade: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    let grade: String

    /// Kurse ohne Note fehlen.
    static func parse(_ data: Data) throws -> [EduvidualCourseGrade] {
        try Loose.moodle(data, "grades").compactMap { row -> EduvidualCourseGrade? in
            let id = Loose.int(row["courseid"]), grade = Loose.plain(row["grade"])
            return id > 0 && !grade.isEmpty && grade != "-" ? EduvidualCourseGrade(id: id, grade: grade) : nil
        }
    }
}

struct EduvidualConversation: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    let name: String
    let unread: Int
    let last: String
    let at: Date?

    static func parse(_ data: Data, me: Int) throws -> [EduvidualConversation] {
        try Loose.moodle(data, "conversations").compactMap { row -> EduvidualConversation? in
            let id = Loose.int(row["id"]), last = Loose.rows(row["messages"]).first
            guard id > 0 else { return nil }
            let own = Loose.plain(row["name"])
            let members = Loose.rows(row["members"]).filter { Loose.int($0["id"]) != me }.map { Loose.text($0["fullname"]) }.filter { !$0.isEmpty }
            return EduvidualConversation(id: id, name: own.isEmpty ? members.joined(separator: ", ") : own, unread: max(0, Loose.int(row["unreadcount"])),
                                         last: Loose.plain(last?["text"]), at: Loose.time(last?["timecreated"]))
        }.sorted { ($0.at ?? .distantPast, $0.id) > ($1.at ?? .distantPast, $1.id) }
    }
}

struct EduvidualDirectMessage: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    let mine: Bool
    let sender: String
    let text: String
    let at: Date?

    static func parse(_ data: Data, me: Int) throws -> [EduvidualDirectMessage] {
        let names = Dictionary(Loose.rows(try Loose.moodle(data)["members"]).map { (Loose.int($0["id"]), Loose.text($0["fullname"])) },
                               uniquingKeysWith: { first, _ in first })
        return try Loose.moodle(data, "messages").map { row -> EduvidualDirectMessage in
            let from = Loose.int(row["useridfrom"])
            return EduvidualDirectMessage(id: Loose.int(row["id"]), mine: from == me, sender: from == me ? "" : names[from] ?? "",
                                          text: Loose.plain(row["text"]), at: Loose.time(row["timecreated"]))
        }.sorted { ($0.at ?? .distantPast, $0.id) < ($1.at ?? .distantPast, $1.id) }
    }

    static func sendFields(conversation: Int, text: String) -> [String: String] {
        ["conversationid": String(conversation), "messages[0][text]": EduvidualOnlineTextStatus.encode(text), "messages[0][textformat]": "1"]
    }

    /// Kennung der gesendeten Nachricht; alles andere ist kein bestätigtes Senden.
    static func confirmed(_ data: Data) throws -> Int {
        guard let rows = try JSONSerialization.jsonObject(with: data) as? [Any], let id = Loose.rows(rows).first.map({ Loose.int($0["id"]) }), id > 0 else {
            throw Loose.ParseError.invalidResponse
        }
        return id
    }

    /// Ob der Text nach einem Netzfehler doch angekommen ist.
    static func contains(_ messages: [EduvidualDirectMessage], text: String, since: Date) -> Bool {
        func bare(_ value: String) -> String { value.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ") }
        return messages.contains { $0.mine && bare($0.text) == bare(text) && ($0.at ?? .distantPast) >= since }
    }
}
