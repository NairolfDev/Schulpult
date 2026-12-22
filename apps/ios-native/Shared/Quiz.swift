import Foundation

/// Ein Antwortfeld, wie `assets/quiz/form.js` es liest.
struct QuizField: Codable, Hashable, Sendable {
    let name: String
    let value: String
}

struct QuizInfo: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    let module: Int
    let title: String
    let intro: String
    let opens: Date?
    let closes: Date?
    /// Sekunden; 0 ohne Limit.
    let timeLimit: Int
    /// 0: unbegrenzt.
    let maxAttempts: Int
    let maxGrade: Double
    /// Kein Zurück zu früheren Seiten.
    let sequential: Bool

    var timeLimitMinutes: Int? { timeLimit > 0 ? (timeLimit + 59) / 60 : nil }
}

struct QuizAttempt: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    let number: Int
    let state: String
    let started: Date?
    let finished: Date?
    let points: Double?
    let page: Int

    /// `overdue`: Die Zeit ist um, abgeben geht noch.
    var isOpen: Bool { state == "inprogress" || state == "overdue" }
}

/// Wo ein Test bearbeitet wird.
enum QuizGate: String, Equatable, Sendable {
    case app, browser, blocked

    static let nativeTypes: Set<String> = ["multichoice", "truefalse", "shortanswer", "numerical", "calculated", "calculatedsimple", "calculatedmulti",
                                           "match", "randomsamatch", "essay", "gapselect", "multianswer", "description"]
    static let nativeRules: Set<String> = ["quizaccess_numattempts", "quizaccess_openclosedate", "quizaccess_timelimit", "quizaccess_delaybetweenattempts",
                                           "quizaccess_password", "quizaccess_ipaddress", "quizaccess_offlineattempts"]
    /// Alles, was die App für einen Versuch braucht.
    static let functions = ["mod_quiz_get_quiz_access_information", "mod_quiz_get_quiz_required_qtypes", "mod_quiz_get_user_attempts",
                            "mod_quiz_start_attempt", "mod_quiz_get_attempt_access_information", "mod_quiz_get_attempt_data", "mod_quiz_save_attempt",
                            "mod_quiz_process_attempt", "mod_quiz_get_attempt_summary"]

    /// Ohne bekannte Fragetypen ist nicht sicher, dass die App alle kann: dann Browser.
    static func of(types: [String], rules: [String], can: Bool, prevent: [String]) -> QuizGate {
        guard can, prevent.isEmpty else { return .blocked }
        return !types.isEmpty && nativeTypes.isSuperset(of: types) && nativeRules.isSuperset(of: rules) ? .app : .browser
    }
}

struct QuizAccess: Equatable, Sendable {
    let can: Bool
    let prevent: [String]
    let rules: [String]
    /// Regeln in der Sprache der Schule, z. B. „Zeitbegrenzung: 15 Minuten“.
    let descriptions: [String]

    var needsPassword: Bool { rules.contains("quizaccess_password") }
}

struct QuizQuestion: Codable, Equatable, Sendable {
    let slot: Int
    let number: String
    let type: String
    let html: String
    let status: String
    let blocked: Bool

    var isNative: Bool { QuizGate.nativeTypes.contains(type) && !blocked }
}

struct QuizPage: Equatable, Sendable {
    let attempt: QuizAttempt
    let page: Int
    /// −1: letzte Seite.
    let next: Int
    let questions: [QuizQuestion]
}

struct QuizSummaryRow: Equatable, Identifiable, Sendable {
    let id: Int
    let number: String
    let page: Int
    let status: String
    let open: Bool
}

struct QuizReview: Codable, Equatable, Sendable {
    let grade: String
    /// Überschrift und Text, z. B. Gesamtfeedback.
    let notes: [CourseText]
    let questions: [QuizQuestion]
}

enum QuizModels {
    static func quizzes(_ data: Data) throws -> [QuizInfo] {
        try Loose.moodle(data, "quizzes").compactMap { row -> QuizInfo? in
            let id = Loose.int(row["id"])
            guard id > 0 else { return nil }
            return QuizInfo(id: id, module: Loose.int(row["coursemodule"]), title: Loose.plain(row["name"]), intro: Loose.plain(row["intro"]),
                            opens: Loose.time(row["timeopen"]), closes: Loose.time(row["timeclose"]), timeLimit: max(0, Loose.int(row["timelimit"])),
                            maxAttempts: max(0, Loose.int(row["attempts"])), maxGrade: row["grade"] as? Double ?? 0,
                            sequential: Loose.text(row["navmethod"]) == "sequential")
        }
    }

    static func attempt(_ row: [String: Any]) -> QuizAttempt? {
        let number = Loose.int(row["attempt"])
        guard number > 0 else { return nil }
        return QuizAttempt(id: Loose.int(row["id"]), number: number, state: Loose.text(row["state"]), started: Loose.time(row["timestart"]),
                           finished: Loose.time(row["timefinish"]), points: row["sumgrades"] as? Double, page: max(0, Loose.int(row["currentpage"])))
    }

    static func attempts(_ data: Data) throws -> [QuizAttempt] {
        try Loose.moodle(data, "attempts").compactMap(attempt).sorted { $0.number < $1.number }
    }

    static func access(_ data: Data) throws -> QuizAccess {
        let row = try Loose.moodle(data)
        func texts(_ key: String) -> [String] { (row[key] as? [Any] ?? []).map { Loose.plain($0) }.filter { !$0.isEmpty } }
        guard let can = Loose.bool(row["canattempt"]) else { throw Loose.ParseError.invalidResponse }
        return QuizAccess(can: can, prevent: texts("preventaccessreasons"), rules: texts("activerulenames"), descriptions: texts("accessrules"))
    }

    static func types(_ data: Data) throws -> [String] {
        guard let list = try Loose.moodle(data)["questiontypes"] as? [Any] else { throw Loose.ParseError.invalidResponse }
        return list.map { Loose.text($0) }
    }

    static func started(_ data: Data) throws -> QuizAttempt {
        guard let row = try Loose.moodle(data)["attempt"] as? [String: Any], let attempt = attempt(row), attempt.id > 0 else { throw Loose.ParseError.invalidResponse }
        return attempt
    }

    static func questions(_ rows: [[String: Any]]) -> [QuizQuestion] {
        rows.map {
            QuizQuestion(slot: Loose.int($0["slot"]), number: Loose.text($0["questionnumber"] ?? $0["number"]), type: Loose.text($0["type"]),
                         html: Loose.text($0["html"]), status: Loose.plain($0["status"]), blocked: Loose.bool($0["blockedbyprevious"]) == true)
        }
    }

    static func page(_ data: Data, page: Int) throws -> QuizPage {
        let row = try Loose.moodle(data)
        return QuizPage(attempt: try started(data), page: page, next: row["nextpage"] as? NSNumber == nil ? -1 : Loose.int(row["nextpage"]),
                        questions: questions(try Loose.moodle(data, "questions")))
    }

    /// Zustände aus Moodle: `todo` unbeantwortet, `invalid` unvollständig.
    static func summary(_ data: Data) throws -> [QuizSummaryRow] {
        try Loose.moodle(data, "questions").filter { Loose.text($0["type"]) != "description" }.map {
            QuizSummaryRow(id: Loose.int($0["slot"]), number: Loose.text($0["questionnumber"] ?? $0["number"]), page: max(0, Loose.int($0["page"])),
                           status: Loose.plain($0["status"]), open: ["todo", "invalid"].contains(Loose.text($0["state"])))
        }
    }

    /// Zeit des Servers aus der Kopfzeile `Date`.
    static func serverTime(_ header: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return formatter.date(from: header)
    }

    /// Ende laut Server; `nil` ohne Limit.
    static func endTime(_ data: Data) throws -> Date? { Loose.time(try Loose.moodle(data)["endtime"]) }

    static func validateSaved(_ data: Data) throws {
        guard Loose.bool(try Loose.moodle(data)["status"]) == true else { throw MoodleRejection(code: "notsaved", message: "") }
    }

    static func processed(_ data: Data) throws -> String {
        let state = Loose.text(try Loose.moodle(data)["state"])
        guard !state.isEmpty else { throw Loose.ParseError.invalidResponse }
        return state
    }

    static func review(_ data: Data) throws -> QuizReview {
        let row = try Loose.moodle(data)
        let notes = Loose.rows(row["additionaldata"]).enumerated().map {
            CourseText(id: $0.offset, title: Loose.plain($0.element["title"]), html: Loose.plain($0.element["content"]))
        }.filter { !$0.html.isEmpty }
        return QuizReview(grade: Loose.plain(row["grade"]), notes: notes, questions: questions(try Loose.moodle(data, "questions")))
    }

    // MARK: Felder der Anfragen

    /// Das Passwort des Tests steht nur in der einzelnen Anfrage und wird nie gespeichert.
    static func preflight(_ password: String?) -> [String: String] {
        guard let password, !password.isEmpty else { return [:] }
        return ["preflightdata[0][name]": "quizpassword", "preflightdata[0][value]": password]
    }

    static func saveFields(attempt: Int, answers: [QuizField], password: String?) -> [String: String] {
        var fields = preflight(password)
        fields["attemptid"] = String(attempt)
        for (index, field) in answers.enumerated() {
            fields["data[\(index)][name]"] = field.name
            fields["data[\(index)][value]"] = field.value
        }
        return fields
    }

    static func processFields(attempt: Int, answers: [QuizField], finish: Bool, timeUp: Bool, password: String?) -> [String: String] {
        var fields = saveFields(attempt: attempt, answers: answers, password: password)
        fields["finishattempt"] = finish ? "1" : "0"
        fields["timeup"] = timeUp ? "1" : "0"
        return fields
    }
}
