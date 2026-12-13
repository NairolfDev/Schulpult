import Foundation

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

actor SchoolClient {
    enum ClientError: Error { case invalidServer, invalidResponse, requestFailed, notSignedIn, paginationLimit }
    private var login: SchoolLogin?
    private var sessionID: String?
    private var personID = 0
    private var personType = 5
    private let delegate = NoRedirects()
    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.timeoutIntervalForRequest = 25
        return URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
    }()

    private func endpoint(_ login: SchoolLogin) throws -> URL {
        let raw = login.server.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = raw.contains("://") ? raw : "https://" + raw
        guard var parts = URLComponents(string: value), parts.scheme?.lowercased() == "https",
              let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil,
              (parts.path.isEmpty || parts.path == "/"), parts.query == nil, parts.fragment == nil else { throw ClientError.invalidServer }
        parts.path = "/WebUntis/jsonrpc.do"
        parts.queryItems = [URLQueryItem(name: "school", value: login.school)]
        guard let url = parts.url else { throw ClientError.invalidServer }
        return url
    }

    private func post(_ url: URL, body: Data, contentType: String, cookie: String? = nil) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let cookie = cookie { request.setValue("JSESSIONID=\(cookie)", forHTTPHeaderField: "Cookie") }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { throw ClientError.requestFailed }
        return data
    }

    private func rpc(_ method: String, params: [String: Any], login: SchoolLogin, sessionID: String?) async throws -> [String: Any] {
        let body = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": "1", "method": method, "params": params])
        let data = try await post(endpoint(login), body: body, contentType: "application/json", cookie: sessionID)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ClientError.invalidResponse }
        return object
    }

    func signIn(_ login: SchoolLogin) async throws {
        self.login = nil
        sessionID = nil
        let object = try await rpc("authenticate", params: ["user": login.username, "password": login.password, "client": "Schulpult"], login: login, sessionID: nil)
        guard object["error"] == nil, let result = object["result"] as? [String: Any],
              let sessionID = result["sessionId"] as? String, !sessionID.isEmpty,
              let personID = result["personId"] as? Int, personID > 0 else { throw ClientError.requestFailed }
        self.login = login
        self.sessionID = sessionID
        self.personID = personID
        let type = result["personType"] as? Int ?? 5
        self.personType = type == 0 ? 5 : type
    }

    func timetable(from: Int, through: Int) async throws -> [SchoolLesson] {
        guard let login = login, let sessionID = sessionID else { throw ClientError.notSignedIn }
        func options() -> [String: Any] {
            ["element": ["id": personID, "type": personType], "startDate": from, "endDate": through,
             "showInfo": true, "showSubstText": true, "subjectFields": ["id", "name", "longname"],
             "roomFields": ["id", "name", "longname"], "teacherFields": ["id", "name", "longname"]]
        }
        var response = try await rpc("getTimetable", params: ["options": options()], login: login, sessionID: sessionID)
        if let error = response["error"] as? [String: Any], error["code"] as? Int == -8520 {
            try await signIn(login)
            response = try await rpc("getTimetable", params: ["options": options()], login: login, sessionID: self.sessionID)
        }
        return try SchoolModels.lessons(from: JSONSerialization.data(withJSONObject: response))
    }

    private func form(_ fields: [String: String]) -> Data {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return Data(fields.map { key, value in
            "\(key.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")"
        }.joined(separator: "&").utf8)
    }

    func eduvidualCourses(username: String, password: String) async throws -> [SchoolCourse] {
        let type = "application/x-www-form-urlencoded"
        let tokenURL = URL(string: "https://www.eduvidual.at/login/token.php")!
        let data = try await post(tokenURL, body: form(["username": username, "password": password, "service": "moodle_mobile_app"]), contentType: type)
        guard let auth = try JSONSerialization.jsonObject(with: data) as? [String: Any], let token = auth["token"] as? String, !token.isEmpty else { throw ClientError.requestFailed }
        let url = URL(string: "https://www.eduvidual.at/webservice/rest/server.php")!
        let coursesFunction = "core_course_get_enrolled_courses_by_timeline_classification"
        let fields = ["wstoken": token, "moodlewsrestformat": "json"]
        func call(_ function: String, parameters: [String: String] = [:]) async throws -> Data {
            var request = fields.merging(parameters) { _, value in value }
            request["wsfunction"] = function
            return try await post(url, body: form(request), contentType: type)
        }
        let infoData = try await call("core_webservice_get_site_info")
        guard let info = try JSONSerialization.jsonObject(with: infoData) as? [String: Any],
              info["exception"] == nil, info["errorcode"] == nil else { throw ClientError.invalidResponse }
        if let offered = info["functions"] as? [[String: Any]], !offered.isEmpty {
            let names = Set(offered.compactMap { $0["name"] as? String })
            guard names.contains(coursesFunction), names.contains("mod_assign_get_assignments") else { throw ClientError.requestFailed }
        }
        var offset = 0
        var courses: [SchoolCourse] = []
        for _ in 0..<40 {
            let page = try await call(coursesFunction, parameters: ["classification": "inprogress", "limit": "50", "offset": String(offset)])
            guard let object = try JSONSerialization.jsonObject(with: page) as? [String: Any],
                  object["exception"] == nil, object["errorcode"] == nil,
                  let rows = object["courses"] as? [[String: Any]] else { throw ClientError.invalidResponse }
            courses.append(contentsOf: try SchoolModels.courses(from: page))
            let next = object["nextoffset"] as? Int ?? -1
            if rows.isEmpty || next <= offset { return courses }
            offset = next
        }
        throw ClientError.paginationLimit
    }

    func signOut() async {
        let oldLogin = login
        let oldSession = sessionID
        login = nil
        sessionID = nil
        personID = 0
        personType = 5
        if let oldLogin = oldLogin, let oldSession = oldSession {
            _ = try? await rpc("logout", params: [:], login: oldLogin, sessionID: oldSession)
        }
    }
}
