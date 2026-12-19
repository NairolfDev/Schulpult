import SwiftUI

/// Globale Suche über lokal vorhandene Daten (Aufgaben, Prüfungen, Hausaufgaben, Kurse, Fächer, Notizen, Noten).
struct GlobalSearchView: View {
    @Environment(\.dismiss) private var dismiss
    let server: String
    let school: String
    let username: String
    let language: String
    let exams: [UntisModuleItem]
    let homeworks: [UntisModuleItem]
    let courses: [SchoolCourse]
    let lessons: [SchoolLesson]
    let scope: EduvidualCache.Scope?
    let client: SchoolClient
    let keepOffline: Bool
    /// Ziel (`AppDest(tag:)`): 0 Plan, 1 Kurse, 3 Planer, 6 Aufgaben, 7 Noten, 11 Nachrichten.
    let open: (Int) -> Void
    @State private var query = ""
    @State private var planner = PlannerData()
    @State private var book = GradeBook()
    @State private var messages: [MoodleNotification] = []
    @State private var untisMessages: [UntisMessage] = []
    @State private var materials: [SearchMaterial] = []
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    private var sources: SearchSources {
        SearchSources(todos: planner.todos, exams: exams, homeworks: homeworks, courses: courses, lessons: lessons, notes: planner.notes, grades: book.entries,
                      messages: messages, materials: materials, untisMessages: untisMessages)
    }
    private func tab(_ kind: SearchKind) -> Int {
        switch kind {
        case .subject: return 0
        case .course, .message, .material: return 1
        case .exam, .homework: return 6
        case .grade: return 7
        case .todo, .note: return 3
        }
    }
    var body: some View {
        NavigationStack {
            let groups = SearchIndex.grouped(SearchIndex.search(query, sources, today: Self.today()))
            List {
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(tr("Suche in Aufgaben, Prüfungen, Hausaufgaben, Kursen, Fächern, Notizen, Noten, Nachrichten und Materialien.", "Search tasks, exams, homework, courses, subjects, notes, grades, messages and materials.")).foregroundStyle(.secondary)
                } else if groups.isEmpty {
                    Text(tr("Keine Treffer.", "No results.")).foregroundStyle(.secondary)
                }
                ForEach(groups, id: \.0) { kind, hits in
                    Section(kind.title(language)) {
                        ForEach(hits) { hit in
                            Button { dismiss(); open(hit.isUntisMessage ? 11 : tab(kind)) } label: {
                                VStack(alignment: .leading) {
                                    Text(hit.title).foregroundStyle(.primary)
                                    if !hit.subtitle.isEmpty { Text(hit.subtitle).font(.caption).foregroundStyle(.secondary) }
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: tr("Suchen", "Search"))
            .navigationTitle(tr("Suche", "Search"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Schließen", "Close")) { dismiss() } } }
            .task {
                planner = (try? PlannerStore().load(server: server, school: school, username: username)) ?? PlannerData()
                book = (try? GradeBookStore().load(server: server, school: school, username: username)) ?? GradeBook()
                messages = scope?.load([MoodleNotification].self, resource: "notifications")?.value ?? []
                materials = courses.flatMap { course in
                    (scope?.load([SchoolCourseSection].self, resource: "contents-\(course.id)")?.value ?? []).flatMap { section in
                        section.activities.flatMap { activity in
                            (activity.files ?? []).map { SearchMaterial(course: course.title, activity: activity.name, file: $0) }
                        }
                    }
                }
                if keepOffline, let snapshot = TimetableCache().loadMessages(server: server, school: school, username: username) { untisMessages = snapshot.messages }
                // Nur die Liste des Posteingangs: das Öffnen einer Nachricht würde sie auf dem Server als gelesen markieren.
                if let fresh = try? await client.untisMessages() { untisMessages = UntisMessages.merge(fresh: fresh, previous: untisMessages) }
            }
        }
    }
    private static func today() -> Int {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }
}
