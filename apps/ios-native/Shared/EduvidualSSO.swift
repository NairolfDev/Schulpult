import CryptoKit
import Foundation

/// Anmeldung im Browser wie die Moodle-App: Eduvidual antwortet mit `moodlemobile://token=…`, unterschrieben über den eigenen `passport`.
enum EduvidualSSO {
    static let scheme = "moodlemobile"

    static func passport() -> String {
        var generator = SystemRandomNumberGenerator()
        return (0..<16).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max, using: &generator)) }.joined()
    }

    static func launchURL(passport: String) -> URL? {
        var parts = URLComponents(string: "\(EduvidualSite.address)/admin/tool/mobile/launch.php")
        parts?.queryItems = [URLQueryItem(name: "service", value: "moodle_mobile_app"), URLQueryItem(name: "passport", value: passport),
                             URLQueryItem(name: "urlscheme", value: scheme)]
        return parts?.url
    }

    /// Der Zugang aus dem Link; `nil`, wenn er nicht zu dieser Anmeldung gehört.
    static func token(from link: String, passport: String) -> String? {
        guard !passport.isEmpty, let range = link.range(of: "token=[A-Za-z0-9+/=_-]+", options: .regularExpression) else { return nil }
        var code = link[range].dropFirst(6).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while code.hasSuffix("=") { code.removeLast() }
        code += String(repeating: "=", count: (4 - code.count % 4) % 4)
        guard let data = Data(base64Encoded: code), let text = String(data: data, encoding: .utf8) else { return nil }
        let parts = text.components(separatedBy: ":::")
        guard parts.count >= 2, parts[1].range(of: #"^\w+$"#, options: .regularExpression) != nil else { return nil }
        let signed = [EduvidualSite.address, EduvidualSite.address.replacingOccurrences(of: "www.", with: "")].contains { site in
            Insecure.MD5.hash(data: Data((site + passport).utf8)).map { String(format: "%02x", $0) }.joined() == parts[0].lowercased()
        }
        return signed ? parts[1] : nil
    }
}
