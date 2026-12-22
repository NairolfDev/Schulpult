import Foundation

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

actor SchoolClient {
    enum ClientError: Error { case invalidServer, invalidResponse, requestFailed, notSignedIn, paginationLimit, credentialsRejected }
    // Ohne `private`, weil die Erweiterungen in den Dateien `SchoolClient+….swift` darauf aufbauen.
    var login: SchoolLogin?
    private var sessionID: String?
    private var untisBearer: String?
    var untisGeneration = 0
    private var untisRenewal: (id: UUID, task: Task<Void, Error>)?
    var personID = 0
    var personType = 5
    enum EduvidualError: Error, Equatable {
        case credentialsRejected, sessionExpired, maintenance, accessDenied, unavailable, unexpectedResponse
    }
    enum OnlineTextError: Error {
        case statusChanged, resultUnknown
    }

    private struct EduvidualSession {
        let token: String
        let userID: Int
    }

    private var eduvidualCredentials: EduvidualCredentials?
    private var eduvidualProfile: String?
    private var eduvidualRenewal: (id: UUID, task: Task<EduvidualSession, Error>)?
    var eduvidualUserID: Int?
    private var eduvidualToken: String?
    var eduvidualGeneration = 0
    private var eduvidualWrites = Set<Int>()
    private var eduvidualForumWriteInProgress = false
    /// Uhr von Eduvidual minus Geräteuhr; das Ende eines Tests zählt nach dem Server.
    private(set) var eduvidualClock: TimeInterval = 0
    private let delegate = NoRedirects()
    lazy var session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.timeoutIntervalForRequest = 25
        return URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
    }()

    func endpoint(_ login: SchoolLogin) throws -> URL {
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
        if EduvidualSite.isOwn(url), let time = http.value(forHTTPHeaderField: "Date").flatMap(QuizModels.serverTime) { eduvidualClock = time.timeIntervalSinceNow }
        return data
    }

    private func rpc(_ method: String, params: [String: Any], login: SchoolLogin, sessionID: String?) async throws -> [String: Any] {
        let body = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": "1", "method": method, "params": params])
        let data = try await post(endpoint(login), body: body, contentType: "application/json", cookie: sessionID)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ClientError.invalidResponse }
        return object
    }

    private func qrAppPerson(at destination: URLComponents, cookie: String) async throws -> (Int, Bool) {
        var url = destination
        url.queryItems = nil
        func get(_ path: String, bearer: String? = nil) async throws -> Data {
            url.path = path
            guard let endpoint = url.url else { throw ClientError.invalidServer }
            var request = URLRequest(url: endpoint)
            request.setValue("JSESSIONID=\(cookie)", forHTTPHeaderField: "Cookie")
            if let bearer {
                request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
                request.setValue("application/json", forHTTPHeaderField: "Accept")
            }
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw ClientError.requestFailed }
            return data
        }
        let token = try untisToken(await get("/WebUntis/api/token/new"))
        let data = try await get("/WebUntis/api/rest/view/v1/app/data", bearer: token)
        guard let response = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let user = response["user"] as? [String: Any], let person = user["person"] as? [String: Any],
              let id = (person["id"] as? Int) ?? (person["id"] as? String).flatMap(Int.init), id > 0 else { throw ClientError.invalidResponse }
        let isTeacher = (user["roles"] as? [String])?.contains { $0.caseInsensitiveCompare("TEACHER") == .orderedSame } ?? false
        return (id, isTeacher)
    }

    private func untisToken(_ tokenData: Data) throws -> String {
        let decoded = try? JSONSerialization.jsonObject(with: tokenData, options: .fragmentsAllowed)
        let object = decoded as? [String: Any]
        let structuredToken = (object?["token"] ?? object?["jwt"] ?? object?["result"]) as? String
        let rawToken = decoded == nil ? String(data: tokenData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        guard let token = decoded as? String ?? structuredToken ?? rawToken,
              !token.isEmpty, !token.contains(where: { $0.isWhitespace }) else { throw ClientError.invalidResponse }
        return token
    }

    func signIn(_ login: SchoolLogin) async throws {
        resetUntis()
        try await authenticate(login)
    }

    /// Merkt sich eine gespeicherte Anmeldung ohne Netz. Die erste Anfrage meldet an, gleichzeitige warten auf dieselbe Anmeldung.
    func resume(_ login: SchoolLogin) {
        resetUntis()
        self.login = login
    }

    /// Falsch, sobald WebUntis die Anmeldung abgelehnt hat oder keine hinterlegt ist.
    var hasLogin: Bool { login != nil }

    private func resetUntis() {
        untisGeneration += 1
        untisRenewal?.task.cancel()
        untisRenewal = nil
        login = nil
        sessionID = nil
        untisBearer = nil
        personID = 0
        personType = 5
    }

    /// Gültige Sitzung. `expired` ist die Sitzung, mit der eine Anfrage gerade scheiterte: Nur die erste meldet neu an, alle anderen
    /// warten auf dasselbe Ergebnis oder übernehmen die inzwischen erneuerte Sitzung.
    func untisSession(replacing expired: String? = nil) async throws -> (login: SchoolLogin, id: String) {
        guard let login else { throw ClientError.notSignedIn }
        if let sessionID, sessionID != expired { return (login, sessionID) }
        let generation = untisGeneration
        let renewal: (id: UUID, task: Task<Void, Error>)
        if let pending = untisRenewal {
            renewal = pending
        } else {
            renewal = (UUID(), Task { try await self.authenticate(login) })
            untisRenewal = renewal
        }
        let renewed = await renewal.task.result
        guard generation == untisGeneration else { throw ClientError.notSignedIn }
        if untisRenewal?.id == renewal.id {
            untisRenewal = nil
            // Abgelehnte Zugangsdaten nicht bei jeder Anfrage erneut senden (Kontosperre).
            if case .failure(let error) = renewed, (error as? ClientError) == .credentialsRejected { self.login = nil; sessionID = nil }
        }
        try renewed.get()
        guard let current = sessionID else { throw ClientError.notSignedIn }
        return (login, current)
    }

    private func authenticate(_ login: SchoolLogin) async throws {
        let generation = untisGeneration
        if let secret = login.secret, !secret.isEmpty {
            guard var url = URLComponents(url: try endpoint(login), resolvingAgainstBaseURL: false) else { throw ClientError.invalidServer }
            url.path = "/WebUntis/jsonrpc_intern.do"
            url.queryItems = [URLQueryItem(name: "m", value: "getUserData2017"), URLQueryItem(name: "school", value: login.school), URLQueryItem(name: "v", value: "i2.2")]
            let now = Date().timeIntervalSince1970
            guard now >= 0, let destination = url.url else { throw ClientError.invalidServer }
            let otp = try UntisQR.totp(secret, seconds: UInt64(now))
            let body = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": "1", "method": "getUserData2017", "params": [["auth": ["clientTime": Int64(now * 1000), "user": login.username, "otp": otp]]]])
            var request = URLRequest(url: destination)
            request.httpMethod = "POST"; request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ClientError.requestFailed }
            guard object["error"] == nil else { throw ClientError.credentialsRejected }
            guard let result = object["result"] as? [String: Any] else { throw ClientError.requestFailed }
            let headers = http.allHeaderFields.reduce(into: [String: String]()) { out, item in
                if let key = item.key as? String, let value = item.value as? String { out[key] = value }
            }
            guard let cookie = HTTPCookie.cookies(withResponseHeaderFields: headers, for: destination).first(where: { $0.name.uppercased() == "JSESSIONID" && !$0.value.isEmpty }) else { throw ClientError.requestFailed }
            let user = result["userData"] as? [String: Any] ?? [:]
            var id = (user["elemId"] as? Int) ?? (user["elemId"] as? String).flatMap(Int.init) ?? 0
            var type: Int
            if let number = user["elemType"] as? Int { type = number }
            else { type = ["KLASSE": 1, "CLASS": 1, "TEACHER": 2, "SUBJECT": 3, "ROOM": 4][(user["elemType"] as? String ?? "").uppercased()] ?? 5 }
            if id <= 0 {
                let (appID, isTeacher) = try await qrAppPerson(at: url, cookie: cookie.value)
                id = appID
                if isTeacher { type = 2 }
            }
            guard generation == untisGeneration else { throw ClientError.notSignedIn }
            self.login = login
            sessionID = cookie.value
            untisBearer = nil
            personID = id
            personType = type == 0 ? 5 : type
            return
        }
        let object = try await rpc("authenticate", params: ["user": login.username, "password": login.password, "client": "Schulpult"], login: login, sessionID: nil)
        guard object["error"] == nil else { throw ClientError.credentialsRejected }
        guard let result = object["result"] as? [String: Any],
              let sessionID = result["sessionId"] as? String, !sessionID.isEmpty,
              let personID = result["personId"] as? Int, personID > 0 else { throw ClientError.requestFailed }
        guard generation == untisGeneration else { throw ClientError.notSignedIn }
        self.login = login
        self.sessionID = sessionID
        untisBearer = nil
        self.personID = personID
        let type = result["personType"] as? Int ?? 5
        self.personType = type == 0 ? 5 : type
    }

    /// Wochenplan der eigenen Person oder (mit `element`) einer Lehrkraft, Klasse, eines Raums oder Fachs.
    func timetable(from: Int, through: Int, element: UntisEntity? = nil) async throws -> [SchoolLesson] {
        _ = try await untisSession() // legt `personID` fest
        let options: [String: Any] = [
            "element": ["id": element?.id ?? personID, "type": element?.type ?? personType], "startDate": from, "endDate": through,
            "showInfo": true, "showSubstText": true, "subjectFields": ["id", "name", "longname"],
            "roomFields": ["id", "name", "longname"], "teacherFields": ["id", "name", "longname"],
        ]
        let response = try await untisCall("getTimetable", params: ["options": options])
        return try SchoolModels.lessons(from: JSONSerialization.data(withJSONObject: response))
    }

    /// JSON-RPC in der laufenden Sitzung; bei abgelaufener Sitzung (−8520) einmal mit der gemeinsamen Neuanmeldung.
    func untisCall(_ method: String, params: [String: Any] = [:]) async throws -> [String: Any] {
        let generation = untisGeneration
        let session = try await untisSession()
        var response = try await rpc(method, params: params, login: session.login, sessionID: session.id)
        func errorCode() -> Int? { (response["error"] as? [String: Any]).map { $0["code"] as? Int ?? 0 } }
        guard generation == untisGeneration else { throw ClientError.notSignedIn }
        if errorCode() == -8520 {
            let renewed = try await untisSession(replacing: session.id)
            response = try await rpc(method, params: params, login: renewed.login, sessionID: renewed.id)
            guard generation == untisGeneration else { throw ClientError.notSignedIn }
        }
        switch errorCode() {
        case nil: return response
        case .some(-8520): throw UntisModuleError.sessionExpired
        case .some(-8509): throw UntisModuleError.permission
        default: throw UntisModuleError.unavailable
        }
    }

    /// Stammdatenliste (`getTeachers` u. a.).
    func untisEntities(_ kind: EntityKind) async throws -> [UntisEntity] {
        MasterData.entities(from: try await untisCall(kind.method)["result"], kind: kind)
    }

    enum UntisModuleError: Error { case permission, unavailable, sessionExpired }

    func untisModule(_ module: UntisModule, from: Int, through: Int) async throws -> [UntisModuleItem] {
        try UntisModuleParser.parse(try await untisModuleData(module, from: from, through: through), module: module)
    }

    func untisAbsences(from: Int, through: Int) async throws -> [AbsenceEntry] {
        try AbsenceStats.entries(from: try await untisModuleData(.absences, from: from, through: through))
    }

    /// Zeitraster und Ferien der Schule. Gibt die Schule eines davon nicht frei, gilt die 50-Minuten-Näherung bzw. keine Ferien;
    /// ein Netzfehler wirft, damit er den gespeicherten Stand nicht ersetzt.
    func untisSchoolCalendar() async throws -> SchoolCalendar {
        func part(_ method: String) async throws -> Any? {
            do { return try await untisCall(method)["result"] }
            catch UntisModuleError.permission { return nil }
            catch UntisModuleError.unavailable { return nil }
        }
        let grid = try await part("getTimegridUnits")
        let holidays = try await part("getHolidays")
        let year = try await part("getCurrentSchoolyear")
        return SchoolCalendar(grid: AbsenceStats.timegrid(from: grid), holidays: AbsenceStats.holidays(from: holidays),
                              year: AbsenceStats.schoolYear(from: year))
    }

    private func untisModuleData(_ module: UntisModule, from: Int, through: Int) async throws -> Data {
        _ = try await untisSession() // legt `personID` fest
        var query = [URLQueryItem(name: "startDate", value: String(from)), URLQueryItem(name: "endDate", value: String(through))]
        let path: String
        switch module {
        case .exams: path = "/WebUntis/api/exams"
        case .homeworks: path = "/WebUntis/api/homeworks/lessons"
        case .absences: path = "/WebUntis/api/classreg/absences/students"
        }
        if module != .homeworks { query.append(URLQueryItem(name: "studentId", value: String(personID))) }
        if module == .exams { query += [URLQueryItem(name: "klasseId", value: "-1"), URLQueryItem(name: "withGrades", value: "true")] }
        if module == .absences { query.append(URLQueryItem(name: "excuseStatusId", value: "-1")) }
        return try await untisRequest(path: path, query: query)
    }

    /// Freigegebene Noten (`classreg/grade/gradeList`, undokumentiert).
    func untisGrades(from: Int, through: Int) async throws -> [UntisGrade] {
        _ = try await untisSession() // legt `personID` fest
        let query = [URLQueryItem(name: "personId", value: String(personID)), URLQueryItem(name: "startDate", value: String(from)),
                     URLQueryItem(name: "endDate", value: String(through))]
        return try UntisGradeParser.collect(try await untisRequest(path: "/WebUntis/api/classreg/grade/gradeList", query: query))
    }

    /// Fachkürzel und Langnamen der Schule (`getSubjects`).
    func untisSubjectNames() async throws -> [String: String] {
        MaterialIndex.longNames(from: try await untisCall("getSubjects")["result"])
    }

    /// Posteingang (`rest/view/v1/messages`).
    func untisMessages() async throws -> [UntisMessage] {
        try UntisMessages.inbox(try await untisRequest(path: "/WebUntis/api/rest/view/v1/messages", query: []))
    }

    /// Neuigkeiten des Tages der Schule (`public/news/newsWidgetData`), `day` als yyyymmdd.
    func untisNews(day: Int) async throws -> [UntisNewsItem] {
        try UntisNews.parse(try await untisRequest(path: "/WebUntis/api/public/news/newsWidgetData", query: [URLQueryItem(name: "date", value: String(day))]))
    }

    /// Volltext und Anhänge; WebUntis markiert die Nachricht dabei serverseitig als gelesen.
    func untisMessageDetail(_ message: UntisMessage) async throws -> UntisMessage {
        guard message.id > 0 else { throw ClientError.requestFailed }
        return try UntisMessages.opened(try await untisRequest(path: "/WebUntis/api/rest/view/v1/messages/\(message.id)", query: []), message)
    }

    /// Webseite von WebUntis (z. B. für Anhänge ohne Adresse); nur HTTPS auf dem angemeldeten Server.
    func untisWebURL(fragment: String) -> URL? {
        guard let login, let base = try? endpoint(login), var parts = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return nil }
        parts.path = "/WebUntis/"
        parts.fragment = fragment
        return parts.url
    }

    /// Meldet eine Abwesenheit; 403 und 405 gelten als fehlende Berechtigung.
    func reportAbsence(_ report: AbsenceReport) async throws {
        guard report.isValid else { throw ClientError.requestFailed }
        _ = try await untisSession() // legt `personID` fest
        _ = try await untisRequest(path: "/WebUntis/api/classreg/absences/students", query: [], body: try report.body(studentID: personID))
    }

    func untisRequest(path: String, query: [URLQueryItem], body: Data? = nil) async throws -> Data {
        guard let login else { throw ClientError.notSignedIn }
        let generation = untisGeneration
        var expired: String?
        guard var url = URLComponents(url: try endpoint(login), resolvingAgainstBaseURL: false) else { throw ClientError.invalidServer }
        url.path = path
        url.queryItems = query.isEmpty ? nil : query
        guard let destination = url.url else { throw ClientError.invalidServer }
        for attempt in 0...1 {
            let cookie = try await untisSession(replacing: expired).id
            try await loadUntisBearer(url, cookie: cookie, generation: generation)
            var request = URLRequest(url: destination)
            if let body {
                request.httpMethod = "POST"
                request.httpBody = body
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            }
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("JSESSIONID=\(cookie)", forHTTPHeaderField: "Cookie")
            if let untisBearer { request.setValue("Bearer \(untisBearer)", forHTTPHeaderField: "Authorization") }
            let (data, response) = try await session.data(for: request)
            guard generation == untisGeneration else { throw ClientError.notSignedIn }
            guard let http = response as? HTTPURLResponse else { throw ClientError.invalidResponse }
            if http.statusCode == 401 {
                guard attempt == 0 else { throw UntisModuleError.sessionExpired }
                expired = cookie
                continue
            }
            if http.statusCode == 403 || (body != nil && http.statusCode == 405) { throw UntisModuleError.permission }
            if http.statusCode == 404 || http.statusCode == 501 { throw UntisModuleError.unavailable }
            guard (200...299).contains(http.statusCode) else { throw ClientError.requestFailed }
            // Eine Webseite statt Daten: Diese Schnittstelle gibt es an dieser Schule nicht.
            if body == nil, UntisAnswer.of(status: http.statusCode, body: data) == .unavailable { throw UntisModuleError.unavailable }
            return data
        }
        throw UntisModuleError.sessionExpired
    }

    /// Zugang zur REST-Schnittstelle für die laufende Sitzung; ohne ihn geht die Anfrage nur mit der Sitzung hinaus.
    private func loadUntisBearer(_ url: URLComponents, cookie: String, generation: Int) async throws {
        guard untisBearer == nil else { return }
        var tokenURL = url
        tokenURL.path = "/WebUntis/api/token/new"
        tokenURL.queryItems = nil
        guard let target = tokenURL.url else { return }
        var auth = URLRequest(url: target)
        auth.setValue("JSESSIONID=\(cookie)", forHTTPHeaderField: "Cookie")
        let result = try? await session.data(for: auth)
        guard generation == untisGeneration else { throw ClientError.notSignedIn }
        if let (bytes, response) = result, sessionID == cookie, (response as? HTTPURLResponse)?.statusCode == 200 {
            untisBearer = try? untisToken(bytes)
        }
    }

    /// Ein Schreibvorgang für Nachrichten: genau ein Versuch, nie eine Wiederholung. Wirft `UntisWrite.Outcome`.
    /// Die Leseanfrage davor erneuert eine abgelaufene Sitzung, damit der Schreibvorgang nicht daran scheitert.
    func untisWrite(path: String, body: Data, contentType: String) async throws {
        let generation = untisGeneration
        do { _ = try await untisRequest(path: UntisWrite.root + "v1/messages/status", query: []) }
        catch UntisModuleError.permission {}
        catch UntisModuleError.unavailable {}
        catch { throw UntisWrite.Outcome.notSent }
        guard generation == untisGeneration, let login, let cookie = sessionID, !Task.isCancelled,
              var url = URLComponents(url: try endpoint(login), resolvingAgainstBaseURL: false) else { throw UntisWrite.Outcome.notSent }
        url.path = path
        url.queryItems = nil
        guard let destination = url.url else { throw UntisWrite.Outcome.notSent }
        var request = URLRequest(url: destination)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("JSESSIONID=\(cookie)", forHTTPHeaderField: "Cookie")
        if let untisBearer { request.setValue("Bearer \(untisBearer)", forHTTPHeaderField: "Authorization") }
        guard let (data, response) = try? await session.data(for: request) else { throw UntisWrite.Outcome.unknown }
        let status = (response as? HTTPURLResponse)?.statusCode
        let outcome = UntisWrite.Outcome.of(status: status)
        guard outcome == .done else { throw outcome }
        // Eine Webseite bestätigt nichts.
        guard UntisAnswer.of(status: status ?? 0, body: data) == .ok else { throw UntisWrite.Outcome.unknown }
    }

    private func form(_ fields: [String: String]) -> Data {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return Data(fields.map { key, value in
            "\(key.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")"
        }.joined(separator: "&").utf8)
    }

    private static let eduvidualTokenURL = URL(string: "https://www.eduvidual.at/login/token.php")!
    private static let eduvidualRESTURL = URL(string: "https://www.eduvidual.at/webservice/rest/server.php")!
    private static let coursesFunction = "core_course_get_enrolled_courses_by_timeline_classification"

    /// `detailed`: Eine Ablehnung kommt mit Moodles Text als `MoodleRejection` (Tests); nur eine abgelaufene Anmeldung bleibt, was sie ist.
    private func moodlePost(_ url: URL, fields: [String: String], detailed: Bool = false) async throws -> Data {
        let data = try await post(url, body: form(fields), contentType: "application/x-www-form-urlencoded")
        if let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           object["errorcode"] != nil || object["exception"] != nil || object["error"] != nil {
            switch object["errorcode"] as? String {
            case "invalidtoken", "expiredtoken", "servicerequireslogin", "invalidsesskey", "requireloginerror":
                throw EduvidualError.sessionExpired
            case let code where detailed:
                throw MoodleRejection(code: code ?? "", message: Loose.plain(object["message"] ?? object["error"]))
            case "invalidlogin", "wrongusernamepassword", "passwordisexpired", "restoredaccountresetpassword",
                 "wsaccessusersuspended", "wsaccessuserexpired", "wsaccessuserdeleted", "wsaccessusernologin",
                 "usernotconfirmed", "wsaccessuserunconfirmed", "noguest":
                throw EduvidualError.credentialsRejected
            case "sitemaintenance": throw EduvidualError.maintenance
            case "nopermissions", "requiredcapability", "sitepolicynotagreed": throw EduvidualError.accessDenied
            case "enablewsdescription", "servicenotavailable", "accessexception": throw EduvidualError.unavailable
            default: throw EduvidualError.unexpectedResponse
            }
        }
        return data
    }

    private func requestEduvidualSession(_ credentials: EduvidualCredentials) async throws -> EduvidualSession {
        let token: String
        if let stored = credentials.token, !stored.isEmpty {
            // Im Browser angemeldet: Es gibt kein Passwort. Ist der Zugang abgelaufen, bleibt nur eine neue Anmeldung.
            token = stored
        } else {
            let data = try await moodlePost(Self.eduvidualTokenURL, fields: [
                "username": credentials.username, "password": credentials.password, "service": "moodle_mobile_app"
            ])
            guard let auth = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let fresh = auth["token"] as? String, !fresh.isEmpty else { throw EduvidualError.unexpectedResponse }
            token = fresh
        }
        let infoData = try await requestMoodle("core_webservice_get_site_info", parameters: [:], token: token)
        let userID = try MoodleModels.siteUserID(infoData)
        let envelope = try JSONSerialization.jsonObject(with: infoData) as? [String: Any]
        let info = envelope?["site_info"] as? [String: Any] ?? envelope
        if let offered = info?["functions"] as? [[String: Any]], !offered.isEmpty {
            let names = Set(offered.compactMap { $0["name"] as? String })
            guard names.contains(Self.coursesFunction), names.contains("mod_assign_get_assignments") else {
                throw EduvidualError.unavailable
            }
        }
        return EduvidualSession(token: token, userID: userID)
    }

    func connectEduvidual(_ credentials: EduvidualCredentials, profile: String? = nil) async throws {
        disconnectEduvidual()
        let generation = eduvidualGeneration
        eduvidualProfile = profile
        eduvidualCredentials = credentials
        defer {
            if profile == nil && generation == eduvidualGeneration { eduvidualCredentials = nil }
        }
        _ = try await currentEduvidualToken(generation: generation)
    }

    /// Zugangsdaten aus einer Anmeldung im Browser; der Kontoname kommt von Eduvidual.
    func browserCredentials(token: String) async throws -> EduvidualCredentials {
        let info = try Loose.moodle(await requestMoodle("core_webservice_get_site_info", parameters: [:], token: token))
        let name = Loose.text(info["username"])
        guard !name.isEmpty else { throw EduvidualError.unexpectedResponse }
        return EduvidualCredentials(username: name, password: "", token: token)
    }

    /// Merkt sich gespeicherte Zugangsdaten ohne Netz; die erste Anfrage holt den Zugang (gemeinsam über `eduvidualRenewal`).
    func resumeEduvidual(_ credentials: EduvidualCredentials, profile: String) {
        disconnectEduvidual()
        eduvidualProfile = profile
        eduvidualCredentials = credentials
    }

    func replaceEduvidual(_ credentials: EduvidualCredentials, profile: String, persist: Bool, replacingAccount: Bool) async throws -> Bool {
        let generation = eduvidualGeneration
        let candidate = try await requestEduvidualSession(credentials)
        guard generation == eduvidualGeneration else { throw ClientError.notSignedIn }
        let clearCache = replacingAccount || !persist || (eduvidualUserID.map { $0 != candidate.userID } ?? false)
        if clearCache { await SchoolStore.shared.clear(scope: SchoolStore.eduvidualScope(profile)) }
        guard generation == eduvidualGeneration else { throw ClientError.notSignedIn }
        if persist { try EduvidualVault.save(credentials, profile: profile) }
        else { try EduvidualVault.clear(profile: profile) }
        disconnectEduvidual()
        eduvidualToken = candidate.token
        eduvidualUserID = candidate.userID
        if persist {
            eduvidualCredentials = credentials
            eduvidualProfile = profile
        }
        return clearCache
    }

    func disconnectEduvidual() {
        eduvidualGeneration += 1
        eduvidualRenewal?.task.cancel()
        eduvidualRenewal = nil
        eduvidualToken = nil
        eduvidualUserID = nil
        eduvidualCredentials = nil
        eduvidualProfile = nil
    }

    func currentEduvidualToken(generation: Int) async throws -> String {
        guard generation == eduvidualGeneration else { throw ClientError.notSignedIn }
        if let token = eduvidualToken { return token }
        guard let credentials = eduvidualCredentials else { throw EduvidualError.sessionExpired }
        let renewal: (id: UUID, task: Task<EduvidualSession, Error>)
        if let pending = eduvidualRenewal {
            renewal = pending
        } else {
            renewal = (UUID(), Task { try await self.requestEduvidualSession(credentials) })
            eduvidualRenewal = renewal
        }
        let renewed = await renewal.task.result
        guard generation == eduvidualGeneration else { throw ClientError.notSignedIn }
        // Only the first waiter retires this task and updates the shared session.
        if eduvidualRenewal?.id == renewal.id {
            eduvidualRenewal = nil
            switch renewed {
            case .success(let session) where eduvidualUserID == nil || eduvidualUserID == session.userID:
                eduvidualToken = session.token
                eduvidualUserID = session.userID
            case .success:
                forgetRejectedEduvidualCredentials()
            case .failure(let error) where (error as? EduvidualError) == .credentialsRejected:
                forgetRejectedEduvidualCredentials()
            default: break
            }
        }
        _ = try renewed.get()
        guard let token = eduvidualToken else { throw EduvidualError.credentialsRejected }
        return token
    }

    private func forgetRejectedEduvidualCredentials() {
        if let profile = eduvidualProfile { try? EduvidualVault.clear(profile: profile) }
        eduvidualCredentials = nil
    }

    /// `classification`: `inprogress`, `past`, `future` oder `all`.
    func eduvidualCourses(_ classification: String = "inprogress") async throws -> [SchoolCourse] {
        let generation = eduvidualGeneration
        var offset = 0
        var courses: [SchoolCourse] = []
        for _ in 0..<40 {
            guard generation == eduvidualGeneration else { throw ClientError.notSignedIn }
            let page = try await moodleRead(Self.coursesFunction, parameters: [
                "classification": classification, "limit": "50", "offset": String(offset)
            ])
            guard let object = try JSONSerialization.jsonObject(with: page) as? [String: Any],
                  let rows = object["courses"] as? [[String: Any]] else { throw EduvidualError.unexpectedResponse }
            courses.append(contentsOf: try SchoolModels.courses(from: page))
            let next = object["nextoffset"] as? Int ?? -1
            if rows.isEmpty || next <= offset { return courses }
            offset = next
        }
        throw ClientError.paginationLimit
    }

    func eduvidualContents(courseID: Int) async throws -> [SchoolCourseSection] {
        try SchoolModels.courseContents(from: await moodleRead("core_course_get_contents", parameters: ["courseid": String(courseID)]))
    }

    private func requestMoodle(_ function: String, parameters: [String: String], token: String, detailed: Bool = false) async throws -> Data {
        var fields = parameters
        fields["wstoken"] = token
        fields["moodlewsrestformat"] = "json"
        fields["wsfunction"] = function
        return try await moodlePost(Self.eduvidualRESTURL, fields: fields, detailed: detailed)
    }

    func moodleCall(_ function: String, parameters: [String: String], readOnly: Bool, detailed: Bool = false) async throws -> Data {
        let generation = eduvidualGeneration
        let token = try await currentEduvidualToken(generation: generation)
        let data: Data
        do {
            data = try await requestMoodle(function, parameters: parameters, token: token, detailed: detailed)
        } catch EduvidualError.sessionExpired {
            guard generation == eduvidualGeneration else { throw ClientError.notSignedIn }
            if eduvidualToken == token { eduvidualToken = nil }
            guard readOnly else { throw EduvidualError.sessionExpired }
            let refreshed = try await currentEduvidualToken(generation: generation)
            do {
                data = try await requestMoodle(function, parameters: parameters, token: refreshed, detailed: detailed)
            } catch EduvidualError.sessionExpired {
                if generation == eduvidualGeneration, eduvidualToken == refreshed { eduvidualToken = nil }
                throw EduvidualError.sessionExpired
            }
        }
        guard generation == eduvidualGeneration else { throw ClientError.notSignedIn }
        return data
    }

    func moodleRead(_ function: String, parameters: [String: String]) async throws -> Data {
        try await moodleCall(function, parameters: parameters, readOnly: true)
    }

    func moodleAssignments(courseID: Int) async throws -> [MoodleItem] {
        guard courseID > 0 else { throw ClientError.invalidResponse }
        return try MoodleModels.assignments(await moodleRead("mod_assign_get_assignments", parameters: ["courseids[0]": String(courseID)]))
    }
    func moodleSubmission(id: Int) async throws -> MoodleSubmission {
        try MoodleModels.submission(await moodleRead("mod_assign_get_submission_status", parameters: ["assignid": String(id)]))
    }

    /// Offene Fristen aller Kurse der nächsten 45 Tage in einer Anfrage. Bereits Abgegebenes lässt Moodle selbst weg.
    /// Wie bisher zählen auch bis zu 14 Tage überfällige, solange Moodle sie noch als offen führt.
    func eduvidualOpenDeadlines(now: Date = Date()) async throws -> [EduvidualDeadline] {
        let start = now.addingTimeInterval(-14 * 86_400), horizon = now.addingTimeInterval(45 * 86_400)
        let data = try await moodleRead("core_calendar_get_action_events_by_timesort", parameters: [
            "timesortfrom": String(Int(start.timeIntervalSince1970)), "timesortto": String(Int(horizon.timeIntervalSince1970)), "limitnum": "50",
        ])
        return try EduvidualDeadline.parseEvents(data)
    }

    func moodleOnlineTextStatus(courseID: Int, assignmentID: Int) async throws -> EduvidualOnlineTextStatus {
        guard courseID > 0, assignmentID > 0 else { throw ClientError.invalidResponse }
        let generation = eduvidualGeneration
        let info = try await moodleRead("core_webservice_get_site_info", parameters: [:])
        guard generation == eduvidualGeneration else { throw ClientError.notSignedIn }
        let assignments = try await moodleRead("mod_assign_get_assignments", parameters: ["courseids[0]": String(courseID)])
        guard generation == eduvidualGeneration else { throw ClientError.notSignedIn }
        let status = try await moodleRead("mod_assign_get_submission_status", parameters: ["assignid": String(assignmentID)])
        guard generation == eduvidualGeneration else { throw ClientError.notSignedIn }
        return try EduvidualOnlineTextStatus.parse(assignmentData: assignments, statusData: status, courseID: courseID,
                                                  assignmentID: assignmentID, functions: EduvidualOnlineTextStatus.functions(in: info),
                                                  connectionGeneration: generation)
    }

    func moodleSaveOnlineText(courseID: Int, assignmentID: Int, expected: EduvidualOnlineTextStatus, text: String) async throws -> EduvidualOnlineTextStatus {
        let html = EduvidualOnlineTextStatus.encode(text)
        guard expected.canEdit, let savedText = expected.editableText, text != savedText else { throw OnlineTextError.statusChanged }
        return try await writeOnlineText(courseID: courseID, assignmentID: assignmentID, expected: expected,
                                         function: EduvidualOnlineTextStatus.saveFunction,
                                         fields: EduvidualOnlineTextStatus.saveFields(assignmentID: assignmentID, html: html)) {
            $0.state == "draft" && $0.editableText.map(EduvidualOnlineTextStatus.encode) == html
        }
    }

    func moodleSubmitOnlineText(courseID: Int, assignmentID: Int, expected: EduvidualOnlineTextStatus, acceptStatement: Bool) async throws -> EduvidualOnlineTextStatus {
        guard expected.canSubmit, !expected.statementRequired || acceptStatement else { throw OnlineTextError.statusChanged }
        return try await writeOnlineText(courseID: courseID, assignmentID: assignmentID, expected: expected,
                                         function: EduvidualOnlineTextStatus.submitFunction,
                                         fields: EduvidualOnlineTextStatus.submitFields(assignmentID: assignmentID, acceptStatement: acceptStatement)) {
            $0.confirmsSubmission(of: expected)
        }
    }

    private func writeOnlineText(courseID: Int, assignmentID: Int, expected: EduvidualOnlineTextStatus,
                                 function: String, fields: [String: String],
                                 confirm: (EduvidualOnlineTextStatus) -> Bool) async throws -> EduvidualOnlineTextStatus {
        guard eduvidualWrites.insert(assignmentID).inserted else { throw OnlineTextError.statusChanged }
        defer { eduvidualWrites.remove(assignmentID) }
        let generation = eduvidualGeneration
        let current = try await moodleOnlineTextStatus(courseID: courseID, assignmentID: assignmentID)
        guard generation == eduvidualGeneration, current == expected else { throw OnlineTextError.statusChanged }
        try Task.checkCancellation()
        do {
            let response = try await moodleCall(function, parameters: fields, readOnly: false)
            try EduvidualOnlineTextStatus.validateWrite(response)
            guard generation == eduvidualGeneration else { throw OnlineTextError.resultUnknown }
            let status = try await moodleOnlineTextStatus(courseID: courseID, assignmentID: assignmentID)
            guard generation == eduvidualGeneration, confirm(status) else { throw OnlineTextError.resultUnknown }
            return status
        } catch {
            // Only status reads may renew and retry; the write may already have applied.
            throw OnlineTextError.resultUnknown
        }
    }

    // MARK: Dateiabgaben

    enum FileError: Error {
        /// Der Stand hat sich geändert oder die Eingabe ist ungültig; es wurde nichts geschrieben.
        case statusChanged
        /// Herunterladen oder Hochladen schlug fehl, bevor etwas gespeichert wurde.
        case transferFailed
        /// Das Speichern oder Abgeben wurde gesendet, Eduvidual hat es aber nicht bestätigt.
        case resultUnknown
    }

    private static let eduvidualUploadURL = URL(string: "https://www.eduvidual.at/webservice/upload.php")!

    func moodleFileStatus(courseID: Int, assignmentID: Int) async throws -> EduvidualFileStatus {
        guard courseID > 0, assignmentID > 0 else { throw ClientError.invalidResponse }
        let generation = eduvidualGeneration
        let info = try await moodleRead("core_webservice_get_site_info", parameters: [:])
        guard generation == eduvidualGeneration else { throw ClientError.notSignedIn }
        let assignments = try await moodleRead("mod_assign_get_assignments", parameters: ["courseids[0]": String(courseID)])
        guard generation == eduvidualGeneration else { throw ClientError.notSignedIn }
        let status = try await moodleRead("mod_assign_get_submission_status", parameters: ["assignid": String(assignmentID)])
        guard generation == eduvidualGeneration else { throw ClientError.notSignedIn }
        return try EduvidualFileStatus.parse(assignmentData: assignments, statusData: status, courseID: courseID,
                                             assignmentID: assignmentID, functions: EduvidualOnlineTextStatus.functions(in: info),
                                             connectionGeneration: generation)
    }

    /// Moodle ersetzt beim Speichern die ganze Dateiliste. Deshalb werden behaltene Dateien geladen und mit den neuen
    /// zusammen hochgeladen. Geschrieben wird erst, wenn alle Dateien vorliegen. Gibt nie ab.
    func moodleSetFiles(courseID: Int, assignmentID: Int, expected: EduvidualFileStatus, keep: [String],
                        added: [(name: String, data: Data)]) async throws -> EduvidualFileStatus {
        guard expected.canEdit, expected.validate(keep: keep, added: added.map { ($0.name, $0.data.count) }) else { throw FileError.statusChanged }
        guard eduvidualWrites.insert(assignmentID).inserted else { throw FileError.statusChanged }
        defer { eduvidualWrites.remove(assignmentID) }
        let generation = eduvidualGeneration
        let current = try await moodleFileStatus(courseID: courseID, assignmentID: assignmentID)
        guard generation == eduvidualGeneration, current == expected else { throw FileError.statusChanged }
        var files: [(name: String, data: Data)] = []
        let sent: [(name: String, size: Int)]
        let itemID: Int
        do {
            let token = try await currentEduvidualToken(generation: generation)
            for name in keep {
                guard let remote = expected.files.first(where: { $0.name == name }) else { throw FileError.statusChanged }
                let data = try await downloadSubmissionFile(remote, token: token)
                files.append((name, data))
            }
            files += added
            sent = files.map { ($0.name, $0.data.count) }
            itemID = try await uploadSubmissionFiles(files, token: token)
        } catch let error as FileError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw FileError.transferFailed
        }
        let fresh = try await moodleFileStatus(courseID: courseID, assignmentID: assignmentID)
        guard generation == eduvidualGeneration, fresh == expected else { throw FileError.statusChanged }
        try Task.checkCancellation()
        do {
            let response = try await moodleCall(EduvidualFileStatus.saveFunction,
                                                parameters: EduvidualFileStatus.saveFields(assignmentID: assignmentID, itemID: itemID), readOnly: false)
            try EduvidualOnlineTextStatus.validateWrite(response)
            guard generation == eduvidualGeneration else { throw FileError.resultUnknown }
            let status = try await moodleFileStatus(courseID: courseID, assignmentID: assignmentID)
            guard generation == eduvidualGeneration, status.confirmsDraft(files: sent) else { throw FileError.resultUnknown }
            return status
        } catch {
            // Das Speichern darf nicht wiederholt werden: es kann bereits angewendet worden sein.
            throw FileError.resultUnknown
        }
    }

    func moodleSubmitFiles(courseID: Int, assignmentID: Int, expected: EduvidualFileStatus, acceptStatement: Bool) async throws -> EduvidualFileStatus {
        guard expected.canSubmit, !expected.statementRequired || acceptStatement else { throw FileError.statusChanged }
        guard eduvidualWrites.insert(assignmentID).inserted else { throw FileError.statusChanged }
        defer { eduvidualWrites.remove(assignmentID) }
        let generation = eduvidualGeneration
        let current = try await moodleFileStatus(courseID: courseID, assignmentID: assignmentID)
        guard generation == eduvidualGeneration, current == expected else { throw FileError.statusChanged }
        try Task.checkCancellation()
        do {
            let response = try await moodleCall(EduvidualFileStatus.submitFunction,
                                                parameters: EduvidualFileStatus.submitFields(assignmentID: assignmentID, acceptStatement: acceptStatement), readOnly: false)
            try EduvidualOnlineTextStatus.validateWrite(response)
            guard generation == eduvidualGeneration else { throw FileError.resultUnknown }
            let status = try await moodleFileStatus(courseID: courseID, assignmentID: assignmentID)
            guard generation == eduvidualGeneration, status.confirmsSubmission(of: expected) else { throw FileError.resultUnknown }
            return status
        } catch {
            throw FileError.resultUnknown
        }
    }

    /// Lädt eine Materialdatei eines Kurses (nur HTTPS zum Eduvidual-Host, Größenlimit, keine Weiterleitungen).
    func downloadMaterial(_ file: SchoolCourseFile) async throws -> Data {
        let generation = eduvidualGeneration
        let token = try await currentEduvidualToken(generation: generation)
        guard file.size <= MaterialStore.maxFileBytes, let url = EduvidualFileStatus.downloadURL(file.url, token: token) else { throw FileError.transferFailed }
        let (data, response) = try await session.data(from: url)
        let type = ((response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
        let failure = type.contains("json") && (String(data: data.prefix(400), encoding: .utf8) ?? "").contains("\"errorcode\"")
        guard generation == eduvidualGeneration, let http = response as? HTTPURLResponse, http.statusCode == 200, !failure,
              data.count <= MaterialStore.maxFileBytes else { throw FileError.transferFailed }
        return data
    }

    private func downloadSubmissionFile(_ file: EduvidualFileStatus.RemoteFile, token: String) async throws -> Data {
        guard file.size > 0, file.size <= EduvidualFileStatus.maxFileBytes,
              let url = EduvidualFileStatus.downloadURL(file.url, token: token) else { throw FileError.transferFailed }
        let (data, response) = try await session.data(from: url)
        let type = ((response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, !type.contains("json"), !type.contains("html"),
              data.count == file.size else { throw FileError.transferFailed }
        return data
    }

    private func uploadSubmissionFiles(_ files: [(name: String, data: Data)], token: String) async throws -> Int {
        let boundary = "schulpult-" + UUID().uuidString
        var request = URLRequest(url: Self.eduvidualUploadURL)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let body = EduvidualFileStatus.uploadBody(token: token, files: files, boundary: boundary)
        let (data, response) = try await session.upload(for: request, from: body)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw FileError.transferFailed }
        do { return try EduvidualFileStatus.parseUpload(data, names: files.map { $0.name }) }
        catch { throw FileError.transferFailed }
    }
    func moodleForums(courseID: Int) async throws -> [MoodleItem] {
        try MoodleModels.forums(await moodleForumsData(courseID: courseID))
    }
    private func moodleForumsData(courseID: Int) async throws -> Data {
        try await moodleRead("mod_forum_get_forums_by_courses", parameters: ["courseids[0]": String(courseID)])
    }
    static let discussionsPerPage = 50
    func moodleDiscussions(id: Int, page: Int = 0) async throws -> [MoodleItem] {
        try MoodleModels.items(await moodleRead("mod_forum_get_forum_discussions", parameters: ["forumid": String(id), "sortorder": "-1", "page": String(page), "perpage": String(Self.discussionsPerPage)]), key: "discussions", kind: "discussion", idKey: "discussion", titleKey: "subject")
    }
    func moodlePosts(id: Int) async throws -> [MoodleItem] {
        try MoodleModels.posts(await moodlePostsData(discussionID: id))
    }
    private func moodlePostsData(discussionID: Int) async throws -> Data {
        try await moodleRead("mod_forum_get_discussion_posts", parameters: ["discussionid": String(discussionID)])
    }

    func moodleForumPermissions(_ action: EduvidualForumWrite, scopeID: Int) async throws -> EduvidualForumWrite.Permission {
        guard scopeID > 0 else { throw EduvidualForumWrite.Failure.input }
        let generation = eduvidualGeneration
        let info = try await moodleRead("core_webservice_get_site_info", parameters: [:])
        guard generation == eduvidualGeneration else { throw ClientError.notSignedIn }
        guard try EduvidualOnlineTextStatus.functions(in: info).contains(action.function) else {
            return .init(generation: generation, targets: [])
        }
        let data: Data
        switch action {
        case .topic: data = try await moodleForumsData(courseID: scopeID)
        case .reply: data = try await moodlePostsData(discussionID: scopeID)
        }
        guard generation == eduvidualGeneration else { throw ClientError.notSignedIn }
        return try .init(generation: generation, targets: action.targets(in: data))
    }

    func moodleSendForum(_ action: EduvidualForumWrite, scopeID: Int, targetID: Int,
                         generation: Int, subject: String, text: String) async throws -> Int {
        let fields = try action.fields(targetID: targetID, subject: subject, text: text)
        guard !eduvidualForumWriteInProgress, generation == eduvidualGeneration else { throw EduvidualForumWrite.Failure.permission }
        eduvidualForumWriteInProgress = true
        defer { eduvidualForumWriteInProgress = false }
        let permission = try await moodleForumPermissions(action, scopeID: scopeID)
        guard generation == eduvidualGeneration, permission.targets.contains(targetID) else { throw EduvidualForumWrite.Failure.permission }
        try Task.checkCancellation()
        do {
            let response = try await moodleCall(action.function, parameters: fields, readOnly: false)
            guard generation == eduvidualGeneration else { throw EduvidualForumWrite.Failure.resultUnknown }
            return try action.confirmedID(in: response)
        } catch {
            throw EduvidualForumWrite.Failure.resultUnknown
        }
    }

    func moodleQuizzes(courseID: Int) async throws -> [MoodleItem] {
        try MoodleModels.items(await moodleRead("mod_quiz_get_quizzes_by_courses", parameters: ["courseids[0]": String(courseID)]), key: "quizzes", kind: "quiz")
    }
    func moodleGrades(courseID: Int) async throws -> [MoodleGrade] {
        _ = try await currentEduvidualToken(generation: eduvidualGeneration)
        guard courseID > 0, let userID = eduvidualUserID else { throw ClientError.notSignedIn }
        return try MoodleModels.grades(await moodleRead("gradereport_user_get_grade_items", parameters: ["courseid": String(courseID), "userid": String(userID)]))
    }
    func moodleNotifications() async throws -> [MoodleNotification] {
        _ = try await currentEduvidualToken(generation: eduvidualGeneration)
        guard let userID = eduvidualUserID else { throw ClientError.notSignedIn }
        return try MoodleModels.notifications(await moodleRead("message_popup_get_popup_notifications", parameters: ["useridto": String(userID), "limit": "50", "offset": "0", "newestfirst": "1"]))
    }
    func markMoodleNotificationRead(id: Int) async throws {
        guard id > 0 else { throw ClientError.invalidResponse }
        try MoodleModels.validateMarkedRead(await moodleCall("core_message_mark_notification_read", parameters: ["notificationid": String(id)], readOnly: false), id: id)
    }
    func signOut() async {
        disconnectEduvidual()
        let oldLogin = login
        let oldSession = sessionID
        resetUntis()
        if let oldLogin = oldLogin, let oldSession = oldSession {
            _ = try? await rpc("logout", params: [:], login: oldLogin, sessionID: oldSession)
        }
    }
}
