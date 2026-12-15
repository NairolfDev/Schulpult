import CoreFoundation
import Foundation

enum EduvidualForumWrite: String, Identifiable {
    case topic, reply

    var id: String { rawValue }
    var function: String {
        switch self {
        case .topic: return "mod_forum_add_discussion"
        case .reply: return "mod_forum_add_discussion_post"
        }
    }

    private var targetKey: String { self == .topic ? "forumid" : "postid" }
    private var resultKey: String { self == .topic ? "discussionid" : "postid" }

    struct Permission {
        let generation: Int
        let targets: Set<Int>
    }

    enum Failure: Error {
        case input, permission, resultUnknown
    }

    func targets(in data: Data) throws -> Set<Int> {
        let data = try JSONSerialization.jsonObject(with: data)
        let rows: [[String: Any]]
        switch self {
        case .topic:
            guard let forums = data as? [[String: Any]] else { throw Failure.permission }
            rows = forums.filter { Self.isTrue($0["cancreatediscussions"]) }
        case .reply:
            guard let root = data as? [String: Any], let posts = root["posts"] as? [[String: Any]] else {
                throw Failure.permission
            }
            rows = posts.filter {
                !Self.isTrue($0["isdeleted"]) && Self.isTrue(($0["capabilities"] as? [String: Any])?["reply"])
            }
        }
        return Set(rows.compactMap { Self.positiveID($0["id"]) })
    }

    func fields(targetID: Int, subject: String, text: String) throws -> [String: String] {
        let cleanSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard targetID > 0, !cleanSubject.isEmpty, cleanSubject.utf16.count <= 255,
              !cleanText.isEmpty, text.utf16.count <= 12000 else { throw Failure.input }
        return [targetKey: String(targetID), "subject": cleanSubject, "message": EduvidualOnlineTextStatus.encode(cleanText)]
    }

    func confirmedID(in data: Data) throws -> Int {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["exception"] == nil, root["errorcode"] == nil, root["error"] == nil,
              let warnings = root["warnings"] as? [Any], warnings.isEmpty,
              let id = Self.positiveID(root[resultKey]) else { throw Failure.resultUnknown }
        return id
    }

    private static func isTrue(_ value: Any?) -> Bool {
        guard let value = value as? NSNumber, CFGetTypeID(value) == CFBooleanGetTypeID() else { return false }
        return value.boolValue
    }

    private static func positiveID(_ value: Any?) -> Int? {
        let id: Int?
        if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
            id = Int(number.stringValue)
        } else if let string = value as? String {
            id = Int(string)
        } else {
            id = nil
        }
        return id.flatMap { $0 > 0 ? $0 : nil }
    }
}
