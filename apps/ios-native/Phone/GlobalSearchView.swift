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
    /// Tab-Index: 0 Stundenplan, 1 Kurse, 2 WebUntis, 3 Planer.
    let open: (Int) -> Void
    @State private var query = ""
    @State private var planner = PlannerData()
    @State private var book = GradeBook()
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    private var sources: SearchSources {
        SearchSources(todos: planner.todos, exams: exams, homeworks: homeworks, courses: courses, lessons: lessons, notes: planner.notes, grades: book.entries)
    }
    private func tab(_ kind: SearchKind) -> Int {
        switch kind {
        case .subject: return 0
        case .course: return 1
        case .exam, .homework: return 2
        case .todo, .note, .grade: return 3
        }
    }
    var body: some View {
        NavigationStack {
            let groups = SearchIndex.grouped(SearchIndex.search(query, sources, today: Self.today()))
            List {
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(tr("Suche in Aufgaben, Prüfungen, Hausaufgaben, Kursen, Fächern, Notizen und Noten.", "Search tasks, exams, homework, courses, subjects, notes and grades.")).foregroundStyle(.secondary)
                } else if groups.isEmpty {
                    Text(tr("Keine Treffer.", "No results.")).foregroundStyle(.secondary)
                }
                ForEach(groups, id: \.0) { kind, hits in
                    Section(kind.title(language)) {
                        ForEach(hits) { hit in
                            Button { dismiss(); open(tab(kind)) } label: {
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
            }
        }
    }
    private static func today() -> Int {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }
}
