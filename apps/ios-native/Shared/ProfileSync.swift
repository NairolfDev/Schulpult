import Foundation
import CryptoKit

struct ProfileSyncSnapshot<Value: Codable>: Codable {
    let value: Value
    var editedAt: [String: Int64] = [:]

    static func decode(_ data: Data) throws -> Self {
        let decoder = JSONDecoder()
        if let snapshot = try? decoder.decode(Self.self, from: data) { return snapshot }
        return Self(value: try decoder.decode(Value.self, from: data))
    }
}

/// Pure profile document conversion. Persist State per Firebase user and school profile;
/// call finish only after a successful read/commit. Retry failed preconditions from a fresh read.
enum ProfileSync {
    struct Entry: Codable, Equatable {
        var timestamp: Int64
        var value: String?
    }
    struct State: Codable {
        private var observed: [String: String]?
        private var shadow: [String: Entry] = [:]
        private var pending: [String: Entry] = [:]

        mutating func prepare(_ local: [String: String], now: Int64, editedAt: [String: Int64]? = nil) -> [String: Entry] {
            for (key, value) in local where ProfileSync.isField(key) && observed?[key] != value {
                if observed != nil, let editedAt, editedAt[key] == nil { continue }
                let old = observed == nil || (shadow[key] == nil && ProfileSync.isImportedGrade(key, value))
                pending[key] = Entry(timestamp: old ? 0 : (editedAt?[key] ?? now), value: value)
            }
            for key in observed?.keys ?? Dictionary<String, String>().keys where ProfileSync.isField(key) && local[key] == nil {
                if let editedAt, editedAt[key] == nil { continue }
                pending[key] = Entry(timestamp: editedAt?[key] ?? now, value: nil)
            }
            observed = local
            return shadow.merging(pending) { _, pending in pending }
        }
        mutating func finish(_ merged: [String: Entry]) -> [String: String] {
            shadow = merged
            pending = [:]
            let values = merged.reduce(into: [String: String]()) { result, item in
                if ProfileSync.isField(item.key), let value = item.value.value { result[item.key] = value }
            }
            observed = values
            return values
        }
    }

    static func profileId(server: String, school: String, user: String) -> String {
        func normalize(_ value: String) -> String { value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        var host = normalize(server)
        if host.hasPrefix("https://") { host.removeFirst(8) }
        else if host.hasPrefix("http://") { host.removeFirst(7) }
        host = String(host.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
        let digest = Insecure.SHA1.hash(data: Data("\(host)|\(normalize(school))|\(normalize(user))".utf8))
        return "p_" + digest.prefix(10).map { String(format: "%02x", $0) }.joined()
    }
    static func isField(_ key: String) -> Bool {
        if key == "gk:gradeKey" || key == "gk:defaultWeights" { return true }
        for prefix in ["g:", "gw:", "gg:", "gt:", "t:", "n:"] where key.hasPrefix(prefix) { return key.count > prefix.count }
        for prefix in ["gd:", "h:"] where key.hasPrefix(prefix) {
            let suffix = key.dropFirst(prefix.count)
            return !suffix.isEmpty && suffix.allSatisfy { $0 >= "0" && $0 <= "9" }
        }
        return false
    }
    private static func isImportedGrade(_ key: String, _ value: String) -> Bool {
        guard key.hasPrefix("g:"), let data = value.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let source = object["source"] as? String else { return false }
        return source != "manual"
    }
    static func merge(local: [String: Entry], remote: [String: Entry]) -> [String: Entry] {
        var result = remote
        for (key, entry) in local {
            if let other = remote[key], other.timestamp >= entry.timestamp { continue }
            result[key] = entry
        }
        return result
    }

    static func recordChanges(before: [String: String], after: [String: String], into stamps: [String: Int64], now: Int64) -> [String: Int64] {
        var result = stamps
        for key in Set(before.keys).union(after.keys) where isField(key) && before[key] != after[key] {
            result[key] = now
        }
        return result
    }
    static func read(document: [String: Any]) -> [String: Entry] {
        guard let fields = document["fields"] as? [String: Any] else { return [:] }
        var result: [String: Entry] = [:]
        for (key, raw) in fields where isField(key) {
            guard let wrapped = raw as? [String: Any], let map = wrapped["mapValue"] as? [String: Any],
                  let fields = map["fields"] as? [String: Any], let t = fields["t"] as? [String: Any],
                  let rawTime = t["integerValue"] as? String, let time = Int64(rawTime),
                  abs(Double(time)) <= 9_007_199_254_740_991, let v = fields["v"] as? [String: Any] else { continue }
            if let value = v["stringValue"] as? String { result[key] = Entry(timestamp: time, value: value) }
            else if v["nullValue"] is NSNull { result[key] = Entry(timestamp: time, value: nil) }
        }
        return result
    }
    static func commit(name: String, document: [String: Any], merged: [String: Entry], remote: [String: Entry]) -> [String: Any]? {
        let changed = merged.filter { isField($0.key) && remote[$0.key] != $0.value }
        guard !changed.isEmpty else { return nil }
        var fields: [String: Any] = [:]
        for (key, entry) in changed {
            let value: [String: Any] = entry.value.map { ["stringValue": $0] } ?? ["nullValue": NSNull()]
            fields[key] = ["mapValue": ["fields": ["t": ["integerValue": String(entry.timestamp)], "v": value]]]
        }
        let paths = changed.keys.sorted().map { "`" + $0.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "`", with: "\\`") + "`" }
        let precondition: [String: Any] = (document["updateTime"] as? String).map { ["updateTime": $0] } ?? ["exists": false]
        return ["writes": [["update": ["name": name, "fields": fields], "updateMask": ["fieldPaths": paths], "currentDocument": precondition]]]
    }

    private static func json<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }
    static func values(book: GradeBook, planner: PlannerData) throws -> [String: String] {
        var result: [String: String] = [:]
        for entry in book.entries { result["g:" + entry.id] = try json(entry) }
        result["gk:gradeKey"] = try json(book.gradeKey)
        result["gk:defaultWeights"] = try json(book.defaultWeights)
        for (key, value) in book.subjectWeights { result["gw:" + key] = try json(value) }
        for (key, value) in book.subjectGradeKeys { result["gg:" + key] = try json(value) }
        for (key, value) in book.targetGrades { result["gt:" + key] = try json(value) }
        for id in book.dismissedExamIds { result["gd:\(id)"] = "true" }
        for task in planner.todos { result["t:" + task.id] = try json(task) }
        for (key, value) in planner.notes { result["n:" + key] = try json(value) }
        for id in planner.homeworkDone { result["h:\(id)"] = "true" }
        return result
    }
    /// Decode each item over its native defaults, so older Flutter records remain readable.
    /// Invalid known values throw instead of silently turning into deletions.
    static func apply(_ values: [String: String], currentBook: GradeBook) throws -> (book: GradeBook, planner: PlannerData) {
        func decode<T: Decodable>(_ type: T.Type, _ text: String) throws -> T {
            try JSONDecoder().decode(type, from: Data(text.utf8))
        }
        func decodeWithDefaults<T: Codable>(_ fallback: T, _ text: String, id: String) throws -> T {
            guard let base = try JSONSerialization.jsonObject(with: JSONEncoder().encode(fallback)) as? [String: Any],
                  var incoming = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else {
                throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Expected object"))
            }
            incoming["id"] = id
            if fallback is GradeEntry {
                if incoming["date"] == nil { incoming["date"] = "2000-01-01T00:00:00Z" }
                for key in ["actualGrade", "actualPercent", "estimateGrade", "estimatePercent"] {
                    if let scalar = incoming[key] as? String { incoming[key] = Double(scalar.replacingOccurrences(of: ",", with: ".")) }
                }
                if let category = incoming["category"] as? String, GradeCategory(rawValue: category) == nil { incoming["category"] = "other" }
            }
            if fallback is PlannerTask, incoming["createdAt"] == nil { incoming["createdAt"] = "2000-01-01T00:00:00Z" }
            return try JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject: base.merging(incoming) { _, new in new }))
        }
        var book = currentBook
        var planner = PlannerData()
        book.entries = []; book.subjectWeights = [:]; book.subjectGradeKeys = [:]; book.targetGrades = [:]; book.dismissedExamIds = []
        for (key, value) in values.sorted(by: { $0.key < $1.key }) where isField(key) {
            if key.hasPrefix("g:") { book.entries.append(try decodeWithDefaults(GradeEntry(), value, id: String(key.dropFirst(2)))) }
            else if key == "gk:gradeKey" { book.gradeKey = try decode([Double].self, value) }
            else if key == "gk:defaultWeights" { book.defaultWeights = try decode([String: Double].self, value) }
            else if key.hasPrefix("gw:") { book.subjectWeights[String(key.dropFirst(3))] = try decode([String: Double].self, value) }
            else if key.hasPrefix("gg:") { book.subjectGradeKeys[String(key.dropFirst(3))] = try decode([Double].self, value) }
            else if key.hasPrefix("gt:") { book.targetGrades[String(key.dropFirst(3))] = try decode(Int.self, value) }
            else if key.hasPrefix("gd:"), let id = Int(key.dropFirst(3)) { book.dismissedExamIds.append(id) }
            else if key.hasPrefix("t:") { planner.todos.append(try decodeWithDefaults(PlannerTask(), value, id: String(key.dropFirst(2)))) }
            else if key.hasPrefix("n:") { planner.notes[String(key.dropFirst(2))] = try decode(String.self, value) }
            else if key.hasPrefix("h:"), let id = Int(key.dropFirst(2)) { planner.homeworkDone.append(id) }
        }
        return (book, planner)
    }
}
