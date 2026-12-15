import Foundation
import CryptoKit

private final class FirebaseNoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// Separate Schulpult account. Credentials and tokens exist only for this process.
actor FirebaseLanguageClient {
    enum ClientError: Error { case disconnected, busy, requestFailed, invalidResponse, conflict }
    private static let apiKey = "AIzaSyDyLJRt_s14KXhpGhBcDU9i035BXJTorrU"
    private static let project = "tradinggame-austria-prod"
    private let delegate = FirebaseNoRedirects()
    private var session: URLSession?
    private var generation = 0
    private var uid = ""
    private var idToken = ""
    private var refreshToken = ""
    private var expiresAt = Date.distantPast
    private var syncState = LanguageSync.State()
    private var absenceState = AbsenceSettingsSync.State()
    private var generalState = GeneralSettingsSync.State()
    private var running = false

    func disconnect() {
        generation += 1
        session?.invalidateAndCancel()
        session = nil
        uid = ""; idToken = ""; refreshToken = ""; expiresAt = .distantPast
        syncState = LanguageSync.State()
        absenceState = AbsenceSettingsSync.State()
        generalState = GeneralSettingsSync.State()
        running = false
    }

    func connect(email: String, password: String, local: LanguageSync.Language, absence: AbsenceSettings, general: [String: String]) async throws -> (LanguageSync.Language, AbsenceSettings, [String: String]) {
        disconnect()
        let current = generation
        let body: [String: Any] = ["email": email.trimmingCharacters(in: .whitespacesAndNewlines), "password": password, "returnSecureToken": true]
        let url = URL(string: "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=\(Self.apiKey)")!
        let (data, _) = try await request(url, method: "POST", body: try JSONSerialization.data(withJSONObject: body), contentType: "application/json", generation: current)
        let object = try json(data)
        guard let newUID = object["localId"] as? String, !newUID.isEmpty, !newUID.contains("/"),
              let token = object["idToken"] as? String, !token.isEmpty,
              let refresh = object["refreshToken"] as? String, !refresh.isEmpty else { throw ClientError.invalidResponse }
        uid = newUID; idToken = token; refreshToken = refresh
        expiresAt = expiry(object["expiresIn"])
        do { return try await sync(local: local, absence: absence, general: general) }
        catch {
            if generation == current { disconnect() }
            throw error
        }
    }

    func sync(local: LanguageSync.Language, absence: AbsenceSettings, general: [String: String]) async throws -> (LanguageSync.Language, AbsenceSettings, [String: String]) {
        guard !uid.isEmpty else { throw ClientError.disconnected }
        guard !running else { throw ClientError.busy }
        running = true
        let current = generation
        defer { if current == generation { running = false } }
        let mine = syncState.prepare(local, now: Int64(Date().timeIntervalSince1970 * 1000))
        let mineAbsence = absenceState.prepare(absence, now: Int64(Date().timeIntervalSince1970 * 1000))
        let mineGeneral = generalState.prepare(general, now: Int64(Date().timeIntervalSince1970 * 1000))
        let merged = try await mergeDocument("settings", generation: current) { document, name in
            let remote = LanguageSync.read(document: document)
            let merged = LanguageSync.merge(local: mine, remote: remote)
            let remoteAbsence = AbsenceSettingsSync.read(document: document)
            let mergedAbsence = AbsenceSettingsSync.merge(local: mineAbsence, remote: remoteAbsence)
            var changes = AbsenceSettingsSync.changes(merged: mergedAbsence, remote: remoteAbsence)
            let remoteGeneral = GeneralSettingsSync.read(document: document)
            let mergedGeneral = GeneralSettingsSync.merge(local: mineGeneral, remote: remoteGeneral)
            changes.merge(GeneralSettingsSync.changes(merged: mergedGeneral, remote: remoteGeneral)) { first, _ in first }
            if let merged, merged != remote { changes["languageCode"] = merged }
            return ((merged, mergedAbsence, mergedGeneral), SettingsWire.commit(name: name, document: document, changes: changes))
        }
        return (syncState.finish(merged.0, fallback: local), absenceState.finish(merged.1, fallback: absence), generalState.finish(merged.2, fallback: general))
    }

    func syncProfile(id: String, local: [String: String], editedAt: [String: Int64]) async throws -> [String: String] {
        guard !uid.isEmpty else { throw ClientError.disconnected }
        guard !running else { throw ClientError.busy }
        guard id.range(of: "^p_[0-9a-f]{20}$", options: .regularExpression) != nil else { throw ClientError.invalidResponse }
        running = true
        let current = generation
        defer { if current == generation { running = false } }

        let path = try profileStatePath(id: id)
        var state = ProfileSync.State()
        if FileManager.default.fileExists(atPath: path.path) {
            state = try JSONDecoder().decode(ProfileSync.State.self, from: Data(contentsOf: path))
        }
        let mine = state.prepare(local, now: Int64(Date().timeIntervalSince1970 * 1000), editedAt: editedAt)
        try writeProfileState(state, to: path)
        let merged = try await mergeDocument(id, generation: current) { document, name in
            let remote = ProfileSync.read(document: document)
            let result = ProfileSync.merge(local: mine, remote: remote)
            return (result, ProfileSync.commit(name: name, document: document, merged: result, remote: remote))
        }
        let values = state.finish(merged)
        try writeProfileState(state, to: path)
        return values
    }

    private func profileStatePath(id: String) throws -> URL {
        let account = SHA256.hash(data: Data(uid.utf8)).map { String(format: "%02x", $0) }.joined()
        var directory = URL.applicationSupportDirectory.appendingPathComponent("SchulpultProfileSync-v1", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var attributes = URLResourceValues()
        attributes.isExcludedFromBackup = true
        try directory.setResourceValues(attributes)
        return directory.appendingPathComponent("\(account)-\(id).json")
    }

    private func writeProfileState(_ state: ProfileSync.State, to path: URL) throws {
        try JSONEncoder().encode(state).write(to: path, options: [.atomic, .completeFileProtection])
    }

    private func mergeDocument<Value>(_ documentID: String, generation current: Int,
                                      resolve: ([String: Any], String) -> (Value, [String: Any]?)) async throws -> Value {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        guard let escapedUID = uid.addingPercentEncoding(withAllowedCharacters: allowed) else { throw ClientError.invalidResponse }
        let base = "projects/\(Self.project)/databases/(default)/documents"
        let name = "\(base)/users/\(uid)/schulpult/\(documentID)"
        guard let readURL = URL(string: "https://firestore.googleapis.com/v1/\(base)/users/\(escapedUID)/schulpult/\(documentID)"),
              let commitURL = URL(string: "https://firestore.googleapis.com/v1/\(base):commit") else { throw ClientError.invalidResponse }
        for attempt in 0...3 {
            let token = try await token(current)
            let (data, status) = try await request(readURL, token: token, allowNotFound: true, generation: current)
            let document: [String: Any] = status == 404 ? [:] : try json(data)
            let (resolved, commit) = resolve(document, name)
            if let body = commit {
                do {
                    _ = try await request(commitURL, method: "POST", body: try JSONSerialization.data(withJSONObject: body), contentType: "application/json", token: token, generation: current)
                } catch RequestError.conflict {
                    if attempt < 3 { continue }
                    throw ClientError.conflict
                }
            }
            try check(current)
            return resolved
        }
        throw ClientError.conflict
    }

    private func token(_ current: Int) async throws -> String {
        try check(current)
        if !idToken.isEmpty && Date() < expiresAt { return idToken }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        guard let encoded = refreshToken.addingPercentEncoding(withAllowedCharacters: allowed), !encoded.isEmpty else { throw ClientError.disconnected }
        let url = URL(string: "https://securetoken.googleapis.com/v1/token?key=\(Self.apiKey)")!
        let body = Data("grant_type=refresh_token&refresh_token=\(encoded)".utf8)
        let (data, _) = try await request(url, method: "POST", body: body, contentType: "application/x-www-form-urlencoded", generation: current)
        let object = try json(data)
        guard let token = object["id_token"] as? String, !token.isEmpty else { throw ClientError.invalidResponse }
        idToken = token
        if let refresh = object["refresh_token"] as? String, !refresh.isEmpty { refreshToken = refresh }
        expiresAt = expiry(object["expires_in"])
        return token
    }

    private func expiry(_ raw: Any?) -> Date {
        let seconds = (raw as? String).flatMap(Double.init) ?? (raw as? NSNumber)?.doubleValue ?? 3600
        return Date().addingTimeInterval(max(0, seconds - 300))
    }

    private func check(_ current: Int) throws {
        if current != generation { throw ClientError.disconnected }
    }

    private enum RequestError: Error { case conflict }

    private func request(_ url: URL, method: String = "GET", body: Data? = nil, contentType: String? = nil, token: String? = nil, allowNotFound: Bool = false, generation current: Int) async throws -> (Data, Int) {
        try check(current)
        if session == nil {
            let config = URLSessionConfiguration.ephemeral
            config.httpShouldSetCookies = false; config.httpCookieStorage = nil
            config.urlCache = nil; config.requestCachePolicy = .reloadIgnoringLocalCacheData
            config.timeoutIntervalForRequest = 20; config.timeoutIntervalForResource = 20
            session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        }
        var req = URLRequest(url: url)
        req.httpMethod = method; req.httpBody = body
        if let contentType { req.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        guard let session else { throw ClientError.disconnected }
        let data: Data
        let response: URLResponse
        do { (data, response) = try await session.data(for: req) }
        catch { try check(current); throw ClientError.requestFailed }
        try check(current)
        guard let http = response as? HTTPURLResponse else { throw ClientError.invalidResponse }
        if (200...299).contains(http.statusCode) || (allowNotFound && http.statusCode == 404) { return (data, http.statusCode) }
        if let object = try? json(data), let error = object["error"] as? [String: Any],
           let status = error["status"] as? String, ["FAILED_PRECONDITION", "ALREADY_EXISTS", "ABORTED"].contains(status) { throw RequestError.conflict }
        throw ClientError.requestFailed
    }

    private func json(_ data: Data) throws -> [String: Any] {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { throw ClientError.invalidResponse }
        return object
    }
}
