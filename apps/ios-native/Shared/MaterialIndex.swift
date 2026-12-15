import Foundation

/// Kursnamen wie in Flutter (`parseSjCourse`, `subjectCodeFor`); Fixture `spec/fixtures/course_mapping.json`.
enum CourseNames {
    struct SchoolYearCourse: Equatable {
        let startYear: Int
        let klasse: String
        let rest: String
    }

    /// „SJ 26/27 5B DBI“: Schuljahr 2026/27, Klasse 5B, Rest „DBI“. `nil` für alle anderen Namen.
    static func parse(_ name: String) -> SchoolYearCourse? {
        let pattern = #"^SJ\s*(\d{2})\s*/\s*(\d{2})\s+(\S+)\s+(.+)$"#
        let text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        func group(_ index: Int) -> String? { Range(match.range(at: index), in: text).map { String(text[$0]) } }
        guard let year = group(1).flatMap({ Int($0) }), let klasse = group(3), let rest = group(4) else { return nil }
        return SchoolYearCourse(startYear: 2000 + year, klasse: klasse, rest: rest.trimmingCharacters(in: .whitespaces))
    }

    /// Das Schuljahr beginnt am 1. September.
    static func schoolYearStart(_ now: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> Int {
        let parts = calendar.dateComponents([.year, .month], from: now)
        return (parts.month ?? 1) >= 9 ? (parts.year ?? 0) : (parts.year ?? 0) - 1
    }

    /// Vergangenes Schuljahr; Kurse ohne „SJ yy/yy“ gelten nie als vergangen.
    static func isPast(_ name: String, now: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> Bool {
        guard let course = parse(name) else { return false }
        return course.startYear < schoolYearStart(now, calendar: calendar)
    }

    /// WebUntis-Fachkürzel eines Kurses. `longNames` bildet Kürzel in Großbuchstaben auf Langnamen ab.
    static func subjectCode(for courseName: String, longNames: [String: String]) -> String? {
        guard !longNames.isEmpty else { return nil }
        let rest = parse(courseName)?.rest ?? courseName
        let words = rest.components(separatedBy: CharacterSet(charactersIn: " \t\n-_/,()")).filter { !$0.isEmpty }
        let first = words.first ?? ""
        if longNames[first.uppercased()] != nil { return first.uppercased() }
        for word in words.dropFirst() where word.count >= 3 && longNames[word.uppercased()] != nil { return word.uppercased() }
        let lower = courseName.lowercased()
        let firstLower = first.lowercased()
        for (code, value) in longNames.sorted(by: { $0.key < $1.key }) {
            let long = value.trimmingCharacters(in: .whitespaces).lowercased()
            if long.count < 4 { continue }
            let pattern = "(^|[^a-zäöüß])" + NSRegularExpression.escapedPattern(for: long) + "($|[^a-zäöüß])"
            if lower.range(of: pattern, options: .regularExpression) != nil { return code }
            let longFirst = long.components(separatedBy: CharacterSet(charactersIn: " \t\n-_/,.()")).first ?? ""
            if longFirst.count >= 4 && longFirst == firstLower { return code }
        }
        return nil
    }
}

/// Eine Datei oder ein Link aus einem Kurs (Datei, Ordnerinhalt oder Link-Aktivität).
struct CourseMaterial: Identifiable, Equatable {
    let courseID: Int
    let moduleID: Int
    /// `resource`, `folder` oder `url`.
    let module: String
    let name: String
    /// „Kurs · Abschnitt · Ordner › Unterordner“.
    let subtitle: String
    var file: SchoolCourseFile?
    var link: String?
    var pageURL: String?

    var modified: Date? { file?.modified.map { Date(timeIntervalSince1970: TimeInterval($0)) } }
    var id: String { file == nil ? "l\(moduleID)" : "f\(moduleID)\(file?.path ?? "")\(name)\(file?.url ?? "")" }

    /// Was der Browser öffnet: das Linkziel nur, wenn es eine Webadresse ist, sonst die Seite der Aktivität.
    var webLink: URL? { Self.webURL(link) ?? Self.webURL(pageURL) }

    static func webURL(_ raw: String?) -> URL? {
        guard let raw, let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http", url.host?.isEmpty == false else { return nil }
        return url
    }
}

enum MaterialIndex {
    /// Dateien und Links der Kurse eines Fachs, neueste zuerst, ohne Datum (Links) zuletzt.
    static func materials(courses: [SchoolCourse], contents: [Int: [SchoolCourseSection]]) -> [CourseMaterial] {
        var out: [CourseMaterial] = []
        for course in courses {
            let courseLabel = courses.count > 1 ? (CourseNames.parse(course.title)?.rest ?? course.title) : nil
            func subtitle(_ parts: [String]) -> String {
                ([courseLabel].compactMap { $0 } + parts.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }).joined(separator: " · ")
            }
            for section in contents[course.id] ?? [] {
                for activity in section.activities {
                    func entry(_ name: String, _ sub: String, file: SchoolCourseFile? = nil, link: String? = nil) -> CourseMaterial {
                        CourseMaterial(courseID: course.id, moduleID: activity.id, module: activity.module ?? "", name: name, subtitle: sub,
                                       file: file, link: link, pageURL: activity.pageURL)
                    }
                    switch activity.module ?? "" {
                    case "resource":
                        // Die erste Datei ist die Hauptdatei.
                        if let file = activity.files?.first { out.append(entry(activity.name, subtitle([section.name]), file: file)) }
                    case "folder":
                        for file in activity.files ?? [] {
                            let sub = (file.path ?? "").split(separator: "/").map(String.init)
                            out.append(entry(file.name, subtitle([section.name, ([activity.name] + sub).joined(separator: " › ")]), file: file))
                        }
                    case "url":
                        if let link = activity.link, !link.isEmpty { out.append(entry(activity.name, subtitle([section.name]), link: link)) }
                    default: break
                    }
                }
            }
        }
        return out.sorted { a, b in
            let x = a.modified ?? .distantPast, y = b.modified ?? .distantPast
            return x != y ? x > y : a.name.lowercased() < b.name.lowercased()
        }
    }

    struct Groups {
        /// Fachkürzel mit ihren Kursen des laufenden Schuljahrs, nach Bezeichnung sortiert.
        var subjects: [(code: String, courses: [SchoolCourse])]
        /// Kurse ohne Fach.
        var others: [SchoolCourse]
    }

    /// Kurse des laufenden Schuljahrs nach Fach gruppiert (Kurse ohne „SJ yy/yy“ zählen immer als laufend).
    static func group(_ courses: [SchoolCourse], longNames: [String: String], now: Date) -> Groups {
        var byCode: [String: [SchoolCourse]] = [:]
        var others: [SchoolCourse] = []
        for course in courses where !CourseNames.isPast(course.title, now: now) {
            if let code = CourseNames.subjectCode(for: course.title, longNames: longNames) { byCode[code, default: []].append(course) }
            else { others.append(course) }
        }
        let subjects = byCode.map { (code: $0.key, courses: $0.value) }
            .sorted { label($0.code, longNames).lowercased() < label($1.code, longNames).lowercased() }
        return Groups(subjects: subjects, others: others)
    }

    /// „Datenbanken (DBI)“ bzw. das Kürzel allein.
    static func label(_ code: String, _ longNames: [String: String]) -> String {
        let long = (longNames[code.uppercased()] ?? "").trimmingCharacters(in: .whitespaces)
        return long.isEmpty ? code.uppercased() : "\(long) (\(code.uppercased()))"
    }
}

extension MaterialIndex {
    /// Fachkürzel (Großbuchstaben) mit Langnamen aus dem JSON-RPC-Ergebnis von `getSubjects`.
    static func longNames(from result: Any?) -> [String: String] {
        var names: [String: String] = [:]
        for row in result as? [[String: Any]] ?? [] {
            let code = (row["name"] as? String ?? "").trimmingCharacters(in: .whitespaces).uppercased()
            if !code.isEmpty { names[code] = row["longName"] as? String ?? row["longname"] as? String ?? "" }
        }
        return names
    }
}
