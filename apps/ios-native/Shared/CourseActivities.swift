import Foundation

/// Womit eine Kursaktivität geöffnet wird.
enum ActivityOpen: String, Sendable {
    case assign, forum, quiz, page, book, glossary, wiki, choice, feedback, files, link, text, web, locked

    /// Ohne diese Funktionen bietet Eduvidual die Ansicht in der App nicht an; dann öffnet der Browser.
    var functions: [String] {
        switch self {
        case .page: return ["mod_page_get_pages_by_courses"]
        case .glossary: return ["mod_glossary_get_entries_by_letter"]
        case .wiki: return ["mod_wiki_get_subwiki_pages"]
        case .choice: return ["mod_choice_get_choice_options"]
        case .feedback: return ["mod_feedback_get_feedback_access_information"]
        default: return []
        }
    }
}

enum ActivityTick: String, Sendable { case none, manual, auto }

enum EduvidualSite {
    static let address = "https://www.eduvidual.at"

    /// Seite einer Aktivität, nie mit Token und nie auf einem fremden Host.
    static func activity(_ module: String?, id: Int) -> URL {
        let known = (module ?? "").range(of: "^[a-z0-9_]+$", options: .regularExpression) != nil
        return URL(string: known ? "\(address)/mod/\(module ?? "")/view.php?id=\(id)" : "\(address)/my/courses.php")!
    }

    static func attempt(_ id: Int, page: Int) -> URL { URL(string: "\(address)/mod/quiz/attempt.php?attempt=\(id)&page=\(page)")! }

    /// Nur das eigene Eduvidual über HTTPS.
    static func isOwn(_ url: URL?) -> Bool {
        guard let url, url.scheme?.lowercased() == "https", url.user == nil, url.password == nil, url.port == nil || url.port == 443,
              let host = url.host?.lowercased() else { return false }
        return host == "www.eduvidual.at" || host == "eduvidual.at"
    }
}

extension SchoolCourseActivity {
    var opens: ActivityOpen {
        if visible == false { return .locked }
        switch module ?? "" {
        case "label": return .text
        case "resource", "folder": return .files
        case "url": return .link
        case "book": return .book
        case "assign", "forum", "quiz", "page", "glossary", "wiki", "choice", "feedback":
            // Ältere Zwischenspeicher kennen die Nummer der Aktivität noch nicht.
            return (instance ?? 0) > 0 ? ActivityOpen(rawValue: module ?? "") ?? .web : .web
        default: return .web
        }
    }

    /// Wie `opens`, aber nur mit dem, was dieses Eduvidual anbietet.
    func opens(offered: Set<String>) -> ActivityOpen {
        let wanted = opens
        return wanted.functions.allSatisfy(offered.contains) ? wanted : .web
    }

    var tick: ActivityTick {
        if visible == false { return .none }
        switch tracking { case 1: return .manual; case 2: return .auto; default: return .none }
    }

    /// Nur bei Aktivitäten mit Abschlussverfolgung. Wie `CourseProgress`: erledigt, bestanden und nicht bestanden sind abgeschlossen.
    var done: Bool? { tick == .none ? nil : (1...3).contains(state ?? 0) }

    var browserURL: URL { EduvidualSite.activity(module, id: id) }
}

extension Array where Element == SchoolCourseSection {
    /// Häkchen sofort setzen; bei einem Fehler nimmt derselbe Aufruf es zurück.
    func ticking(_ activity: Int, done: Bool) -> [SchoolCourseSection] {
        map { section in
            var next = section
            for index in next.activities.indices where next.activities[index].id == activity { next.activities[index].state = done ? 1 : 0 }
            return next
        }
    }
}

/// Überschrift und HTML einer Seite, eines Wiki- oder Glossareintrags.
struct CourseText: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    let title: String
    let html: String
}

struct ChoiceOption: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    let text: String
    let selectable: Bool
    let checked: Bool
    let count: Int
}

struct ChoiceDetail: Codable, Equatable, Sendable {
    var options: [ChoiceOption]
    var intro = ""
    var multiple = false
    /// Antwort nach dem Absenden änderbar.
    var canUpdate = false
    /// Text und Stimmen; `nil`, solange die Lehrkraft sie nicht zeigt.
    var results: [ChoiceResult]? = nil

    var answered: Bool { options.contains(where: \.checked) }

    func isValid(_ selection: Set<Int>) -> Bool {
        let open = Set(options.filter { $0.selectable }.map(\.id))
        return !selection.isEmpty && selection.isSubset(of: open) && (multiple || selection.count == 1) && (!answered || canUpdate)
    }

    static func fields(choice: Int, selection: Set<Int>) -> [String: String] {
        var fields = ["choiceid": String(choice)]
        for (index, id) in selection.sorted().enumerated() { fields["responses[\(index)]"] = String(id) }
        return fields
    }
}

struct ChoiceResult: Codable, Equatable, Sendable {
    let text: String
    let count: Int
}

struct FeedbackQuestion: Codable, Equatable, Sendable {
    let title: String
    let options: [String]
}

struct FeedbackDetail: Codable, Equatable, Sendable {
    var open = false
    var canSubmit = false
    var submitted = false
    var anonymous = false
    var questions: [FeedbackQuestion] = []
}

/// Leser für die Inhalte einzelner Kursaktivitäten.
enum CourseModels {
    /// Kapitel aus dem Inhaltsverzeichnis (`structure`) und den Dateien des Moduls.
    static func chapters(_ contents: Any?, files: [SchoolCourseFile]) -> [CourseChapter] {
        var names: [(key: String, title: String)] = []
        func walk(_ entries: Any?) {
            for entry in Loose.rows(entries) {
                let key = Loose.text(entry["href"]).split(separator: "/").first.map(String.init) ?? ""
                if !key.isEmpty { names.append((key, Loose.plain(entry["title"]))) }
                walk(entry["subitems"])
            }
        }
        let toc = Loose.text(Loose.rows(contents).first { $0["type"] as? String == "content" }?["content"])
        walk(try? JSONSerialization.jsonObject(with: Data(toc.utf8)))
        let found = files.filter { $0.name == "index.html" }.map { file -> (at: Int, chapter: CourseChapter) in
            let key = (file.path ?? "").split(separator: "/").first.map(String.init) ?? ""
            let at = names.firstIndex { $0.key == key }
            let title = at.map { names[$0].title } ?? ""
            return (at ?? Int.max, CourseChapter(title: title.isEmpty ? key : title, file: file))
        }
        return found.enumerated().sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }.map { $0.element.chapter }
    }

    static func page(_ data: Data, instance: Int) throws -> CourseText {
        guard let row = try Loose.moodle(data, "pages").first(where: { Loose.int($0["id"]) == instance }) else { throw Loose.ParseError.invalidResponse }
        return CourseText(id: instance, title: Loose.plain(row["name"]), html: Loose.text(row["content"]))
    }

    static func glossary(_ data: Data) throws -> (entries: [CourseText], total: Int) {
        let entries = try Loose.moodle(data, "entries").map {
            CourseText(id: Loose.int($0["id"]), title: Loose.plain($0["concept"]), html: Loose.text($0["definition"]))
        }
        return (entries, Loose.int(try Loose.moodle(data)["count"]))
    }

    static func wiki(_ data: Data) throws -> [CourseText] {
        try Loose.moodle(data, "pages").map {
            CourseText(id: Loose.int($0["id"]), title: Loose.plain($0["title"]), html: Loose.text($0["cachedcontent"]))
        }
    }

    static func choiceOptions(_ data: Data) throws -> [ChoiceOption] {
        try Loose.moodle(data, "options").map {
            ChoiceOption(id: Loose.int($0["id"]), text: Loose.plain($0["text"]), selectable: Loose.bool($0["disabled"]) != true,
                         checked: Loose.bool($0["checked"]) == true, count: max(0, Loose.int($0["countanswers"])))
        }
    }

    /// Einleitung und Regeln aus `mod_choice_get_choices_by_courses`.
    static func choiceRules(_ data: Data, instance: Int, into detail: inout ChoiceDetail) throws {
        guard let row = try Loose.moodle(data, "choices").first(where: { Loose.int($0["id"]) == instance }) else { return }
        detail.intro = Loose.plain(row["intro"])
        detail.multiple = Loose.bool(row["allowmultiple"]) == true
        detail.canUpdate = Loose.bool(row["allowupdate"]) == true
    }

    static func choiceResults(_ data: Data) throws -> [ChoiceResult] {
        try Loose.moodle(data, "options").filter { Loose.int($0["id"]) > 0 }.map {
            ChoiceResult(text: Loose.plain($0["text"]), count: max(0, Loose.int($0["numberofuser"])))
        }
    }

    static func feedbackAccess(_ data: Data) throws -> FeedbackDetail {
        let row = try Loose.moodle(data)
        return FeedbackDetail(open: Loose.bool(row["isopen"]) == true, canSubmit: Loose.bool(row["cansubmit"]) == true,
                              submitted: Loose.bool(row["isalreadysubmitted"]) == true, anonymous: Loose.bool(row["isanonymous"]) == true)
    }

    static func feedbackPage(_ data: Data) throws -> (questions: [FeedbackQuestion], more: Bool) {
        let questions = try Loose.moodle(data, "items").compactMap { row -> FeedbackQuestion? in
            let kind = Loose.text(row["typ"]), presentation = Loose.text(row["presentation"])
            if kind == "label" {
                let text = Loose.plain(presentation)
                return text.isEmpty ? nil : FeedbackQuestion(title: text, options: [])
            }
            let title = Loose.plain(row["name"])
            guard !title.isEmpty else { return nil }
            var options: [String] = []
            if kind.hasPrefix("multichoice") {
                // „r>>>>>Ja|Nein<<<<<1“, bei bewerteten Fragen „3####Gut“.
                let list = (presentation.components(separatedBy: ">>>>>").last ?? "").components(separatedBy: "<<<<<").first ?? ""
                options = list.split(separator: "|").map { Loose.plain($0.components(separatedBy: "####").last) }.filter { !$0.isEmpty }
            }
            return FeedbackQuestion(title: title, options: options)
        }
        return (questions, Loose.bool(try Loose.moodle(data)["hasnextpage"]) == true)
    }

    /// Ergebnis von `core_completion_update_activity_completion_status_manually`.
    static func validateTick(_ data: Data) throws {
        guard Loose.bool(try Loose.moodle(data)["status"]) == true else { throw Loose.ParseError.invalidResponse }
    }

    /// Ältere Diskussionen anhängen, ohne Doppelte.
    static func append(_ older: [MoodleItem], to shown: [MoodleItem]) -> [MoodleItem] {
        let known = Set(shown.map(\.id))
        return shown + older.filter { !known.contains($0.id) }
    }
}
