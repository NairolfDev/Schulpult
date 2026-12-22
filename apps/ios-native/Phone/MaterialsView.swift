import SwiftUI

/// Materialien der Kurse, nach Fach gruppiert (wie der Planer-Reiter „Unterlagen“ in Flutter).
struct MaterialsView: View {
    let courses: [SchoolCourse]
    /// Fachkürzel aus dem Stundenplan; gelten als Fächer, auch wenn WebUntis keine Langnamen liefert.
    let knownSubjects: [String]
    let language: String
    let cacheScope: EduvidualCache.Scope?
    @Environment(SchoolData.self) private var data
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    private var names: [String: String] {
        var all = Dictionary(knownSubjects.filter { !$0.isEmpty }.map { ($0.uppercased(), "") }, uniquingKeysWith: { first, _ in first })
        all.merge(data.names) { old, new in new.isEmpty ? old : new }
        return all
    }

    var body: some View {
        let groups = MaterialIndex.group(courses, longNames: names, now: Date())
        LookList {
            if groups.subjects.isEmpty && groups.others.isEmpty {
                Text(tr("Keine Kurse dieses Schuljahrs.", "No courses this school year.")).foregroundStyle(Theme.textSecondary)
            }
            Section {
                ForEach(groups.subjects, id: \.code) { subject in
                    NavigationLink {
                        MaterialListView(title: MaterialIndex.label(subject.code, names), courses: subject.courses, language: language, cacheScope: cacheScope)
                    } label: {
                        VStack(alignment: .leading) {
                            Label(MaterialIndex.label(subject.code, names), systemImage: "folder")
                            Text(tr("\(subject.courses.count) Kurs(e)", "\(subject.courses.count) course(s)")).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
            }
            if !groups.others.isEmpty {
                Section(tr("Andere Kurse", "Other courses")) {
                    ForEach(groups.others) { course in
                        NavigationLink {
                            MaterialListView(title: CourseNames.parse(course.title)?.rest ?? course.title, courses: [course], language: language, cacheScope: cacheScope)
                        } label: { Label(CourseNames.parse(course.title)?.rest ?? course.title, systemImage: "folder") }
                    }
                }
            }
        }
        .navigationTitle(tr("Materialien", "Materials"))
        .task { await data.loadSubjectNames() }
    }
}

private struct MaterialListView: View {
    let title: String
    let courses: [SchoolCourse]
    let language: String
    let cacheScope: EduvidualCache.Scope?
    @Environment(SchoolData.self) private var data
    @State private var entries: [Int: Entry<[SchoolCourseSection]>] = [:]
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        let items = MaterialIndex.materials(courses: courses, contents: entries.compactMapValues { $0.failure == .forbidden ? nil : $0.value })
        let failed = entries.values.contains { $0.failure != nil }
        let loaded = courses.allSatisfy { entries[$0.id]?.value != nil }
        LookList {
            if let oldest = entries.values.compactMap(\.savedAt).min() {
                LabeledContent(tr("Stand", "Updated"), value: standText(oldest)).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
            }
            if !loaded && !failed && items.isEmpty { PlaceholderRows(language: language) }
            if failed {
                Text(tr("Kursinhalte konnten nicht (vollständig) aktualisiert werden.", "Course contents could not be updated completely.")).foregroundStyle(Theme.cancelled)
                Button(tr("Erneut versuchen", "Try again")) { Task { await load(.force) } }
            }
            if loaded && items.isEmpty && !failed { Text(tr("Keine Dateien oder Links.", "No files or links.")).foregroundStyle(Theme.textSecondary) }
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 2) {
                    if let file = item.file {
                        MaterialFileRow(file: file, scope: cacheScope, language: language)
                    } else if let url = item.webLink {
                        Link(destination: url) { Label(item.name, systemImage: "link") }
                    } else {
                        Label(item.name, systemImage: "link").foregroundStyle(Theme.textSecondary)
                    }
                    if !item.subtitle.isEmpty { Text(item.subtitle).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary) }
                }
            }
        }
        .navigationTitle(title)
        .task { await load(.normal) }
        .refreshable { await load(.force) }
    }

    /// Alle Kurse gleichzeitig: zuerst der gespeicherte Stand, dann je Kurs der neue.
    private func load(_ mode: LoadMode) async {
        let data = self.data
        for course in courses where entries[course.id]?.value == nil { entries[course.id] = await data.courseContents(course.id, .saved) }
        await withTaskGroup(of: (Int, Entry<[SchoolCourseSection]>).self) { group in
            for course in courses {
                let id = course.id
                group.addTask { (id, await data.courseContents(id, mode)) }
            }
            for await (id, entry) in group where !Task.isCancelled { entries[id] = entry }
        }
    }
}
