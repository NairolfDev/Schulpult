import Foundation

struct SchoolHit: Equatable, Identifiable {
    let name: String
    let address: String
    let server: String
    let loginName: String
    var id: String { server + "|" + loginName }
}

/// Öffentliche WebUntis-Schulsuche (JSON-RPC `searchSchool`), dieselbe wie bei der Android-App.
enum SchoolDirectory {
    enum SearchError: Error { case tooMany, invalidResponse }
    static let endpoint = URL(string: "https://mobile.webuntis.com/ms/schoolquery2")!

    static func request(_ query: String) -> URLRequest? {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 3 else { return nil }
        let body: [String: Any] = ["id": "schulpult", "method": "searchSchool", "jsonrpc": "2.0", "params": [["search": text]]]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        var request = URLRequest(url: endpoint, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        return request
    }

    static func parse(_ data: Data) throws -> [SchoolHit] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw SearchError.invalidResponse }
        if let error = root["error"] as? [String: Any] {
            if (error["code"] as? Int) == -6003 { throw SearchError.tooMany }
            throw SearchError.invalidResponse
        }
        let rows = ((root["result"] as? [String: Any])?["schools"] as? [[String: Any]]) ?? []
        return rows.compactMap { row in
            let server = row["server"] as? String ?? "", login = row["loginName"] as? String ?? ""
            guard !server.isEmpty, !login.isEmpty else { return nil }
            return SchoolHit(name: row["displayName"] as? String ?? login, address: row["address"] as? String ?? "", server: server, loginName: login)
        }
    }

    /// Weniger als drei Zeichen ergeben keine Treffer.
    static func search(_ query: String) async throws -> [SchoolHit] {
        guard let request = request(query) else { return [] }
        let (data, _) = try await URLSession.shared.data(for: request)
        return try parse(data)
    }
}
