import SwiftUI

/// Neue WebUntis-Nachricht oder Antwort. Gesendet wird genau einmal und erst nach der Rückfrage; der Entwurf bleibt, bis WebUntis bestätigt.
struct MessageComposer: View {
    @Environment(SchoolData.self) private var data
    @Environment(\.dismiss) private var dismiss
    let reply: UntisMessage?
    let language: String
    @State private var stored = StoredMessageDraft()
    @State private var box: MessageDraftBox?
    @State private var draftFailed = false
    @State private var importing = false
    @State private var confirming = false
    @State private var sending = false
    @State private var sent = false
    @State private var failure: String?

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    private var rules: UntisMessagePermissions? { data.messageRules.value }

    var body: some View {
        NavigationStack {
            LookForm {
                Section {
                    recipient
                    TextField(tr("Nachricht", "Message"), text: $stored.draft.content, axis: .vertical).lineLimit(6...20)
                }.disabled(sending)
                if (rules?.maxFileCount ?? 0) > 0, (rules?.maxFileSize ?? 0) > 0 { files }
                Section { notes }
            }
            .navigationTitle(reply == nil ? tr("Neue Nachricht", "New message") : tr("Antworten", "Reply"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Schließen", "Close")) { dismiss() }.disabled(sending) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(sending ? tr("Wird gesendet …", "Sending…") : tr("Senden", "Send")) { confirming = true }.disabled(sending || !isReady)
                }
            }
            .confirmationDialog(question, isPresented: $confirming, titleVisibility: .visible) {
                Button(tr("Senden", "Send")) { Task { await send() } }
            } message: { Text(detail) }
        }
        .interactiveDismissDisabled(sending)
        .onAppear {
            guard box == nil else { return }
            let box = MessageDraftBox.untis(data, reply: reply?.id)
            self.box = box
            if let saved = box.load() { stored = saved }
        }
        .task(id: stored) {
            // Kurz warten: Nicht jeder Buchstabe muss einzeln verschlüsselt werden.
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { keep() }
        }
        .onDisappear { keep() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item], allowsMultipleSelection: true) { add($0) }
    }

    private var isReady: Bool {
        stored.draft.isComplete(reply: reply != nil) && (stored.draft.files.isEmpty || rules?.problem(with: stored.draft.files) == nil)
    }

    private var names: String { reply?.sender ?? stored.draft.recipients.map(\.name).joined(separator: ", ") }
    private var question: String { tr("An \(names) senden?", "Send to \(names)?") }
    private var detail: String {
        stored.unclear ? tr("Ein früherer Versuch könnte angekommen sein. Die Nachricht käme dann doppelt an.", "An earlier attempt may have arrived. The message would then arrive twice.")
            : tr("WebUntis stellt die Nachricht sofort zu.", "WebUntis delivers the message right away.")
    }

    // MARK: Teile

    @ViewBuilder private var recipient: some View {
        if let reply {
            LabeledContent(tr("An", "To"), value: reply.sender)
            LabeledContent(tr("Betreff", "Subject"), value: UntisWrite.replySubject(reply.subject))
        } else {
            NavigationLink { RecipientPicker(selection: $stored.draft.recipients, language: language) } label: {
                LabeledContent(tr("An", "To"), value: names.isEmpty ? tr("Auswählen", "Choose") : names)
            }
            TextField(tr("Betreff", "Subject"), text: $stored.draft.subject)
        }
    }

    private var files: some View {
        Section(tr("Anhänge", "Attachments")) {
            ForEach(Array(stored.draft.files.enumerated()), id: \.offset) { index, file in
                LabeledContent {
                    Button(tr("Entfernen", "Remove")) { stored.draft.files.remove(at: index) }.buttonStyle(.borderless)
                } label: {
                    VStack(alignment: .leading) {
                        Text(file.name)
                        Text(MaterialStore.format(file.data.count)).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            Button(tr("Datei hinzufügen", "Add file")) { importing = true }
            if let rules {
                Text(tr("Höchstens \(rules.maxFileCount) Dateien mit je \(MaterialStore.format(rules.maxFileSize)).", "At most \(rules.maxFileCount) files of \(MaterialStore.format(rules.maxFileSize)) each."))
                    .font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                if !stored.draft.files.isEmpty, let problem = rules.problem(with: stored.draft.files) { Text(text(problem)).foregroundStyle(Theme.cancelled) }
            }
        }.disabled(sending)
    }

    @ViewBuilder private var notes: some View {
        if let failure { Text(failure).foregroundStyle(Theme.cancelled) }
        if stored.unclear, !sending {
            Text(tr("Unklar, ob es angekommen ist. Sieh unter „Gesendet“ oder in WebUntis nach, bevor du noch einmal sendest.",
                    "It is unclear whether it arrived. Check “Sent” or WebUntis before sending again.")).foregroundStyle(Theme.cancelled)
        }
        Text(draftFailed || box?.isAvailable == false
             ? tr("Der Entwurf kann auf diesem Gerät nicht gespeichert werden.", "The draft cannot be stored on this device.")
             : tr("Der Entwurf bleibt auf diesem Gerät, bis die Nachricht gesendet ist.", "The draft stays on this device until the message is sent."))
            .font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
    }

    private func text(_ problem: UntisMessagePermissions.FileProblem) -> String {
        switch problem {
        case .tooMany: return tr("Zu viele Dateien.", "Too many files.")
        case .tooLarge: return tr("Eine Datei ist zu groß.", "A file is too large.")
        case .invalid: return tr("Eine Datei ist leer oder hat einen ungültigen Namen.", "A file is empty or has an invalid name.")
        }
    }

    // MARK: Ablauf

    private func keep() {
        guard let box, !sent, box.isAvailable else { return }
        draftFailed = !box.save(stored)
    }

    private func add(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else { return }
        var skipped = 0
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            guard size <= rules?.maxFileSize ?? 0, let bytes = try? Data(contentsOf: url) else { skipped += 1; continue }
            stored.draft.files.append(UntisFile(name: url.lastPathComponent, data: bytes))
        }
        failure = skipped == 0 ? nil : tr("\(skipped) Datei(en) sind zu groß oder nicht lesbar.", "\(skipped) file(s) are too large or cannot be read.")
    }

    private func send() async {
        guard !sending, isReady else { return }
        sending = true
        failure = nil
        // Vor dem Senden: Beendet das System die App mittendrin, ist der Ausgang beim nächsten Öffnen als unklar vermerkt.
        let before = stored.unclear
        stored.unclear = true
        keep()
        let outcome = await data.sendMessage(stored.draft, reply: reply)
        sending = false
        switch outcome {
        case .done:
            sent = true
            box?.discard()
            dismiss()
        case .unknown: break
        case .notSent:
            stored.unclear = before
            failure = tr("Die Nachricht wurde nicht gesendet.", "The message was not sent.")
        case .forbidden:
            stored.unclear = before
            failure = tr("Deine Schule erlaubt das hier nicht. Die Nachricht wurde nicht gesendet.", "Your school does not allow this here. The message was not sent.")
        }
        keep()
    }
}

/// Personen, denen die Schule das Schreiben erlaubt.
private struct RecipientPicker: View {
    @Environment(SchoolData.self) private var data
    @Binding var selection: [UntisRecipient]
    let language: String
    @State private var query = ""

    var body: some View {
        EduvidualReadView(language: language, resource: "recipients", untis: .school, fetch: { [client = data.client] in try await client.untisRecipients() }) { people in
            if let people {
                let shown = people.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.detail.localizedCaseInsensitiveContains(query) }
                if shown.isEmpty { Text(language == "en" ? "Nobody found." : "Niemand gefunden.").foregroundStyle(Theme.textSecondary) }
                ForEach(shown) { row($0) }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always))
        .navigationTitle(language == "en" ? "Recipients" : "Empfänger").navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ person: UntisRecipient) -> some View {
        let chosen = selection.contains { $0.id == person.id }
        return Button {
            Haptics.tap()
            if chosen { selection.removeAll { $0.id == person.id } } else { selection.append(person) }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name).foregroundStyle(Theme.textPrimary)
                    if !person.detail.isEmpty { Text(person.detail).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary) }
                }
                Spacer(minLength: 0)
                if chosen { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
