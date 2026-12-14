import Foundation

struct EduvidualOnlineTextStatus: Equatable {
    enum ParseError: Error { case invalidResponse }

    static let saveFunction = "mod_assign_save_submission"
    static let submitFunction = "mod_assign_submit_for_grading"

    let state: String
    let html: String
    let canEdit: Bool
    let canSubmit: Bool
    let textEnabled: Bool
    let draftsEnabled: Bool
    let statementRequired: Bool
    let statementHTML: String?
    let statementText: String?
    private let attempt: Int?
    private let submissionID: Int?
    private let modified: Int?
    private let connectionGeneration: Int

    // Only edit existing source that can be round-tripped without dropping formatting.
    var editableText: String? {
        let normalized = html.replacingOccurrences(of: "<br\\s*/?>", with: "<br>", options: [.regularExpression, .caseInsensitive])
        let plain = normalized
            .replacingOccurrences(of: "<br>", with: "\n")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
        return Self.encode(plain) == normalized ? plain : nil
    }

    static func parse(assignmentData: Data, statusData: Data, courseID: Int, assignmentID: Int, functions: Set<String>, connectionGeneration: Int = 0) throws -> Self {
        guard let assignments = try JSONSerialization.jsonObject(with: assignmentData) as? [String: Any],
              let courses = assignments["courses"] as? [[String: Any]],
              let course = courses.first(where: { integer($0["id"]) == courseID }),
              let rows = course["assignments"] as? [[String: Any]],
              let assignment = rows.first(where: { integer($0["id"]) == assignmentID }),
              let configs = assignment["configs"] as? [[String: Any]],
              let drafts = boolean(assignment["submissiondrafts"]),
              let statement = boolean(assignment["requiresubmissionstatement"]),
              let status = try JSONSerialization.jsonObject(with: statusData) as? [String: Any],
              let last = status["lastattempt"] as? [String: Any],
              let canEdit = boolean(last["canedit"]), let canSubmit = boolean(last["cansubmit"]) else {
            throw ParseError.invalidResponse
        }
        let textEnabled = configs.contains {
            ($0["subtype"] as? String) == "assignsubmission" && ($0["plugin"] as? String) == "onlinetext"
                && ($0["name"] as? String) == "enabled" && boolean($0["value"]) == true
        }
        let submission = (last["teamsubmission"] as? [String: Any]) ?? (last["submission"] as? [String: Any])
        let state = submission?["status"] as? String ?? (submission == nil ? "new" : "")
        let plugins = submission?["plugins"] as? [[String: Any]] ?? []
        let editor = plugins.first { $0["type"] as? String == "onlinetext" }
        let fields = editor?["editorfields"] as? [[String: Any]] ?? []
        let html = fields.first { $0["name"] as? String == "onlinetext" }?["text"] as? String
        let readableDraft = html != nil || ["new", "reopened"].contains(state) && editor == nil
        let editAllowed = drafts && textEnabled && canEdit && readableDraft
            && ["new", "reopened", "draft"].contains(state) && functions.contains(saveFunction)
        let statementHTML = (assignment["submissionstatement"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let statementText = statementHTML.map(plainStatement)
        let submitAllowed = drafts && textEnabled && canSubmit && state == "draft"
            && (!statement || statementText?.isEmpty == false)
            && html?.isEmpty == false && functions.contains(submitFunction)
        return Self(state: state, html: html ?? "", canEdit: editAllowed, canSubmit: submitAllowed,
                    textEnabled: textEnabled, draftsEnabled: drafts, statementRequired: statement, statementHTML: statementHTML,
                    statementText: statementText,
                    attempt: integer(submission?["attemptnumber"]), submissionID: integer(submission?["id"]),
                    modified: integer(submission?["timemodified"]), connectionGeneration: connectionGeneration)
    }

    private static func plainStatement(_ html: String) -> String {
        html.replacingOccurrences(of: "<br\\s*/?>|</(?:p|li|div)>", with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func functions(in data: Data) throws -> Set<String> {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ParseError.invalidResponse }
        let info = root["site_info"] as? [String: Any] ?? root
        return Set((info["functions"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String })
    }

    private static func integer(_ value: Any?) -> Int? {
        if let n = value as? NSNumber { return Int(n.stringValue) }
        if let s = value as? String { return Int(s) }
        return nil
    }

    private static func boolean(_ value: Any?) -> Bool? {
        switch integer(value) {
        case 0: return false
        case 1: return true
        default: return nil
        }
    }

    static func encode(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\n", with: "<br>")
    }

    static func saveFields(assignmentID: Int, html: String) -> [String: String] {
        ["assignmentid": String(assignmentID), "plugindata[onlinetext_editor][text]": html,
         "plugindata[onlinetext_editor][format]": "1", "plugindata[onlinetext_editor][itemid]": "0"]
    }

    static func submitFields(assignmentID: Int, acceptStatement: Bool) -> [String: String] {
        ["assignmentid": String(assignmentID), "acceptsubmissionstatement": acceptStatement ? "1" : "0"]
    }

    static func validateWrite(_ data: Data) throws {
        let root = try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)
        if root is NSNull { return }
        if let warnings = root as? [Any], warnings.isEmpty { return }
        if let object = root as? [String: Any], let warnings = object["warnings"] as? [Any], warnings.isEmpty { return }
        throw ParseError.invalidResponse
    }

    func confirmsSubmission(of expected: Self) -> Bool {
        state == "submitted" && attempt == expected.attempt && submissionID == expected.submissionID && html == expected.html
    }
}
