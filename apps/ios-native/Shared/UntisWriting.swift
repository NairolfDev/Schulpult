import Foundation

/// Was die Schule beim Schreiben von Nachrichten erlaubt (`v1/messages/permissions`).
struct UntisMessagePermissions: Codable, Equatable, Sendable {
    let canWrite: Bool
    let showSent: Bool
    let showDrafts: Bool
    /// Bytes; 0: keine Anhänge.
    let maxFileSize: Int
    let maxFileCount: Int

    static func parse(_ data: Data) throws -> Self {
        let row = try Loose.object(data)
        return .init(canWrite: !(row["recipientOptions"] as? [Any] ?? []).isEmpty, showSent: Loose.bool(row["showSentTab"]) == true,
                     showDrafts: Loose.bool(row["showDraftsTab"]) == true, maxFileSize: max(0, Loose.int(row["maxFileSize"])),
                     maxFileCount: max(0, Loose.int(row["maxFileCount"])))
    }

    enum FileProblem: Equatable, Sendable { case tooMany, tooLarge, invalid }

    /// Prüft alle Anhänge vor dem Senden.
    func problem(with files: [UntisFile]) -> FileProblem? {
        if files.count > maxFileCount { return .tooMany }
        if files.contains(where: { $0.data.count > maxFileSize }) { return .tooLarge }
        return files.allSatisfy { !$0.data.isEmpty && EduvidualFileStatus.validName($0.name) } ? nil : .invalid
    }
}

struct UntisRecipient: Codable, Equatable, Hashable, Identifiable, Sendable {
    let type: String
    let userId: Int
    let name: String
    let detail: String
    var id: Int { userId }

    static func parse(_ data: Data) throws -> [UntisRecipient] {
        var seen = Set<Int>()
        return try Loose.list(data, "recipients", "persons").flatMap { group -> [UntisRecipient] in
            Loose.rows(group["persons"]).compactMap { row -> UntisRecipient? in
                let id = Loose.int(row["userId"]), name = Loose.name(row)
                guard id > 0, !name.isEmpty, seen.insert(id).inserted else { return nil }
                let detail = ([Loose.text(row["className"])] + (row["tags"] as? [Any] ?? []).map { Loose.text($0) }).filter { !$0.isEmpty }
                return UntisRecipient(type: Loose.text(group["type"]), userId: id, name: name, detail: detail.joined(separator: ", "))
            }
        }
    }
}

/// Eine Datei zum Senden oder ein Anhang im Speicher von WebUntis.
struct UntisFile: Codable, Equatable, Sendable {
    let name: String
    let data: Data

    /// Kennungen gehen in einen Pfad ein, deshalb nur harmlose Zeichen.
    static func isID(_ id: String) -> Bool { id.range(of: #"^[A-Za-z0-9_-]{1,80}$"#, options: .regularExpression) != nil }

    struct Target: Equatable, Sendable {
        let url: URL
        let headers: [String: String]

        /// Nur diese Kopfzeilen gehen hinaus: Sitzung und Token bleiben hier.
        var request: URLRequest {
            var request = URLRequest(url: url)
            request.httpShouldHandleCookies = false
            for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
            return request
        }
    }

    /// Ziel aus `attachmentstorageurl`: nur HTTPS, ohne Kopfzeilen, die zur Sitzung gehören.
    static func target(_ data: Data) throws -> Target {
        let row = try Loose.object(data)
        guard let url = URL(string: Loose.text(row["downloadUrl"])), url.scheme?.lowercased() == "https", url.host?.isEmpty == false,
              url.user == nil, url.password == nil else { throw Loose.ParseError.invalidResponse }
        var headers: [String: String] = [:]
        for row in Loose.rows(row["additionalHeaders"]) {
            let key = Loose.text(row["key"] ?? row["name"])
            guard key.range(of: #"^[A-Za-z0-9_-]+$"#, options: .regularExpression) != nil,
                  key.range(of: "cookie|^host$|untis", options: [.regularExpression, .caseInsensitive]) == nil else { continue }
            headers[key] = Loose.text(row["value"])
        }
        return Target(url: url, headers: headers)
    }
}

/// Entwurf einer WebUntis-Nachricht; bei einer Antwort steht der Empfänger fest.
struct UntisMessageDraft: Codable, Equatable, Sendable {
    var subject = ""
    var content = ""
    var recipients: [UntisRecipient] = []
    var files: [UntisFile] = []

    var isEmpty: Bool { subject.isEmpty && content.isEmpty && recipients.isEmpty && files.isEmpty }
    func isComplete(reply: Bool) -> Bool {
        !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (reply || (!recipients.isEmpty && !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
    }
}

/// Wege und Inhalte der drei Schreibvorgänge für Nachrichten.
enum UntisWrite {
    static let root = "/WebUntis/api/rest/view/"
    static let sendPath = root + "v2/messages/users"
    static func replyPath(_ id: Int) -> String { root + "v2/messages/\(id)/reply" }
    static func confirmPath(_ id: Int) -> String { root + "v1/messages/\(id)/read-confirmation" }

    static func replySubject(_ subject: String) -> String { subject.lowercased().hasPrefix("re:") ? subject : "Re: \(subject)" }

    static func sendBody(_ draft: UntisMessageDraft) throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "subject": draft.subject, "content": draft.content, "requestConfirmation": false, "recipientUserIds": draft.recipients.map(\.userId),
            "oneDriveAttachments": [Any](), "forbidReply": false,
        ] as [String: Any])
    }

    static func replyBody(subject: String, content: String) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["subject": replySubject(subject), "content": content, "oneDriveAttachments": [Any]()] as [String: Any])
    }

    /// Multipart mit dem JSON im Feld `request` und den Dateien in `attachments`.
    static func multipart(_ json: Data, files: [UntisFile], boundary: String) -> Data {
        var body = Data()
        func add(_ text: String) { body.append(Data(text.utf8)) }
        add("--\(boundary)\r\nContent-Disposition: form-data; name=\"request\"; filename=\"blob\"\r\nContent-Type: application/json\r\n\r\n")
        body.append(json)
        add("\r\n")
        for file in files {
            let name = file.name.replacingOccurrences(of: "\"", with: "%22").filter { !$0.isNewline }
            add("--\(boundary)\r\nContent-Disposition: form-data; name=\"attachments\"; filename=\"\(name)\"\r\nContent-Type: application/octet-stream\r\n\r\n")
            body.append(file.data)
            add("\r\n")
        }
        add("--\(boundary)--\r\n")
        return body
    }

    /// Ausgang eines Schreibvorgangs. `unknown` heißt: Er kann angekommen sein und wird nie von selbst wiederholt.
    enum Outcome: String, Error, Equatable, Sendable {
        case done, notSent, forbidden, unknown

        /// `status` ist `nil`, wenn keine Antwort kam.
        static func of(status: Int?) -> Outcome {
            switch status {
            case .some(200...299): return .done
            case .some(403), .some(404), .some(405), .some(501): return .forbidden
            case .some(400...499): return .notSent
            default: return .unknown
            }
        }
    }
}

/// Antwort einer lesenden WebUntis-Abfrage.
enum UntisAnswer: Equatable, Sendable {
    case ok, renew, forbidden, unavailable, failed

    /// Eine Webseite statt Daten heißt: Diese Schnittstelle gibt es hier nicht.
    static func of(status: Int, body: Data) -> UntisAnswer {
        switch status {
        case 401: return .renew
        case 403: return .forbidden
        case 404, 501: return .unavailable
        case 200...299:
            let first = body.first { ![0x20, 0x09, 0x0A, 0x0D, 0xEF, 0xBB, 0xBF].contains($0) }
            return first == UInt8(ascii: "<") ? .unavailable : .ok
        default: return .failed
        }
    }
}
