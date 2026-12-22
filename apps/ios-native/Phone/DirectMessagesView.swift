import SwiftUI

/// Bestehende Unterhaltungen aus Eduvidual, als Karten im Nachrichtenbereich.
struct ConversationList: View {
    @Environment(SchoolData.self) private var data
    let language: String
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        let entry = data.conversations, list = entry.state == .forbidden ? [] : entry.value ?? []
        LoadNotice(state: entry.state, message: entry.error.map { eduvidualErrorText($0, language: language) } ?? "", savedAt: entry.savedAt, language: language) {
            Task { await data.loadConversations(.force) }
        }
        if entry.state == .firstLoad { PlaceholderRows(rows: 4, language: language) }
        if list.isEmpty, entry.state == .content || entry.state == .contentStale {
            Text(tr("Keine Unterhaltungen.", "No conversations.")).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
                .frame(maxWidth: .infinity).padding(.vertical, 32).schulpultCard()
        }
        ForEach(list) { conversation in
            NavigationLink { ConversationView(conversation: conversation, language: language) } label: { row(conversation) }.buttonStyle(.plain)
        }
    }

    private func row(_ conversation: EduvidualConversation) -> some View {
        HStack(alignment: .top, spacing: 12) {
            AvatarCircle(name: conversation.name, size: 40)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(conversation.name.isEmpty ? "–" : conversation.name).font(Theme.font(.body, conversation.unread > 0 ? .bold : .regular))
                        .foregroundStyle(Theme.textPrimary).lineLimit(1)
                    Spacer(minLength: 0)
                    if conversation.unread > 0 { CountBadge(count: conversation.unread) }
                }
                if let at = conversation.at { Text(standText(at)).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary) }
                if !conversation.last.isEmpty { Text(conversation.last).font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary).lineLimit(2) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).schulpultCard(padding: 14).contentShape(Rectangle())
    }
}

/// Eine Unterhaltung mit Antwortfeld. Gesendet wird genau einmal, nach der Rückfrage.
struct ConversationView: View {
    @Environment(SchoolData.self) private var data
    let conversation: EduvidualConversation
    let language: String
    @State private var entry = Entry<[EduvidualDirectMessage]>()
    @State private var stored = StoredMessageDraft()
    @State private var box: MessageDraftBox?
    @State private var confirming = false
    @State private var sending = false
    @State private var failure: String?
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    LoadNotice(state: entry.state, message: entry.error.map { eduvidualErrorText($0, language: language) } ?? "", savedAt: entry.savedAt, language: language) {
                        Task { await load(.force) }
                    }
                    if entry.state == .firstLoad { PlaceholderRows(language: language) }
                    ForEach(entry.state == .forbidden ? [] : entry.value ?? []) { bubble($0) }
                }.padding(Theme.pageInsets).frame(maxWidth: 900).frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.bottom)
            .refreshable { await load(.force) }
            if data.offers("core_message_send_messages_to_conversation") { composer }
        }
        .canvasBackground(margin: true)
        .navigationTitle(conversation.name).navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard box == nil else { return }
            let box = MessageDraftBox.eduvidual(data, conversation: conversation.id)
            self.box = box
            if let saved = box.load() { stored = saved }
        }
        .task { await open() }
        .task(id: stored) {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { box?.save(stored) }
        }
        .onDisappear { box?.save(stored) }
    }

    private func bubble(_ message: EduvidualDirectMessage) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(UntisMessageDetailView.linked(message.text)).foregroundStyle(Theme.textPrimary).textSelection(.enabled)
            Text([message.sender, message.at.map { standText($0) } ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
        }
        .schulpultCard(padding: 12, fill: message.mine ? Theme.nested : nil)
        .padding(message.mine ? .leading : .trailing, 40)
        .frame(maxWidth: .infinity, alignment: message.mine ? .trailing : .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel((message.mine ? tr("Ich: ", "Me: ") : "") + message.text)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let failure { Text(failure).font(Theme.font(.caption)).foregroundStyle(Theme.cancelled) }
            if stored.unclear, !sending {
                Text(tr("Unklar, ob es angekommen ist. Sieh oben nach, bevor du noch einmal sendest.", "It is unclear whether it arrived. Check above before sending again."))
                    .font(Theme.font(.caption)).foregroundStyle(Theme.cancelled)
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField(tr("Nachricht", "Message"), text: $stored.draft.content, axis: .vertical).lineLimit(1...6).disabled(sending)
                    .padding(12).background(Theme.control.fill(Theme.surface)).overlay(Theme.control.strokeBorder(Theme.border, lineWidth: 1))
                Button { confirming = true } label: {
                    Image(systemName: "paperplane.fill").foregroundStyle(ready ? Theme.accent : Theme.textSecondary).frame(width: 44, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(!ready).accessibilityLabel(tr("Senden", "Send"))
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .confirmationDialog(tr("An \(conversation.name) senden?", "Send to \(conversation.name)?"), isPresented: $confirming, titleVisibility: .visible) {
            Button(tr("Senden", "Send")) { Task { await send() } }
        }
    }

    private var ready: Bool { !sending && !stored.draft.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func open() async {
        if entry.snapshot == nil {
            let saved = await fetch(.saved)
            if entry.snapshot == nil { entry.snapshot = saved.snapshot }
        }
        // Mit Ungelesenem ist der gespeicherte Stand sicher alt.
        await load(conversation.unread > 0 ? .force : .normal)
        guard conversation.unread > 0, entry.failure == nil, data.offers("core_message_mark_all_conversation_messages_as_read"),
              (try? await data.client.markConversationRead(conversation.id)) != nil else { return }
        await data.loadConversations(.afterWrite)
        await data.loadDirectUnread(.afterWrite)
    }

    private func fetch(_ mode: LoadMode) async -> Entry<[EduvidualDirectMessage]> {
        let client = data.client, id = conversation.id
        return await data.eduvidual([EduvidualDirectMessage].self, "chat-\(id)", mode) { try await client.directMessages(id) }
    }

    private func load(_ mode: LoadMode) async {
        entry.loading = true
        let next = await fetch(mode)
        if Task.isCancelled { entry.loading = false } else { entry = next }
    }

    private func send() async {
        guard ready else { return }
        sending = true
        failure = nil
        let before = stored.unclear, text = stored.draft.content.trimmingCharacters(in: .whitespacesAndNewlines)
        stored.unclear = true
        box?.save(stored)
        let outcome = await data.sendDirectMessage(conversation.id, text: text)
        sending = false
        switch outcome {
        case .done:
            stored = StoredMessageDraft()
            box?.discard()
        case .unknown: break
        case .notSent, .forbidden:
            stored.unclear = before
            failure = tr("Die Nachricht wurde nicht gesendet.", "The message was not sent.")
        }
        await load(.afterWrite)
    }
}
