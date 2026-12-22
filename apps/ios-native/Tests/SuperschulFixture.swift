import Foundation
@testable import SchulpultContract

/// Gemeinsame Testfälle aller Apps (`spec/fixtures/superschul.json`).
enum Superschul {
    static let root: [String: Any] = {
        let base = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: base.appendingPathComponent("spec/fixtures/superschul.json"))
        return try! JSONSerialization.jsonObject(with: data) as! [String: Any]
    }()

    static func block(_ name: String) -> [String: Any] { root[name] as! [String: Any] }
    static func data(_ value: Any?) throws -> Data { try JSONSerialization.data(withJSONObject: value!, options: .fragmentsAllowed) }
    static func json(_ data: Data) throws -> NSDictionary { try JSONSerialization.jsonObject(with: data) as! NSDictionary }
}
