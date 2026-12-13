import Foundation
import CryptoKit

/// A QR link contains a long-lived credential. Do not log it.
enum UntisQR {
    enum Error: Swift.Error { case invalid }
    static func parse(_ raw: String) throws -> SchoolLogin {
        guard let range = raw.range(of: #"untis://setschool\S*"#, options: [.regularExpression, .caseInsensitive]),
              var parts = URLComponents(string: String(raw[range])),
              parts.scheme?.lowercased() == "untis", parts.host?.lowercased() == "setschool",
              parts.user == nil, parts.password == nil, parts.port == nil,
              parts.path.isEmpty, parts.fragment == nil else { throw Error.invalid }
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%20")
        var values: [String: String] = [:]
        for item in parts.queryItems ?? [] {
            let key = item.name.lowercased()
            if values[key] == nil { values[key] = item.value?.trimmingCharacters(in: .whitespacesAndNewlines) }
        }
        func value(_ names: [String]) -> String { names.compactMap { values[$0] }.first ?? "" }
        var server = value(["url", "server"])
        if let range = server.range(of: #"^https?://"#, options: [.regularExpression, .caseInsensitive]) { server.removeSubrange(range) }
        server = String(server.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
        guard let host = URLComponents(string: "https://" + server), let name = host.host, !name.isEmpty,
              host.user == nil, host.password == nil, host.query == nil, host.fragment == nil, host.path.isEmpty else { throw Error.invalid }
        let school = value(["school", "schoolname"]), username = value(["user", "username"])
        let secret = value(["key", "secret"]).uppercased()
        guard !school.isEmpty, !username.isEmpty, try decode(secret).count >= 10 else { throw Error.invalid }
        return SchoolLogin(server: server, school: school, username: username, password: "", secret: secret)
    }
    static func decode(_ secret: String) throws -> Data {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        var buffer = 0, bits = 0
        var result = Data()
        for char in secret.uppercased() {
            if char.isWhitespace || char == "=" || char == "-" { continue }
            guard let value = alphabet.firstIndex(of: char) else { throw Error.invalid }
            buffer = (buffer << 5) | value; bits += 5
            if bits >= 8 { bits -= 8; result.append(UInt8((buffer >> bits) & 255)); buffer &= (1 << bits) - 1 }
        }
        return result
    }
    static func totp(_ secret: String, seconds: UInt64) throws -> Int {
        let key = try decode(secret)
        guard !key.isEmpty else { throw Error.invalid }
        var counter = (seconds / 30).bigEndian
        let message = withUnsafeBytes(of: &counter) { Data($0) }
        let hash = Array(HMAC<Insecure.SHA1>.authenticationCode(for: message, using: SymmetricKey(data: key)))
        let offset = Int(hash[19] & 15)
        let binary = (Int(hash[offset] & 127) << 24) | (Int(hash[offset + 1]) << 16) | (Int(hash[offset + 2]) << 8) | Int(hash[offset + 3])
        return binary % 1_000_000
    }
}
