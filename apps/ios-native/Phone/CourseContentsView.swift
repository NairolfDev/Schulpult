import SwiftUI

/// Ein Kurs mit allen Abschnitten und Aktivitäten.
struct CourseContentsView: View {
    @Environment(SchoolData.self) private var data
    let course: SchoolCourse
    let language: String
    let cacheScope: EduvidualCache.Scope?
    /// Häkchen, die hier gesetzt wurden; sie gelten sofort.
    @State private var ticks: [Int: Bool] = [:]
    @State private var ticking = Set<Int>()
    @State private var tickFailed: Int?
    @State private var revision = 0

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        EduvidualReadView(language: language, resource: "contents-\(course.id)", refreshRevision: revision, fetch: { [client = data.client, id = course.id] in
            try await client.eduvidualContents(courseID: id)
        }) { sections in
            Section(tr("Aktivitäten", "Activities")) {
                NavigationLink(tr("Noten", "Grades")) {
                    MoodleGradesView(courseID: course.id, language: language)
                }
                NavigationLink(tr("Aufgaben", "Assignments")) { activityList("assignment") }
                NavigationLink(tr("Foren", "Forums")) { activityList("forum") }
                NavigationLink(tr("Tests", "Quizzes")) { activityList("quiz") }
            }
            if let sections { contents(ticks.reduce(sections) { $0.ticking($1.key, done: $1.value) }) }
        }.navigationTitle(course.title)
    }

    @ViewBuilder private func contents(_ sections: [SchoolCourseSection]) -> some View {
        if sections.isEmpty { Text(tr("Keine Kursinhalte gefunden.", "No course contents found.")).foregroundStyle(Theme.textSecondary) }
        let progress = CourseProgress(sections)
        if progress.total > 0 {
            Section(tr("Fortschritt", "Progress")) {
                ProgressView(value: progress.fraction) {
                    Text(tr("\(progress.done) von \(progress.total) Aktivitäten abgeschlossen", "\(progress.done) of \(progress.total) activities completed"))
                }.tint(Theme.accent)
            }
        }
        ForEach(sections) { section in
            Section(section.name) {
                if let hint = section.hint {
                    Label(hint.isEmpty ? tr("Dieser Abschnitt ist noch gesperrt.", "This section is still locked.") : hint, systemImage: "lock").foregroundStyle(Theme.textSecondary)
                }
                CourseSnippet(html: section.summary)
                if section.activities.isEmpty, section.hint == nil { Text(tr("Keine Aktivitäten.", "No activities.")).foregroundStyle(Theme.textSecondary) }
                ForEach(section.activities) { activity in
                    CourseActivityRow(activity: activity, courseID: course.id, language: language, cacheScope: cacheScope,
                                      busy: ticking.contains(activity.id), failed: tickFailed == activity.id) { done in
                        Task { await tick(activity.id, done) }
                    }
                }
            }
        }
    }

    private func activityList(_ kind: String) -> some View {
        MoodleListView(courseID: course.id, language: language, kind: kind, cacheScope: cacheScope)
    }

    /// Das Häkchen ist sofort sichtbar; lehnt Eduvidual ab oder fehlt das Netz, geht es zurück und der Stand wird neu gelesen.
    private func tick(_ id: Int, _ done: Bool) async {
        guard ticking.insert(id).inserted else { return }
        defer { ticking.remove(id) }
        let before = ticks[id]
        ticks[id] = done
        tickFailed = nil
        do {
            try await data.client.tickActivity(id, done: done)
            await data.saveTick(id, done: done, courseID: course.id)
        } catch {
            ticks[id] = before
            tickFailed = id
            revision += 1
        }
    }
}

/// Kurzer HTML-Text (Einleitung, Textfeld) als Klartext mit Links.
struct CourseSnippet: View {
    let html: String?
    var lines: Int? = nil

    var body: some View {
        let text = UntisMessages.plainText(html ?? "")
        if !text.isEmpty {
            Text(UntisMessageDetailView.linked(text)).font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary).lineLimit(lines)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Eine Aktivität: Name, Beschreibung, Dateien, Häkchen und die passende Ansicht.
struct CourseActivityRow: View {
    @Environment(SchoolData.self) private var data
    let activity: SchoolCourseActivity
    let courseID: Int
    let language: String
    let cacheScope: EduvidualCache.Scope?
    let busy: Bool
    let failed: Bool
    let onTick: (Bool) -> Void

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    private var opens: ActivityOpen { activity.opens(offered: data.offered) }
    private var instance: Int { activity.instance ?? 0 }

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                header
                if opens != .text { CourseSnippet(html: activity.text, lines: 4) }
                if opens == .locked || activity.hint != nil {
                    Text(activity.hint ?? tr("Noch gesperrt.", "Still locked.")).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                }
                if failed {
                    Text(tr("Das Häkchen wurde nicht gespeichert.", "The tick was not saved.")).font(Theme.font(.caption)).foregroundStyle(Theme.cancelled)
                }
            }
            tick
        }
        if ![.locked, .page, .book].contains(opens) {
            ForEach(activity.files ?? []) { file in MaterialFileRow(file: file, scope: cacheScope, language: language) }
        }
    }

    @ViewBuilder private var header: some View {
        switch opens {
        case .text: CourseSnippet(html: activity.text ?? activity.name)
        case .locked: label("lock").foregroundStyle(Theme.textSecondary)
        case .files: label("folder")
        case .link:
            if let url = CourseMaterial.webURL(activity.link) ?? CourseMaterial.webURL(activity.pageURL) {
                Link(destination: url) { label("link") }.buttonStyle(.borderless)
            } else { browserLink }
        case .web: browserLink
        default: NavigationLink { page } label: { label(symbol) }
        }
    }

    private var browserLink: some View {
        NavigationLink { EduvidualBrowserView(title: activity.name, url: activity.browserURL, language: language) } label: {
            VStack(alignment: .leading, spacing: 2) {
                label("globe")
                Text(tr("Öffnet auf Eduvidual", "Opens on Eduvidual")).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func label(_ symbol: String) -> some View { Label(activity.name, systemImage: symbol) }

    private var symbol: String {
        switch opens {
        case .assign: return "square.and.pencil"
        case .forum: return "bubble.left.and.bubble.right"
        case .quiz: return "questionmark.circle"
        case .book, .glossary, .wiki: return "book"
        case .choice, .feedback: return "checklist"
        default: return "doc.text"
        }
    }

    @ViewBuilder private var page: some View {
        switch opens {
        case .assign:
            MoodleSubmissionView(item: MoodleItem(id: instance, title: activity.name, detail: "", kind: "assignment"), courseID: courseID,
                                 language: language, cacheScope: cacheScope)
        case .forum: MoodleListView(courseID: courseID, language: language, kind: "discussion", cacheScope: cacheScope, parentID: instance)
        case .quiz: QuizStartView(courseID: courseID, instance: instance, title: activity.name, language: language, scope: cacheScope)
        case .book: CourseBookView(activity: activity, language: language)
        case .choice: CourseChoiceView(activity: activity, courseID: courseID, language: language)
        case .feedback: CourseFeedbackView(activity: activity, language: language)
        case .glossary: texts { [client = data.client, id = instance] in try await client.courseGlossary(id) }
        case .wiki: texts { [client = data.client, id = instance] in try await client.courseWiki(id) }
        default: texts { [client = data.client, id = instance, courseID = courseID] in try await client.coursePage(courseID: courseID, instance: id) }
        }
    }

    private func texts(_ fetch: @escaping @Sendable () async throws -> [CourseText]) -> some View {
        CourseTextsView(title: activity.name, resource: "\(opens.rawValue)-\(instance)", language: language, browser: activity.browserURL, fetch: fetch)
    }

    @ViewBuilder private var tick: some View {
        if let done = activity.done {
            let manual = activity.tick == .manual && data.offers("core_completion_update_activity_completion_status_manually")
            let text = done ? tr("Abgeschlossen", "Completed") : tr("Offen", "Open")
            let mark = Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: 20))
                .foregroundStyle(done ? Theme.success : Theme.textSecondary).frame(width: 44, height: 44)
            if manual {
                Button { Haptics.tap(); onTick(!done) } label: { mark.contentShape(Rectangle()) }
                    .buttonStyle(.borderless).disabled(busy)
                    .accessibilityLabel(tr("\(activity.name) abhaken", "Tick \(activity.name)")).accessibilityValue(text)
            } else { mark.accessibilityLabel(text) }
        }
    }
}
