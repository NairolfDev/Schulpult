import Foundation

/// Datei-Abgabe einer Eduvidual-Aufgabe (Moodle-Plugin `file`). Reine Logik ohne Netzwerk.
struct EduvidualFileStatus: Equatable {
    enum ParseError: Error { case invalidResponse }

    struct RemoteFile: Equatable {
        let name: String
        let size: Int
        let url: String
    }

    static let maxFileBytes = 5 * 1024 * 1024
    static let maxFiles = 20
    static let saveFunction = EduvidualOnlineTextStatus.saveFunction
    static let submitFunction = EduvidualOnlineTextStatus.submitFunction

    let state: String
    let files: [RemoteFile]
    let canEdit: Bool
    let canSubmit: Bool
    let filesEnabled: Bool
    let draftsEnabled: Bool
    let statementRequired: Bool
    let statementText: String?
    let maxFileCount: Int
    let maxFileSize: Int
    let attempt: Int?
    let submissionID: Int?
    let connectionGeneration: Int

    static func parse(assignmentData: Data, statusData: Data, courseID: Int, assignmentID: Int,
                      functions: Set<String>, connectionGeneration: Int = 0) throws -> Self {
        let int = EduvidualOnlineTextStatus.integer
        let bool = EduvidualOnlineTextStatus.boolean
        guard let assignments = try JSONSerialization.jsonObject(with: assignmentData) as? [String: Any],
              let courses = assignments["courses"] as? [[String: Any]],
              let course = courses.first(where: { int($0["id"]) == courseID }),
              let rows = course["assignments"] as? [[String: Any]],
              let assignment = rows.first(where: { int($0["id"]) == assignmentID }),
              let configs = assignment["configs"] as? [[String: Any]],
              let drafts = bool(assignment["submissiondrafts"]),
              let statement = bool(assignment["requiresubmissionstatement"]),
              let status = try JSONSerialization.jsonObject(with: statusData) as? [String: Any],
              let last = status["lastattempt"] as? [String: Any],
              let canEdit = bool(last["canedit"]), let canSubmit = bool(last["cansubmit"]) else {
            throw ParseError.invalidResponse
        }
        func config(_ name: String) -> Any? {
            configs.first {
                ($0["subtype"] as? String) == "assignsubmission" && ($0["plugin"] as? String) == "file" && ($0["name"] as? String) == name
            }?["value"]
        }
        let enabled = bool(config("enabled")) == true
        let count = int(config("maxfilesubmissions")) ?? 0
        let bytes = int(config("maxsubmissionsizebytes")) ?? 0
        let submission = (last["teamsubmission"] as? [String: Any]) ?? (last["submission"] as? [String: Any])
        let state = submission?["status"] as? String ?? (submission == nil ? "new" : "")
        let plugin = (submission?["plugins"] as? [[String: Any]] ?? []).first { $0["type"] as? String == "file" }
        let area = (plugin?["fileareas"] as? [[String: Any]] ?? []).first { $0["area"] as? String == "submission_files" }
        let listed = area?["files"] as? [[String: Any]]
        // Ohne vorhandene Abgabe gibt es noch keine Dateiliste: leer, nicht unlesbar.
        let readable = listed != nil || (["new", "reopened"].contains(state) && plugin == nil)
        let files: [RemoteFile] = (listed ?? []).compactMap {
            guard let name = $0["filename"] as? String, let url = $0["fileurl"] as? String else { return nil }
            return RemoteFile(name: name, size: int($0["filesize"]) ?? -1, url: url)
        }
        let namesOK = files.count == (listed ?? []).count && files.allSatisfy { $0.size >= 0 }
        let statementHTML = (assignment["submissionstatement"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let statementText = statementHTML.map(EduvidualOnlineTextStatus.plainStatement)
        let editAllowed = drafts && enabled && canEdit && readable && namesOK
            && ["new", "reopened", "draft"].contains(state) && functions.contains(saveFunction)
        let submitAllowed = drafts && enabled && canSubmit && readable && namesOK && state == "draft" && !files.isEmpty
            && (!statement || statementText?.isEmpty == false) && functions.contains(submitFunction)
        return Self(state: state, files: files, canEdit: editAllowed, canSubmit: submitAllowed, filesEnabled: enabled,
                    draftsEnabled: drafts, statementRequired: statement, statementText: statementText,
                    maxFileCount: count > 0 ? min(count, maxFiles) : maxFiles,
                    maxFileSize: bytes > 0 ? min(bytes, maxFileBytes) : maxFileBytes,
                    attempt: int(submission?["attemptnumber"]), submissionID: int(submission?["id"]),
                    connectionGeneration: connectionGeneration)
    }

    // MARK: Eingaben prüfen

    static func validName(_ name: String) -> Bool {
        guard !name.isEmpty, name != ".", name != "..", name.utf8.count <= 255 else { return false }
        return !name.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7f || $0 == "/" || $0 == "\\" }
    }

    /// Prüft die künftige Dateiliste (behaltene + neue Dateien) gegen die Grenzen der Aufgabe.
    func validate(keep: [String], added: [(name: String, size: Int)]) -> Bool {
        let names = keep + added.map { $0.name }
        let known = Set(files.map { $0.name })
        return !names.isEmpty && names.count <= maxFileCount && Set(names).count == names.count
            && names.allSatisfy(Self.validName) && keep.allSatisfy(known.contains)
            && added.allSatisfy { $0.size > 0 && $0.size <= maxFileSize }
            && files.filter { keep.contains($0.name) }.allSatisfy { $0.size > 0 && $0.size <= maxFileSize }
    }

    // MARK: Anfragen

    static func saveFields(assignmentID: Int, itemID: Int) -> [String: String] {
        ["assignmentid": String(assignmentID), "plugindata[files_filemanager]": String(itemID)]
    }

    static func submitFields(assignmentID: Int, acceptStatement: Bool) -> [String: String] {
        EduvidualOnlineTextStatus.submitFields(assignmentID: assignmentID, acceptStatement: acceptStatement)
    }

    /// Das Token darf nur per HTTPS an den Eduvidual-Host. Die URL kommt von Moodle und wird deshalb geprüft.
    static func downloadURL(_ input: String, token: String) -> URL? {
        guard var parts = URLComponents(string: input), parts.scheme?.lowercased() == "https",
              let host = parts.host?.lowercased(), Self.bare(host) == "eduvidual.at",
              parts.user == nil, parts.password == nil, parts.port == nil,
              parts.path.contains("/pluginfile.php") else { return nil }
        if !parts.path.contains("/webservice/pluginfile.php") {
            parts.path = parts.path.replacingOccurrences(of: "/pluginfile.php", with: "/webservice/pluginfile.php")
        }
        var query = (parts.queryItems ?? []).filter { $0.name != "token" }
        query.append(URLQueryItem(name: "token", value: token))
        parts.queryItems = query
        parts.fragment = nil
        return parts.url
    }

    private static func bare(_ host: String) -> String {
        host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// Multipart-Körper für `webservice/upload.php`: `file_1`, `file_2` … in der Reihenfolge der Liste.
    static func uploadBody(token: String, files: [(name: String, data: Data)], boundary: String) -> Data {
        var body = Data()
        func add(_ text: String) { body.append(Data(text.utf8)) }
        for (key, value) in [("token", token), ("filearea", "draft"), ("itemid", "0")] {
            add("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(key)\"\r\n\r\n\(value)\r\n")
        }
        for (index, file) in files.enumerated() {
            let name = file.name.replacingOccurrences(of: "\"", with: "%22")
            add("--\(boundary)\r\nContent-Disposition: form-data; name=\"file_\(index + 1)\"; filename=\"\(name)\"\r\n")
            add("Content-Type: application/octet-stream\r\n\r\n")
            body.append(file.data)
            add("\r\n")
        }
        add("--\(boundary)--\r\n")
        return body
    }

    /// Antwort von `upload.php`: eine Zeile je Datei, alle mit derselben Entwurfs-`itemid`.
    static func parseUpload(_ data: Data, names: [String]) throws -> Int {
        guard let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]], rows.count == names.count,
              let item = EduvidualOnlineTextStatus.integer(rows.first?["itemid"]), item > 0,
              zip(rows, names).allSatisfy({ row, name in
                  EduvidualOnlineTextStatus.integer(row["itemid"]) == item && row["component"] as? String == "user"
                      && row["filearea"] as? String == "draft" && row["filename"] as? String == name
              }) else { throw ParseError.invalidResponse }
        return item
    }

    // MARK: Bestätigung

    /// Der Server hat die gewünschte Dateiliste als Entwurf übernommen.
    func confirmsDraft(files expected: [(name: String, size: Int)]) -> Bool {
        let key: (String, Int) -> String = { "\($0)\n\($1)" }
        return state == "draft" && files.map { key($0.name, $0.size) }.sorted() == expected.map { key($0.name, $0.size) }.sorted()
    }

    func confirmsSubmission(of expected: Self) -> Bool {
        state == "submitted" && attempt == expected.attempt && submissionID == expected.submissionID
            && files.map { "\($0.name)\n\($0.size)" }.sorted() == expected.files.map { "\($0.name)\n\($0.size)" }.sorted()
    }
}
