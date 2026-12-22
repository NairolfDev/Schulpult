import SwiftUI
import UniformTypeIdentifiers

/// Dateiabgabe zu einer Eduvidual-Aufgabe. Änderungen bleiben als verschlüsselter Entwurf auf dem Gerät, bis du sie ausdrücklich
/// in Eduvidual speicherst. Abgegeben wird nur nach einer eigenen Bestätigung, und "abgegeben" zeigt die App erst, wenn Eduvidual es bestätigt.
struct EduvidualFilesView: View {
    let client: SchoolClient
    let courseID: Int
    let assignmentID: Int
    let language: String
    let scope: EduvidualCache.Scope?
    let onChange: () -> Void
    @State private var status: EduvidualFileStatus?
    @State private var added: [EduvidualDraft.PendingFile] = []
    @State private var removed = Set<String>()
    @State private var error: String?
    @State private var notice: String?
    @State private var busy = false
    @State private var needsReload = false
    @State private var offline = false
    @State private var statement = false
    @State private var confirmSubmit = false
    @State private var importing = false

    private static let kind = "files"
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    private var kept: [EduvidualFileStatus.RemoteFile] { (status?.files ?? []).filter { !removed.contains($0.name) } }
    private var hasChanges: Bool { !added.isEmpty || !removed.isEmpty }
    private var plannedAdded: [(name: String, size: Int)] { added.map { ($0.name, $0.data.count) } }
    private var valid: Bool { status?.validate(keep: kept.map { $0.name }, added: plannedAdded) ?? false }
    private var canChange: Bool { !busy && !needsReload && (status?.canEdit ?? offline) }

    var body: some View {
        LookForm {
            if let status {
                Section(tr("Status", "Status")) {
                    Text(statusText(status.state))
                    if !status.filesEnabled {
                        Text(tr("Dateiabgabe ist für diese Aufgabe nicht aktiviert.", "File submission is not enabled for this assignment."))
                    } else if !status.draftsEnabled {
                        Text(tr("Diese Aufgabe unterstützt keine getrennten Entwürfe. Bearbeite sie in Eduvidual.", "This assignment does not support separate drafts. Edit it in Eduvidual."))
                    }
                }
            } else if offline {
                Section(tr("Status", "Status")) {
                    Text(tr("Offline-Entwurf: Die Änderungen liegen nur verschlüsselt auf diesem Gerät. Lade den Status neu, sobald du online bist.",
                            "Offline draft: the changes are stored encrypted on this device only. Reload the status when you are online."))
                }
            }
            if status?.filesEnabled ?? offline {
                filesSection
                if let status, status.canEdit || status.canSubmit { actionsSection }
            }
            if busy, status == nil {
                PlaceholderRows(rows: 1, language: language)
            } else if busy {
                Text(tr("Einen Moment …", "One moment…")).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
            }
            if let notice { Text(notice).foregroundStyle(Theme.textSecondary) }
            if let error { Text(error).foregroundStyle(Theme.cancelled) }
            Button(tr("Status neu laden", "Reload status")) { Task { await load() } }.disabled(busy)
        }
        .navigationTitle(tr("Dateien", "Files"))
        .task { await load() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item], allowsMultipleSelection: true) { importFiles($0) }
        .confirmationDialog(tr("Gespeicherte Dateien endgültig abgeben?", "Submit the saved files for grading?"), isPresented: $confirmSubmit, titleVisibility: .visible) {
            Button(tr("Endgültig abgeben", "Submit for grading"), role: .destructive) {
                if let status { Task { await submit(status) } }
            }
            Button(tr("Abbrechen", "Cancel"), role: .cancel) { }
        } message: {
            Text(tr("Damit reichst du die in Eduvidual gespeicherten Dateien zur Bewertung ein.", "This sends the files saved in Eduvidual for grading."))
        }
    }

    private var filesSection: some View {
        Section(tr("Dateien", "Files")) {
            ForEach(status?.files ?? [], id: \.name) { file in
                HStack {
                    VStack(alignment: .leading) {
                        Text(file.name).strikethrough(removed.contains(file.name))
                        Text(sizeText(file.size)).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    if status?.canEdit == true {
                        Button(removed.contains(file.name) ? tr("Behalten", "Keep") : tr("Entfernen", "Remove")) {
                            if removed.contains(file.name) { removed.remove(file.name) } else { removed.insert(file.name) }
                            persist()
                        }.disabled(busy)
                    }
                }
            }
            ForEach(added, id: \.name) { file in
                HStack {
                    VStack(alignment: .leading) {
                        Text(file.name)
                        Text(tr("Neu, noch nicht in Eduvidual · ", "New, not in Eduvidual yet · ") + sizeText(file.data.count))
                            .font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Button(tr("Entfernen", "Remove")) {
                        added.removeAll { $0.name == file.name }
                        persist()
                    }.disabled(busy)
                }
            }
            if (status?.files.isEmpty ?? true) && added.isEmpty {
                Text(tr("Noch keine Dateien.", "No files yet.")).foregroundStyle(Theme.textSecondary)
            }
            if canChange {
                Button(tr("Datei hinzufügen", "Add file")) { importing = true }
            }
            if let status {
                Text(tr("Höchstens \(status.maxFileCount) Dateien, je Datei bis \(sizeText(status.maxFileSize)).",
                        "At most \(status.maxFileCount) files, up to \(sizeText(status.maxFileSize)) each."))
                    .font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    @ViewBuilder private var actionsSection: some View {
        Section {
            if let status, status.canEdit {
                Button(tr("Entwurf in Eduvidual speichern", "Save draft in Eduvidual")) { Task { await save(status) } }
                    .disabled(busy || needsReload || !hasChanges || !valid)
                if hasChanges && !valid {
                    Text(tr("Die Dateiliste ist leer oder verletzt die Grenzen der Aufgabe.", "The file list is empty or exceeds the limits of the assignment."))
                        .font(Theme.font(.caption))
                }
            }
            if let status, status.canSubmit {
                if hasChanges {
                    Text(tr("Speichere zuerst den Entwurf.", "Save the draft first.")).font(Theme.font(.caption))
                } else {
                    if status.statementRequired, let text = status.statementText {
                        Text(text)
                        Toggle(tr("Ich akzeptiere die Abgabeerklärung.", "I accept the submission statement."), isOn: $statement)
                            .disabled(busy || needsReload)
                    }
                    Button(tr("Endgültig abgeben", "Submit for grading")) { confirmSubmit = true }
                        .disabled(busy || needsReload || (status.statementRequired && !statement))
                }
            }
        }
    }

    private func sizeText(_ bytes: Int) -> String { ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) }

    private func statusText(_ value: String) -> String {
        switch value {
        case "submitted": return tr("Abgegeben", "Submitted")
        case "draft": return tr("Entwurf", "Draft")
        case "reopened": return tr("Erneut geöffnet", "Reopened")
        case "new", "open": return tr("Offen", "Open")
        default: return tr("Unbekannt", "Unknown")
        }
    }

    // MARK: Lokaler Entwurf

    private func persist() {
        guard let id = scope?.identity, let store = DraftKeyVault.store() else { return }
        let draft = EduvidualDraft(text: nil, files: added, removed: removed.sorted(), savedAt: Date())
        if !store.save(draft, profile: id.profile, account: id.account, assignment: assignmentID, kind: Self.kind) {
            error = tr("Der Entwurf konnte nicht lokal gespeichert werden.", "The draft could not be stored on this device.")
        }
    }

    private func discardDraft() {
        guard let id = scope?.identity else { return }
        DraftKeyVault.store()?.discard(profile: id.profile, assignment: assignmentID, kind: Self.kind)
    }

    private func restoreDraft(for value: EduvidualFileStatus?) {
        guard let id = scope?.identity, let draft = DraftKeyVault.store()?.load(profile: id.profile, account: id.account, assignment: assignmentID, kind: Self.kind) else { return }
        added = draft.files
        removed = Set(draft.removed).intersection(value?.files.map { $0.name } ?? [])
        if hasChanges { notice = tr("Lokaler Entwurf wiederhergestellt. Er ist noch nicht in Eduvidual.", "Local draft restored. It is not in Eduvidual yet.") }
    }

    private func importFiles(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, !busy else { return }
        let limit = status?.maxFileSize ?? EduvidualFileStatus.maxFileBytes
        var rejected = 0
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let name = url.lastPathComponent
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            guard size > 0, size <= limit, EduvidualFileStatus.validName(name),
                  let data = try? Data(contentsOf: url), data.count == size else { rejected += 1; continue }
            added.removeAll { $0.name == name }
            if status?.files.contains(where: { $0.name == name }) == true { removed.insert(name) }
            added.append(.init(name: name, data: data))
        }
        error = rejected == 0 ? nil : tr("\(rejected) Datei(en) wurden nicht hinzugefügt (leer, zu groß oder ungültiger Name).",
                                         "\(rejected) file(s) were not added (empty, too large or invalid name).")
        notice = nil
        persist()
    }

    // MARK: Eduvidual

    @MainActor private func load() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let first = status == nil && added.isEmpty && removed.isEmpty
        statement = false
        error = nil
        notice = nil
        do {
            let value = try await client.moodleFileStatus(courseID: courseID, assignmentID: assignmentID)
            try Task.checkCancellation()
            let previous = status
            status = value
            needsReload = false
            offline = false
            if value.state == "submitted" {
                added = []; removed = []; discardDraft()
            } else if previous == nil {
                restoreDraft(for: value)
            } else {
                removed = removed.intersection(value.files.map { $0.name })
            }
            if let previous, previous != value { onChange() }
        } catch {
            needsReload = true
            if status == nil {
                offline = true
                needsReload = false
                if first { restoreDraft(for: nil) }
            }
            self.error = tr("Status konnte nicht geladen werden. Bitte erneut versuchen.", "Could not load the status. Please try again.")
        }
    }

    @MainActor private func save(_ expected: EduvidualFileStatus) async {
        guard !busy, !needsReload, status == expected, expected.canEdit, hasChanges, valid else { return }
        busy = true
        defer { busy = false }
        statement = false
        error = nil
        notice = nil
        do {
            let value = try await client.moodleSetFiles(courseID: courseID, assignmentID: assignmentID, expected: expected,
                                                        keep: kept.map { $0.name }, added: added.map { ($0.name, $0.data) })
            status = value
            added = []; removed = []
            discardDraft()
            notice = tr("Entwurf in Eduvidual gespeichert.", "Draft saved in Eduvidual.")
            onChange()
        } catch { writeFailed(error) }
    }

    @MainActor private func submit(_ expected: EduvidualFileStatus) async {
        guard !busy, !needsReload, status == expected, expected.canSubmit, !hasChanges,
              !expected.statementRequired || statement else { return }
        busy = true
        defer { busy = false }
        error = nil
        notice = nil
        do {
            status = try await client.moodleSubmitFiles(courseID: courseID, assignmentID: assignmentID, expected: expected, acceptStatement: statement)
            statement = false
            discardDraft()
            notice = tr("Eduvidual bestätigt die Abgabe.", "Eduvidual confirms the submission.")
            onChange()
        } catch { writeFailed(error) }
    }

    @MainActor private func writeFailed(_ failure: Error) {
        statement = false
        switch failure as? SchoolClient.FileError {
        case .transferFailed:
            // Nichts wurde gespeichert: der lokale Entwurf bleibt erhalten und kann erneut gesendet werden.
            error = tr("Die Dateien konnten nicht übertragen werden. In Eduvidual wurde nichts geändert; dein Entwurf bleibt auf dem Gerät.",
                       "The files could not be transferred. Nothing changed in Eduvidual; your draft stays on this device.")
        case .resultUnknown:
            needsReload = true
            error = tr("Eduvidual hat den Vorgang nicht bestätigt. Lade zuerst den aktuellen Status.", "Eduvidual did not confirm the action. Reload the current status first.")
        default:
            needsReload = true
            error = tr("Der Vorgang konnte nicht gestartet werden. Lade den aktuellen Status.", "Could not start the action. Reload the current status.")
        }
    }
}
