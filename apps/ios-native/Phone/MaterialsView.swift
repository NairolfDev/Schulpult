import SwiftUI

/// Materialien der Kurse, nach Fach gruppiert (wie der Planer-Reiter „Unterlagen“ in Flutter).
struct MaterialsView: View {
    let courses: [SchoolCourse]
    /// Fachkürzel aus dem Stundenplan; gelten als Fächer, auch wenn WebUntis keine Langnamen liefert.
    let knownSubjects: [String]
    let client: SchoolClient
    let language: String
    let cacheScope: EduvidualCache.Scope?
    @State private var longNames: [String: String] = [:]
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    private var names: [String: String] {
        var all = Dictionary(knownSubjects.filter { !$0.isEmpty }.map { ($0.uppercased(), "") }, uniquingKeysWith: { first, _ in first })
        all.merge(longNames) { old, new in new.isEmpty ? old : new }
        return all
    }

    var body: some View {
        let groups = MaterialIndex.group(courses, longNames: names, now: Date())
        List {
            if groups.subjects.isEmpty && groups.others.isEmpty {
                Text(tr("Keine Kurse dieses Schuljahrs.", "No courses this school year.")).foregroundStyle(.secondary)
            }
            Section {
                ForEach(groups.subjects, id: \.code) { subject in
                    NavigationLink {
                        MaterialListView(title: MaterialIndex.label(subject.code, names), courses: subject.courses, client: client, language: language, cacheScope: cacheScope)
                    } label: {
                        VStack(alignment: .leading) {
                            Label(MaterialIndex.label(subject.code, names), systemImage: "folder")
                            Text(tr("\(subject.courses.count) Kurs(e)", "\(subject.courses.count) course(s)")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if !groups.others.isEmpty {
                Section(tr("Andere Kurse", "Other courses")) {
                    ForEach(groups.others) { course in
                        NavigationLink {
                            MaterialListView(title: CourseNames.parse(course.title)?.rest ?? course.title, courses: [course], client: client, language: language, cacheScope: cacheScope)
                        } label: { Label(CourseNames.parse(course.title)?.rest ?? course.title, systemImage: "folder") }
                    }
                }
            }
        }
        .navigationTitle(tr("Materialien", "Materials"))
        .task { longNames = await client.untisSubjectNames() }
    }
}

private struct MaterialListView: View {
    let title: String
    let courses: [SchoolCourse]
    let client: SchoolClient
    let language: String
    let cacheScope: EduvidualCache.Scope?
    @State private var contents: [Int: [SchoolCourseSection]] = [:]
    @State private var loading = false
    @State private var loaded = false
    @State private var failed = false
    @State private var offline = false
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        let items = MaterialIndex.materials(courses: courses, contents: contents)
        List {
            if offline { Text(tr("Offline-Stand: Teile stammen aus dem Zwischenspeicher.", "Offline snapshot: some data comes from the cache.")).font(.caption).foregroundStyle(.secondary) }
            if loading && contents.isEmpty { ProgressView() }
            if failed {
                Text(tr("Kursinhalte konnten nicht (vollständig) geladen werden.", "Course contents could not be loaded completely.")).foregroundStyle(.red)
                Button(tr("Erneut versuchen", "Try again")) { Task { await load() } }.disabled(loading)
            }
            if loaded && items.isEmpty && !failed { Text(tr("Keine Dateien oder Links.", "No files or links.")).foregroundStyle(.secondary) }
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 2) {
                    if let file = item.file {
                        MaterialFileRow(file: file, client: client, scope: cacheScope, language: language)
                    } else if let url = item.webLink {
                        Link(destination: url) { Label(item.name, systemImage: "link") }
                    } else {
                        Label(item.name, systemImage: "link").foregroundStyle(.secondary)
                    }
                    if !item.subtitle.isEmpty { Text(item.subtitle).font(.caption).foregroundStyle(.secondary) }
                }
            }
        }
        .navigationTitle(title)
        .task { await load() }
        .refreshable { await load() }
    }

    @MainActor private func load() async {
        guard !loading else { return }
        loading = true; failed = false
        defer { loading = false }
        for course in courses where contents[course.id] == nil {
            if let snapshot = cacheScope?.load([SchoolCourseSection].self, resource: "contents-\(course.id)") { contents[course.id] = snapshot.value }
        }
        var cached = false
        for course in courses {
            do {
                let sections = try await client.eduvidualContents(courseID: course.id)
                try Task.checkCancellation()
                contents[course.id] = sections
                cacheScope?.save(sections, resource: "contents-\(course.id)")
            } catch {
                guard !Task.isCancelled else { return }
                failed = true
                cached = cached || contents[course.id] != nil
            }
        }
        offline = cached
        loaded = true
    }
}
