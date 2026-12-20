import SwiftUI

/// Globale Suche über lokal vorhandene Daten (Aufgaben, Prüfungen, Hausaufgaben, Kurse, Fächer, Notizen, Noten, Nachrichten, Materialien).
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
    private func symbol(_ kind: SearchKind) -> String {
        switch kind {
        case .todo: return "checklist"
        case .exam: return "star"
        case .homework: return "pencil.and.list.clipboard"
        case .course: return "books.vertical"
        case .subject: return "calendar"
        case .note: return "note.text"
        case .grade: return "graduationcap"
        case .message: return "envelope"
        case .material: return "doc"
        }
    }
    private func color(_ kind: SearchKind) -> Color {
        switch kind {
        case .exam: return Theme.exam
        case .homework: return Theme.homework
        case .grade: return Theme.success
        case .course, .material: return Theme.teal
        default: return Theme.accent
        }
    }
    var body: some View {
        NavigationStack {
            let groups = SearchIndex.grouped(SearchIndex.search(query, sources, today: Self.today()))
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        HStack(spacing: 12) {
                            IconTile(symbol: "magnifyingglass", color: Theme.accent)
                            Text(tr("Suche in Aufgaben, Prüfungen, Hausaufgaben, Kursen, Fächern, Notizen, Noten, Nachrichten und Materialien.",
                                    "Search tasks, exams, homework, courses, subjects, notes, grades, messages and materials."))
                                .font(.subheadline).foregroundStyle(Theme.textSecondary)
                        }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
                    } else if groups.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "magnifyingglass").font(.largeTitle).foregroundStyle(Theme.textTertiary)
                            Text(tr("Keine Treffer.", "No results.")).font(.headline).foregroundStyle(Theme.textPrimary)
                        }.frame(maxWidth: .infinity).padding(.vertical, 28).schulpultCard()
                    }
                    ForEach(groups, id: \.0) { kind, hits in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(kind.title(language)).font(.subheadline.weight(.bold)).foregroundStyle(Theme.textSecondary).padding(.horizontal, 4)
                            VStack(spacing: 0) {
                                ForEach(Array(hits.enumerated()), id: \.element.id) { index, hit in
                                    Button { Haptics.tap(); dismiss(); open(hit.isUntisMessage ? 11 : tab(kind)) } label: {
                                        HStack(spacing: 12) {
                                            IconTile(symbol: symbol(kind), color: color(kind))
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(hit.title).font(.headline).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                                if !hit.subtitle.isEmpty {
                                                    Text(hit.subtitle).font(.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
                                                }
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                                        }.padding(.horizontal, 14).padding(.vertical, 11).contentShape(Rectangle())
                                    }.buttonStyle(.plain)
                                    if index < hits.count - 1 { Divider().overlay(Theme.border).padding(.leading, 62) }
                                }
                            }
                            .background(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).fill(Theme.surface))
                            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).stroke(Theme.border, lineWidth: 1))
                        }
                    }
                }
                .padding(Theme.pagePadding)
            }
            .canvasBackground()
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
