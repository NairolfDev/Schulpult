import SwiftUI

/// Aufgaben, Foren, Beiträge und Testversuche eines Kurses.
struct MoodleListView: View {
    private struct ForumTarget: Identifiable {
        struct ID: Hashable {
            let target: Int
            let generation: Int
        }
        let id: ID
        let subject: String
    }

    @Environment(SchoolData.self) private var data
    let courseID: Int
    let language: String
    let kind: String
    let cacheScope: EduvidualCache.Scope?
    var parentID: Int = 0
    @State private var forumPermission: EduvidualForumWrite.Permission?
    @State private var forumPermissionOnline = false
    @State private var forumDrafts: [ForumTarget.ID: EduvidualForumDraft] = [:]
    @State private var forumTarget: ForumTarget?
    @State private var revision = 0
    @State private var confirmedForumID: Int?
    /// Ältere Diskussionen, seitenweise nachgeladen.
    @State private var older: [MoodleItem] = []
    @State private var olderPage = 0
    @State private var olderLoading = false
    @State private var olderFailed = false

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        EduvidualReadView(language: language, resource: "\(kind)-\(courseID)-\(parentID)", refreshRevision: revision, fetch: {
            [client = data.client, kind = kind, courseID = courseID, parentID = parentID] in
            try await Self.items(kind, courseID: courseID, parentID: parentID, client: client)
        }) { items in
            if let confirmedForumID {
                Text(tr("Eduvidual bestätigt den Beitrag (ID \(confirmedForumID)).", "Eduvidual confirmed the post (ID \(confirmedForumID))."))
                    .foregroundStyle(Theme.textSecondary)
            }
            if kind == "discussion", let target = composeTarget(for: parentID, subject: "") {
                Button(tr("Neues Thema", "New topic")) { forumTarget = target }
            }
            if let items {
                if items.isEmpty { Text(tr("Keine Einträge gefunden.", "No items found.")).foregroundStyle(Theme.textSecondary) }
                ForEach(CourseModels.append(older, to: items)) { item in
                    if kind == "quiz" {
                        NavigationLink { QuizStartView(courseID: courseID, instance: item.id, title: item.title, language: language, scope: cacheScope) } label: { row(item) }
                    } else if kind == "assignment" {
                        NavigationLink {
                            MoodleSubmissionView(item: item, courseID: courseID, language: language, cacheScope: cacheScope)
                        } label: { row(item) }
                    } else if let childKind {
                        NavigationLink {
                            MoodleListView(courseID: courseID, language: language, kind: childKind, cacheScope: cacheScope, parentID: item.id)
                        } label: { row(item) }
                    } else if kind == "post", let target = composeTarget(for: item.id, subject: "Re: \(item.title)") {
                        VStack(alignment: .leading, spacing: 8) {
                            row(item)
                            Button(tr("Antworten", "Reply")) { forumTarget = target }
                                .buttonStyle(.borderless)
                        }
                    } else { row(item) }
                }
                if kind == "discussion" { olderButton(first: items.count) }
            }
        }
        .navigationTitle(title)
        .task(id: revision) { await loadForumPermissions() }
        .sheet(item: $forumTarget) { target in
            if let action = forumAction {
                EduvidualForumComposer(action: action, client: data.client, scopeID: forumScopeID, targetID: target.id.target,
                                       generation: target.id.generation, language: language, draft: forumDraft(for: target)) { id in
                    forumDrafts.removeValue(forKey: target.id)
                    confirmedForumID = id
                    revision += 1
                } onUncertain: {
                    confirmedForumID = nil
                    revision += 1
                }
            }
        }
    }

    /// Nur solange die letzte Seite voll war, kann es ältere geben.
    @ViewBuilder private func olderButton(first: Int) -> some View {
        if first >= SchoolClient.discussionsPerPage, olderPage >= 0 {
            Button(olderLoading ? tr("Lädt …", "Loading…") : tr("Ältere laden", "Load older")) { Task { await loadOlder() } }.disabled(olderLoading)
            if olderFailed { Text(tr("Ältere Diskussionen konnten nicht geladen werden.", "Older discussions could not be loaded.")).foregroundStyle(Theme.cancelled) }
        }
    }

    private func loadOlder() async {
        guard !olderLoading, olderPage >= 0 else { return }
        olderLoading = true
        olderFailed = false
        defer { olderLoading = false }
        do {
            let next = try await data.client.moodleDiscussions(id: parentID, page: olderPage + 1)
            older = CourseModels.append(next, to: older)
            olderPage = next.count < SchoolClient.discussionsPerPage ? -1 : olderPage + 1
        } catch { olderFailed = true }
    }

    private var forumAction: EduvidualForumWrite? {
        switch kind {
        case "discussion": return .topic
        case "post": return .reply
        default: return nil
        }
    }

    private var forumScopeID: Int { kind == "discussion" ? courseID : parentID }

    @MainActor private func loadForumPermissions() async {
        guard let action = forumAction else { return }
        do {
            let permissions = try await data.client.moodleForumPermissions(action, scopeID: forumScopeID)
            try Task.checkCancellation()
            forumPermission = permissions
            forumPermissionOnline = true
            forumDrafts = forumDrafts.filter { $0.key.generation == permissions.generation }
        } catch {
            if !Task.isCancelled { forumPermissionOnline = false }
        }
    }

    private func composeTarget(for id: Int, subject: String) -> ForumTarget? {
        guard let forumPermission else { return nil }
        let key = ForumTarget.ID(target: id, generation: forumPermission.generation)
        guard forumDrafts[key] != nil || forumPermissionOnline && forumPermission.targets.contains(id) else { return nil }
        return ForumTarget(id: key, subject: subject)
    }

    private func forumDraft(for target: ForumTarget) -> Binding<EduvidualForumDraft> {
        Binding(get: { forumDrafts[target.id] ?? EduvidualForumDraft(subject: target.subject) },
                set: { forumDrafts[target.id] = $0 })
    }

    private var childKind: String? {
        switch kind {
        case "forum": return "discussion"
        case "discussion": return "post"
        default: return nil
        }
    }

    private var title: String {
        switch kind {
        case "assignment": return tr("Aufgaben", "Assignments")
        case "forum": return tr("Foren", "Forums")
        case "discussion": return tr("Diskussionen", "Discussions")
        case "quiz": return tr("Tests", "Quizzes")
        default: return tr("Beiträge", "Posts")
        }
    }

    private func row(_ item: MoodleItem) -> some View {
        VStack(alignment: .leading) {
            Text(item.title)
            if !item.detail.isEmpty { Text(item.detail).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary) }
        }
    }

    nonisolated private static func items(_ kind: String, courseID: Int, parentID: Int, client: SchoolClient) async throws -> [MoodleItem] {
        switch kind {
        case "assignment": return try await client.moodleAssignments(courseID: courseID)
        case "forum": return try await client.moodleForums(courseID: courseID)
        case "discussion": return try await client.moodleDiscussions(id: parentID)
        case "quiz": return try await client.moodleQuizzes(courseID: courseID)
        default: return try await client.moodlePosts(id: parentID)
        }
    }
}

struct MoodleSubmissionView: View {
    @Environment(SchoolData.self) private var data
    let item: MoodleItem
    let courseID: Int
    let language: String
    let cacheScope: EduvidualCache.Scope?
    @State private var submissionRevision = 0

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        EduvidualReadView(language: language, resource: "submission-\(item.id)", refreshRevision: submissionRevision, fetch: {
            [client = data.client, id = item.id] in
            try await client.moodleSubmission(id: id)
        }) { submission in
            if !item.detail.isEmpty { LabeledContent(tr("Fällig", "Due"), value: item.detail) }
            if let submission {
                LabeledContent(tr("Abgabe", "Submission"), value: statusText(submission.state))
                if let grade = submission.grade, !grade.isEmpty { LabeledContent(tr("Bewertung", "Grade"), value: grade) }
            }
            NavigationLink(tr("Online-Text", "Online text")) {
                EduvidualOnlineTextView(client: data.client, courseID: courseID, assignmentID: item.id, language: language, scope: cacheScope) {
                    submissionRevision += 1
                }
            }
            NavigationLink(tr("Dateien", "Files")) {
                EduvidualFilesView(client: data.client, courseID: courseID, assignmentID: item.id, language: language, scope: cacheScope) {
                    submissionRevision += 1
                }
            }
        }
        .navigationTitle(item.title)
        .onChange(of: submissionRevision) { _, _ in
            // Mit der Abgabe ändern sich auch Fristen und Kursfortschritt.
            Task {
                await data.loadDeadlines(.afterWrite)
                _ = await data.courseContents(courseID, .afterWrite)
            }
        }
    }

    private func statusText(_ value: String) -> String {
        switch value {
        case "submitted": return tr("Abgegeben", "Submitted")
        case "draft": return tr("Entwurf", "Draft")
        case "reopened": return tr("Erneut geöffnet", "Reopened")
        case "open", "new": return tr("Offen", "Open")
        default: return value
        }
    }
}

struct MoodleGradesView: View {
    @Environment(SchoolData.self) private var data
    let courseID: Int
    let language: String

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        EduvidualReadView(language: language, resource: "grades-\(courseID)", fetch: { [client = data.client, courseID = courseID] in
            try await client.moodleGrades(courseID: courseID)
        }) { grades in
            if let grades {
                if grades.isEmpty { Text(tr("Keine Noten gefunden.", "No grades found.")).foregroundStyle(Theme.textSecondary) }
                ForEach(grades) { grade in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(grade.name.isEmpty ? tr("Note", "Grade") : grade.name).font(Theme.font(.headline, .semibold))
                        if !grade.grade.isEmpty { LabeledContent(tr("Note", "Grade"), value: plain(grade.grade)) }
                        if !grade.range.isEmpty { LabeledContent(tr("Bereich", "Range"), value: plain(grade.range)) }
                        if !grade.percent.isEmpty { LabeledContent(tr("Prozent", "Percent"), value: plain(grade.percent)) }
                        if !grade.feedback.isEmpty { Text(plain(grade.feedback)).font(Theme.font(.caption)) }
                    }
                }
            }
        }.navigationTitle(tr("Noten", "Grades"))
    }

    private func plain(_ value: String) -> String { value.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression) }
}

struct MoodleNotificationsView: View {
    @Environment(SchoolData.self) private var data
    let language: String
    @State private var revision = 0
    /// Hier als gelesen markiert; gilt sofort, bis die neue Liste da ist.
    @State private var marked = Set<Int>()
    @State private var markingID: Int?
    @State private var markFailed = false
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        EduvidualReadView(language: language, resource: "notifications", refreshRevision: revision, fetch: { [client = data.client] in
            try await client.moodleNotifications()
        }) { items in
            if let items {
                if items.isEmpty { Text(tr("Keine Benachrichtigungen gefunden.", "No notifications found.")).foregroundStyle(Theme.textSecondary) }
                if markFailed { Text(tr("Die Benachrichtigung konnte nicht als gelesen markiert werden.", "Could not mark the notification as read.")).foregroundStyle(Theme.cancelled) }
                ForEach(items) { row($0) }
            }
        }.navigationTitle(tr("Benachrichtigungen", "Notifications"))
    }

    private func row(_ item: MoodleNotification) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(item.subject).font(Theme.font(.headline, .semibold))
            if !item.text.isEmpty { Text(item.text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)) }
            if let created = item.created { Text(created, style: .date).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary) }
            if item.read || marked.contains(item.id) {
                Text(tr("Gelesen", "Read")).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
            } else {
                Button(tr("Als gelesen markieren", "Mark as read")) { Task { await markRead(item.id) } }.disabled(markingID != nil)
            }
        }
    }

    private func markRead(_ id: Int) async {
        guard markingID == nil else { return }
        markingID = id; markFailed = false
        defer { markingID = nil }
        do {
            try await data.client.markMoodleNotificationRead(id: id)
            marked.insert(id)
            revision += 1
        } catch { markFailed = true }
    }
}
