import SwiftUI

struct EduvidualForumDraft {
    var subject: String
    var text = ""
    var resultUnknown = false
}

struct EduvidualForumComposer: View {
    let action: EduvidualForumWrite
    let client: SchoolClient
    let scopeID: Int
    let targetID: Int
    let generation: Int
    let language: String
    @Binding var draft: EduvidualForumDraft
    let onConfirmed: (Int) -> Void
    let onUncertain: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var sending = false
    @State private var failure: String?

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        NavigationStack {
            LookForm {
                Section {
                    TextField(tr("Betreff", "Subject"), text: $draft.subject)
                    TextEditor(text: $draft.text)
                        .accessibilityLabel(tr("Nachricht", "Message"))
                        .frame(minHeight: 160)
                }
                .disabled(sending)
                if draft.resultUnknown {
                    Text(tr("Eduvidual hat das Senden nicht bestätigt. Prüfe das Forum, bevor du den Beitrag erneut verfasst. Dein Text bleibt hier, bis du die Forumsseite verlässt.",
                            "Eduvidual did not confirm the post. Check the forum before composing it again. Your text stays here until you leave the forum screen."))
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    Text(tr("Der Entwurf bleibt gespeichert, solange du auf dieser Forumsseite bist.",
                            "The draft is kept while you remain on this forum screen."))
                        .font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                }
                if let failure { Text(failure).foregroundStyle(Theme.cancelled) }
                if sending { ProgressView() }
            }
            .navigationTitle(action == .topic ? tr("Neues Thema", "New topic") : tr("Antworten", "Reply"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Schließen", "Close")) { dismiss() }.disabled(sending)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Senden", "Send")) { Task { await send() } }
                        .disabled(sending || draft.resultUnknown || !isValid)
                }
            }
        }
        .interactiveDismissDisabled(sending)
    }

    private var isValid: Bool {
        (try? action.fields(targetID: targetID, subject: draft.subject, text: draft.text)) != nil
    }

    @MainActor private func send() async {
        guard !sending, !draft.resultUnknown, isValid else { return }
        sending = true
        failure = nil
        defer { sending = false }
        do {
            let id = try await client.moodleSendForum(action, scopeID: scopeID, targetID: targetID, generation: generation,
                                                      subject: draft.subject, text: draft.text)
            onConfirmed(id)
            dismiss()
        } catch EduvidualForumWrite.Failure.resultUnknown {
            draft.resultUnknown = true
            onUncertain()
        } catch {
            failure = tr("Der Beitrag wurde nicht gesendet. Prüfe deine Verbindung und die Berechtigung im Forum.",
                         "The post could not be sent. Check your connection and your permission to post in the forum.")
        }
    }
}
