import Foundation

/// Inhalt einer Sicherung (Noten und/oder Planer).
struct BackupContents: Equatable {
    var gradeBook: GradeBook?
    var planner: PlannerData?
    var itemCount: Int { (gradeBook?.entries.count ?? 0) + (planner?.todos.count ?? 0) + (planner?.notes.count ?? 0) }
}

/// Sicherungsdatei im Flutter-Format `units-backup` (lib/core/services/backup_codec.dart).
enum BackupCodec {
    static let format = "units-backup"
    static let version = 2
    enum BackupError: Error { case invalid }

    static func encode(book: GradeBook, planner: PlannerData, now: Date? = nil) throws -> String {
        let encoder = JSONEncoder()
        func object<T: Encodable>(_ value: T) throws -> Any { try JSONSerialization.jsonObject(with: encoder.encode(value)) }
        var root: [String: Any] = ["format": format, "version": version, "gradeBook": try object(book), "planner": try object(planner)]
        if let now { root["exportedAt"] = PlannerDates.string(now) }
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }

    /// Liest auch die reine Notenausgabe älterer Versionen; alles andere wirft `BackupError.invalid`.
    static func decode(_ raw: String) throws -> BackupContents {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        guard let root = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { throw BackupError.invalid }
        var contents = BackupContents()
        let rawBook = root["gradeBook"] as? [String: Any] ?? (root["entries"] is [Any] ? root : nil)
        if let rawBook {
            guard rawBook["entries"] is [Any] else { throw BackupError.invalid }
            contents.gradeBook = try book(rawBook)
        }
        if let rawPlanner = root["planner"] as? [String: Any] { contents.planner = try planner(rawPlanner) }
        guard contents.gradeBook != nil || contents.planner != nil else { throw BackupError.invalid }
        return contents
    }

    private static func json(_ value: Any) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed]), as: UTF8.self)
    }
    private static func numbers(_ value: Any?) -> [Double] { (value as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.doubleValue } }
    private static func weights(_ value: Any?) -> [String: Double] {
        (value as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.doubleValue }
    }

    private static func book(_ raw: [String: Any]) throws -> GradeBook {
        var book = GradeBook()
        for case let entry as [String: Any] in raw["entries"] as? [Any] ?? [] {
            guard let id = entry["id"] as? String, !id.isEmpty else { continue }
            book.entries.append(try ProfileSync.decodeWithDefaults(GradeEntry(), json(entry), id: id))
        }
        let key = numbers(raw["gradeKey"])
        if key.count == 4 { book.gradeKey = key }
        let defaults = weights(raw["defaultWeights"])
        if !defaults.isEmpty { book.defaultWeights = GradeBook.weights.merging(defaults) { _, new in new } }
        book.subjectWeights = (raw["subjectWeights"] as? [String: Any] ?? [:]).mapValues { weights($0) }
        book.subjectGradeKeys = (raw["subjectGradeKeys"] as? [String: Any] ?? [:]).mapValues { numbers($0) }.filter { $0.value.count == 4 }
        book.dismissedExamIds = (raw["dismissedExamIds"] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.intValue }
        book.targetGrades = (raw["targetGrades"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.intValue }
        return book
    }

    private static func planner(_ raw: [String: Any]) throws -> PlannerData {
        var data = PlannerData()
        for case let todo as [String: Any] in raw["todos"] as? [Any] ?? [] {
            guard let id = todo["id"] as? String, !id.isEmpty else { continue }
            data.todos.append(try ProfileSync.decodeWithDefaults(PlannerTask(), json(todo), id: id))
        }
        data.notes = (raw["notes"] as? [String: Any] ?? [:]).compactMapValues { $0 as? String }
        data.homeworkDone = (raw["homeworkDone"] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.intValue }
        return data
    }

    /// Die Sicherung gewinnt; Einstellungen des Bestands bleiben, sofern sie fehlen (wie `mergeGrades`).
    static func mergeGrades(_ current: GradeBook, _ imported: GradeBook) -> GradeBook {
        var book = current
        for entry in imported.entries {
            if let index = book.entries.firstIndex(where: { $0.id == entry.id }) { book.entries[index] = entry } else { book.entries.append(entry) }
        }
        book.gradeKey = imported.gradeKey
        book.defaultWeights = imported.defaultWeights
        book.subjectWeights.merge(imported.subjectWeights) { _, new in new }
        book.subjectGradeKeys.merge(imported.subjectGradeKeys) { _, new in new }
        book.dismissedExamIds = Array(Set(book.dismissedExamIds).union(imported.dismissedExamIds)).sorted()
        book.targetGrades.merge(imported.targetGrades) { _, new in new }
        return book
    }

    static func mergePlanner(_ current: PlannerData, _ imported: PlannerData) -> PlannerData {
        var data = current
        for task in imported.todos {
            if let index = data.todos.firstIndex(where: { $0.id == task.id }) { data.todos[index] = task } else { data.todos.append(task) }
        }
        data.notes.merge(imported.notes) { _, new in new }
        data.homeworkDone = Array(Set(data.homeworkDone).union(imported.homeworkDone)).sorted()
        return data
    }
}
