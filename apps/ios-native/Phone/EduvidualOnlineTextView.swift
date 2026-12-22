import SwiftUI

struct EduvidualOnlineTextView: View {
    let client: SchoolClient
    let courseID: Int
    let assignmentID: Int
    let language: String
    let scope: EduvidualCache.Scope?
    let onChange: () -> Void
    @State private var status: EduvidualOnlineTextStatus?
    @State private var text = ""
    @State private var error: String?
    @State private var notice: String?
    @State private var busy = false
    @State private var needsReload = false
    @State private var statement = false
    @State private var confirmSubmit = false
    @State private var offlineDraft: String?

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        LookForm {
            if let status {
                Section(tr("Status", "Status")) {
                    Text(statusText(status.state))
                    if !status.textEnabled {
                        Text(tr("Online-Text ist für diese Aufgabe nicht aktiviert.", "Online text is not enabled for this assignment."))
                    } else if !status.draftsEnabled {
                        Text(tr("Diese Aufgabe unterstützt keine getrennten Entwürfe. Bearbeite sie in Eduvidual.", "This assignment does not support separate drafts. Edit it in Eduvidual."))
                    }
                }
                if status.textEnabled && status.draftsEnabled {
                    if let savedText = status.editableText {
                        Section(tr("Online-Text", "Online text")) {
                            TextEditor(text: $text)
                                .accessibilityLabel(tr("Online-Text", "Online text"))
                                .frame(minHeight: 180)
                                .disabled(busy || needsReload || !status.canEdit)
                            if status.canEdit {
                                Button(tr("Entwurf speichern", "Save draft")) { Task { await save(status) } }
                                    .disabled(busy || needsReload || text == savedText)
                            }
                            if status.canSubmit && text == savedText { submissionControls(status) }
                            if status.canSubmit && text != savedText {
                                Text(tr("Speichere zuerst den Entwurf.", "Save the draft first.")).font(Theme.font(.caption))
                            }
                        }
                    } else {
                        Text(tr("Dieser Entwurf enthält Formatierungen. Öffne Eduvidual, um ihn zu prüfen oder zu bearbeiten.", "This draft contains formatting. Open Eduvidual to review or edit it."))
                    }
                    if !status.canEdit && !status.canSubmit && status.state != "submitted" {
                        Text(tr("Das Bearbeiten und Abgeben ist für diesen Stand derzeit in der App nicht verfügbar.", "Editing and submission are currently unavailable in the app for this assignment."))
                    }
                }
            }
            if status == nil, let offlineDraft {
                Section(tr("Offline-Entwurf", "Offline draft")) {
                    Text(offlineDraft)
                    Text(tr("Dieser Entwurf liegt verschlüsselt auf dem Gerät und ist nicht in Eduvidual. Lade den Status online neu, um ihn zu bearbeiten und zu speichern.",
                            "This draft is stored encrypted on this device and is not in Eduvidual. Reload the status online to edit and save it.")).font(Theme.font(.caption))
                }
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
        .navigationTitle(tr("Online-Text", "Online text"))
        .task { await load() }
        .onChange(of: text) { _, value in persistText(value) }
        .confirmationDialog(tr("Gespeicherten Entwurf endgültig abgeben?", "Submit the saved draft for grading?"), isPresented: $confirmSubmit, titleVisibility: .visible) {
            Button(tr("Endgültig abgeben", "Submit for grading"), role: .destructive) {
                if let status { Task { await submit(status) } }
            }
            Button(tr("Abbrechen", "Cancel"), role: .cancel) { }
        } message: {
            Text(tr("Damit reichst du den gespeicherten Entwurf zur Bewertung ein.", "This sends your saved draft for grading."))
        }
    }

    @ViewBuilder private func submissionControls(_ status: EduvidualOnlineTextStatus) -> some View {
        if status.statementRequired, let statementText = status.statementText {
            Text(statementText)
            Toggle(tr("Ich akzeptiere die Abgabeerklärung.", "I accept the submission statement."), isOn: $statement)
                .disabled(busy || needsReload)
        }
        Button(tr("Endgültig abgeben", "Submit for grading")) { confirmSubmit = true }
            .disabled(busy || needsReload || (status.statementRequired && !statement))
    }

    private func statusText(_ value: String) -> String {
        switch value {
        case "submitted": return tr("Abgegeben", "Submitted")
        case "draft": return tr("Entwurf", "Draft")
        case "reopened": return tr("Erneut geöffnet", "Reopened")
        case "new", "open": return tr("Offen", "Open")
        default: return tr("Unbekannt", "Unknown")
        }
    }

    @MainActor private func load() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let previous = status
        statement = false
        error = nil
        notice = nil
        do {
            let value = try await client.moodleOnlineTextStatus(courseID: courseID, assignmentID: assignmentID)
            try Task.checkCancellation()
            status = value
            needsReload = false
            offlineDraft = nil
            if previous == nil || previous != value || value.state == "submitted" {
                text = value.editableText ?? ""
            }
            restoreDraft(value)
            if let previous, previous != value { onChange() }
        } catch {
            if status == nil, let id = scope?.identity {
                offlineDraft = DraftKeyVault.store()?.load(profile: id.profile, account: id.account, assignment: assignmentID, kind: Self.kind)?.text
            }
            needsReload = true
            self.error = tr("Status konnte nicht geladen werden. Bitte erneut versuchen.", "Could not load the status. Please try again.")
        }
    }

    @MainActor private func save(_ expected: EduvidualOnlineTextStatus) async {
        guard !busy, !needsReload, status == expected, expected.canEdit else { return }
        busy = true
        defer { busy = false }
        statement = false
        error = nil
        notice = nil
        do {
            let value = try await client.moodleSaveOnlineText(courseID: courseID, assignmentID: assignmentID, expected: expected, text: text)
            status = value
            text = value.editableText ?? ""
            notice = tr("Entwurf in Eduvidual gespeichert.", "Draft saved in Eduvidual.")
            onChange()
        } catch { writeFailed(error) }
    }

    @MainActor private func submit(_ expected: EduvidualOnlineTextStatus) async {
        guard !busy, !needsReload, status == expected, expected.canSubmit, text == expected.editableText,
              !expected.statementRequired || statement else { return }
        busy = true
        defer { busy = false }
        error = nil
        notice = nil
        do {
            status = try await client.moodleSubmitOnlineText(courseID: courseID, assignmentID: assignmentID, expected: expected, acceptStatement: statement)
            statement = false
            notice = tr("Eduvidual bestätigt die Abgabe.", "Eduvidual confirms the submission.")
            onChange()
        } catch { writeFailed(error) }
    }

    private static let kind = "text"

    private func persistText(_ value: String) {
        guard let id = scope?.identity, let store = DraftKeyVault.store(), let status, let saved = status.editableText, status.canEdit, status.state != "submitted" else { return }
        let draft = EduvidualDraft(text: value == saved ? nil : value, savedAt: Date())
        if !store.save(draft, profile: id.profile, account: id.account, assignment: assignmentID, kind: Self.kind) {
            error = tr("Der Entwurf konnte nicht lokal gespeichert werden.", "The draft could not be stored on this device.")
        }
    }

    /// Ein lokaler Entwurf ersetzt den Text im Editor; er ist nicht in Eduvidual, bis du ihn speicherst.
    private func restoreDraft(_ value: EduvidualOnlineTextStatus) {
        guard let id = scope?.identity, let store = DraftKeyVault.store() else { return }
        guard value.canEdit, let saved = value.editableText, value.state != "submitted",
              let local = store.load(profile: id.profile, account: id.account, assignment: assignmentID, kind: Self.kind)?.text, local != saved else {
            store.discard(profile: id.profile, assignment: assignmentID, kind: Self.kind)
            return
        }
        text = local
        notice = tr("Lokaler Entwurf wiederhergestellt. Er ist noch nicht in Eduvidual.", "Local draft restored. It is not in Eduvidual yet.")
    }

    @MainActor private func writeFailed(_ failure: Error) {
        needsReload = true
        statement = false
        switch failure as? SchoolClient.OnlineTextError {
        case .resultUnknown:
            error = tr("Eduvidual hat den Vorgang nicht bestätigt. Lade zuerst den aktuellen Status.", "Eduvidual did not confirm the action. Reload the current status first.")
        default:
            error = tr("Der Vorgang konnte nicht gestartet werden. Lade den aktuellen Status.", "Could not start the action. Reload the current status.")
        }
    }
}
