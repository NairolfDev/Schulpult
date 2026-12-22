import SwiftUI

/// Anmeldung bei Eduvidual: mit Passwort oder im Browser (für Schulen mit eigener Anmeldung).
struct EduvidualLoginSection: View {
    let language: String
    @Binding var username: String
    @Binding var password: String
    @Binding var remember: Bool
    let busy: Bool
    let onConnect: () -> Void
    let onBrowser: () -> Void
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        Section {
            Text(tr("Melde dich bei eduvidual an, um deine Kurse zu laden.", "Sign in to eduvidual to load your courses."))
                .foregroundStyle(Theme.textSecondary)
            TextField(tr("Benutzername", "Username"), text: $username)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            SecureField(tr("Passwort", "Password"), text: $password)
            Toggle(tr("Eduvidual-Anmeldung auf diesem Gerät speichern", "Remember Eduvidual sign-in on this device"), isOn: $remember)
            Button(busy ? tr("Anmeldung läuft …", "Signing in…") : tr("Kurse laden", "Load courses"), action: onConnect)
                .disabled(busy || username.isEmpty || password.isEmpty)
            Button(tr("Im Browser anmelden", "Sign in with browser"), action: onBrowser).disabled(busy)
        } header: { Text("eduvidual") } footer: {
            Text(tr("Im Browser anmelden: für Schulen, die eine eigene Anmeldung verwenden.", "Sign in with browser: for schools that use their own sign-in."))
        }
    }
}

/// Kursliste mit Filter, Terminen, Noten, Materialien und Benachrichtigungen. Zeigt nur, was Eduvidual anbietet.
struct CourseListSections: View {
    private enum Period: String, CaseIterable { case inprogress, past, future }

    @Environment(SchoolData.self) private var data
    let knownSubjects: [String]
    let language: String
    let cacheScope: EduvidualCache.Scope?
    /// Neue Kennung nach dem Leeren: offene Listen beginnen dann von vorn.
    let revision: Int
    @State private var period = Period.inprogress
    @State private var other = Entry<[SchoolCourse]>()
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    private var current: [SchoolCourse] { data.courses.value ?? [] }

    var body: some View {
        Section {
            NavigationLink(tr("Benachrichtigungen", "Notifications")) { MoodleNotificationsView(language: language).id(revision) }
            NavigationLink(tr("Materialien", "Materials")) {
                MaterialsView(courses: current, knownSubjects: knownSubjects, language: language, cacheScope: cacheScope).id(revision)
            }
            if data.offers("gradereport_overview_get_course_grades") {
                NavigationLink(tr("Notenübersicht", "Grade overview")) { GradeOverviewView(language: language).id(revision) }
            }
            if data.offers("core_calendar_get_calendar_upcoming_view"), data.events.failure != .forbidden {
                NavigationLink { EventsView(language: language) } label: {
                    LabeledContent(tr("Termine", "Events"), value: data.events.value?.first.map { standText($0.at) } ?? "")
                }
            }
        }
        Section(tr("Meine Kurse", "My courses")) {
            // Am Auswahlfeld statt am Abschnitt: Dort liefe die Aufgabe je Zeile.
            filter.task(id: period) { await load(.normal) }
            if period != .inprogress {
                if other.state == .firstLoad { PlaceholderRows(language: language) }
                LoadNotice(state: other.state, message: other.error.map { eduvidualErrorText($0, language: language) } ?? "", savedAt: other.savedAt, language: language) {
                    Task { await load(.force) }
                }
            }
            let shown = period == .inprogress ? current : other.value ?? []
            if shown.isEmpty, period == .inprogress || other.isKnown { Text(tr("Keine Kurse gefunden.", "No courses found.")).foregroundStyle(Theme.textSecondary) }
            ForEach(shown, id: \.id) { course in
                NavigationLink { CourseContentsView(course: course, language: language, cacheScope: cacheScope).id(revision) } label: {
                    Label(course.title, systemImage: "book.closed").foregroundStyle(Theme.accent)
                }
            }
        }
    }

    private var filter: some View {
        Picker(tr("Zeitraum", "Period"), selection: $period) {
            Text(tr("Laufend", "Current")).tag(Period.inprogress)
            Text(tr("Vergangen", "Past")).tag(Period.past)
            Text(tr("Künftig", "Future")).tag(Period.future)
        }.pickerStyle(.segmented)
    }

    private func load(_ mode: LoadMode) async {
        let wanted = period, client = data.client
        guard wanted != .inprogress else { return }
        let key = "courses-\(wanted.rawValue)"
        let saved = await data.eduvidual([SchoolCourse].self, key, .saved) { try await client.eduvidualCourses(wanted.rawValue) }
        guard wanted == period, !Task.isCancelled else { return }
        other = Entry(snapshot: saved.snapshot, loading: true)
        let next = await data.eduvidual([SchoolCourse].self, key, mode) { try await client.eduvidualCourses(wanted.rawValue) }
        if wanted == period, !Task.isCancelled { other = next }
    }
}

/// Nächste Termine aus dem Eduvidual-Kalender.
struct EventsView: View {
    @Environment(SchoolData.self) private var data
    let language: String

    var body: some View {
        let entry = data.events, events = entry.state == .forbidden ? [] : entry.value ?? []
        LookList {
            if entry.state == .firstLoad { PlaceholderRows(language: language) }
            LoadNotice(state: entry.state, message: entry.error.map { eduvidualErrorText($0, language: language) } ?? "", savedAt: entry.savedAt, language: language) {
                Task { await data.loadEvents(.force) }
            }
            if events.isEmpty, entry.isKnown { Text(language == "en" ? "No upcoming events." : "Keine kommenden Termine.").foregroundStyle(Theme.textSecondary) }
            ForEach(Array(events.enumerated()), id: \.offset) { _, event in
                VStack(alignment: .leading, spacing: 3) {
                    Text(event.title).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
                    Text([event.at.formatted(date: .abbreviated, time: .shortened), event.course, event.place].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .navigationTitle(language == "en" ? "Events" : "Termine")
        .task { await data.loadEvents() }
        .refreshable { await data.loadEvents(.force) }
    }
}

/// Gesamtnoten aller Kurse, die schon eine haben.
struct GradeOverviewView: View {
    private struct Row: Codable, Identifiable, Sendable {
        let id: Int
        let title: String
        let grade: String
    }

    @Environment(SchoolData.self) private var data
    let language: String

    var body: some View {
        EduvidualReadView(language: language, resource: "grade-overview", fetch: { [client = data.client] in try await Self.rows(client) }) { rows in
            if let rows {
                if rows.isEmpty { Text(language == "en" ? "No grades found." : "Keine Noten gefunden.").foregroundStyle(Theme.textSecondary) }
                ForEach(rows) { row in
                    NavigationLink { MoodleGradesView(courseID: row.id, language: language) } label: {
                        LabeledContent(row.title.isEmpty ? (language == "en" ? "Course" : "Kurs") : row.title, value: row.grade)
                    }
                }
            }
        }
        .navigationTitle(language == "en" ? "Grade overview" : "Notenübersicht")
    }

    nonisolated private static func rows(_ client: SchoolClient) async throws -> [Row] {
        let grades = try await client.courseGrades()
        let titles = Dictionary(try await client.eduvidualCourses("all").map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
        return grades.map { Row(id: $0.id, title: titles[$0.id] ?? "", grade: $0.grade) }
    }
}
