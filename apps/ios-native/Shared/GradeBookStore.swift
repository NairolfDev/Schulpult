import Foundation
import CryptoKit

enum GradeCategory: String, Codable, CaseIterable, Identifiable {
    case schoolwork, test, oral, participation, homework, project, other
    var id: String { rawValue }
    func label(_ language: String) -> String {
        let de = ["Schularbeit", "Test", "Mündlich", "Mitarbeit", "Hausübung", "Projekt", "Sonstiges"]
        let en = ["Schoolwork", "Test", "Oral", "Participation", "Homework", "Project", "Other"]
        let index = Self.allCases.firstIndex(of: self) ?? 6
        return language == "en" ? en[index] : de[index]
    }
}
struct GradeEntry: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var subject = ""
    var subjectLongName = ""
    var category: GradeCategory = .test
    var title = ""
    var date = ISO8601DateFormatter().string(from: Date())
    var examId: Int? = nil
    var estimateGrade: Double? = nil
    var estimatePercent: Double? = nil
    var actualGrade: Double? = nil
    var actualPercent: Double? = nil
    var status = "done"
    var source = "manual"
    var lastResultPromptDate: Int? = nil
    var note = ""
}
struct GradeBook: Codable, Equatable {
    static let weights: [String: Double] = ["schoolwork": 50, "test": 20, "oral": 10, "participation": 10, "homework": 5, "project": 5, "other": 5]
    var entries: [GradeEntry] = []
    var gradeKey: [Double] = [87.5, 75, 62.5, 50]
    var defaultWeights: [String: Double] = weights
    var subjectWeights: [String: [String: Double]] = [:]
    var subjectGradeKeys: [String: [Double]] = [:]
    var dismissedExamIds: [Int] = []
    var targetGrades: [String: Int] = [:]

    func key(for subject: String) -> [Double] {
        let key = subjectGradeKeys[subject] ?? gradeKey
        return key.count == 4 ? key : [87.5, 75, 62.5, 50]
    }

    func grade(_ value: Double?, percent: Double?, subject: String) -> Double? {
        value ?? percent.map { score in
            Double((key(for: subject).firstIndex(where: { score >= $0 }) ?? 4) + 1)
        }
    }

    func result(_ entry: GradeEntry) -> Double? {
        grade(entry.actualGrade, percent: entry.actualPercent, subject: entry.subject)
    }

    func estimate(_ entry: GradeEntry) -> Double? {
        grade(entry.estimateGrade, percent: entry.estimatePercent, subject: entry.subject)
    }

    func average(subject: String, adding probe: GradeEntry? = nil) -> Double? {
        var grouped: [GradeCategory: [Double]] = [:]
        for entry in entries + (probe.map { [$0] } ?? []) where entry.subject == subject && entry.status != "skipped" {
            if let grade = result(entry) { grouped[entry.category, default: []].append(grade) }
        }
        guard !grouped.isEmpty else { return nil }
        let weights = subjectWeights[subject] ?? defaultWeights
        var sum = 0.0, total = 0.0, unweighted = 0.0
        for (category, values) in grouped {
            let mean = values.reduce(0, +) / Double(values.count)
            let weight = max(0, weights[category.rawValue] ?? Self.weights[category.rawValue] ?? 0)
            sum += mean * weight; total += weight; unweighted += mean
        }
        return total > 0 ? sum / total : unweighted / Double(grouped.count)
    }
    struct Requirement: Equatable {
        let grade: Double
        let percent: Double
        let alreadySafe: Bool
    }

    /// Worst grade reaching the rounded target, using Flutter's strict half-grade limit.
    func requiredGrade(subject: String, target: Int, category: GradeCategory) -> Requirement? {
        func averageWith(_ grade: Double) -> Double {
            var probe = GradeEntry()
            probe.subject = subject
            probe.category = category
            probe.actualGrade = grade
            return average(subject: subject, adding: probe) ?? grade
        }
        let limit = Double(target) + 0.5 - 1e-9
        let atFive = averageWith(5)
        if atFive < limit { return Requirement(grade: 5, percent: 0, alreadySafe: true) }
        let atOne = averageWith(1)
        guard atOne < limit else { return nil }
        let grade = min(5, max(1, 1 + (limit - atOne) * 4 / (atFive - atOne)))
        let index = Int(grade.rounded(.down)) - 1
        return Requirement(grade: grade, percent: index < 4 ? key(for: subject)[index] : 0, alreadySafe: false)
    }
}
struct GradeBookStore {
    private let directory: URL
    init(directory: URL = URL.applicationSupportDirectory.appendingPathComponent("SchulpultGrades-v1", isDirectory: true)) { self.directory = directory }
    private func file(server: String, school: String, username: String) -> URL {
        let fields = [server.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), school.trimmingCharacters(in: .whitespacesAndNewlines), username.trimmingCharacters(in: .whitespacesAndNewlines)]
        let identity = fields.map { "\($0.utf8.count):\($0)" }.joined()
        let digest = SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(digest + ".json")
    }
    func load(server: String, school: String, username: String) throws -> GradeBook {
        try snapshot(server: server, school: school, username: username).value
    }
    func snapshot(server: String, school: String, username: String) throws -> ProfileSyncSnapshot<GradeBook> {
        let url = file(server: server, school: school, username: username)
        guard FileManager.default.fileExists(atPath: url.path) else { return .init(value: GradeBook()) }
        return try ProfileSyncSnapshot.decode(Data(contentsOf: url))
    }
    func save(_ book: GradeBook, server: String, school: String, username: String, recordEdits: Bool = true) throws {
        let current = try snapshot(server: server, school: school, username: username)
        var changes = current.editedAt
        if recordEdits {
            let before = try ProfileSync.values(book: current.value, planner: PlannerData())
            let after = try ProfileSync.values(book: book, planner: PlannerData())
            changes = ProfileSync.recordChanges(before: before, after: after, into: changes, now: Int64(Date().timeIntervalSince1970 * 1000))
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(ProfileSyncSnapshot(value: book, editedAt: changes))
        let target = file(server: server, school: school, username: username)
        #if os(iOS)
        var folder = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        try data.write(to: target, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: target, options: .atomic)
        #endif
    }
    func clear(server: String, school: String, username: String) throws {
        let url = file(server: server, school: school, username: username)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}
