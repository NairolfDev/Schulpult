import SwiftUI

/// Nachrichten: Posteingang und Gesendetes aus WebUntis, dazu Direktnachrichten aus Eduvidual, soweit freigegeben.
struct UntisMessagesView: View {
    private enum Box: Hashable { case inbox, sent, eduvidual }

    @Environment(SchoolData.self) private var data
    let language: String
    @State private var webURL: URL?
    @State private var picked = Box.inbox
    @State private var composing = false
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    private var rules: UntisMessagePermissions? { data.messageRules.denied ? nil : data.messageRules.value }
    private var boxes: [Box] {
        var out = [Box.inbox]
        if rules?.showSent == true, !data.sentMessages.denied { out.append(.sent) }
        if data.hasDirectMessages, !data.conversations.denied { out.append(.eduvidual) }
        return out
    }
    /// Fällt ein Bereich weg, gilt wieder der Posteingang.
    private var box: Box { boxes.contains(picked) ? picked : .inbox }

    var body: some View {
        VStack(spacing: 0) {
            if boxes.count > 1 { tabs }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch box {
                    case .inbox: list(data.messages, sent: false)
                    case .sent: list(data.sentMessages, sent: true)
                    case .eduvidual: ConversationList(language: language)
                    }
                }
                .padding(Theme.pageInsets)
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await load(.force) }
        }
        .canvasBackground(margin: true)
        .navigationTitle(tr("Nachrichten", "Messages"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if box != .eduvidual, rules?.canWrite == true {
                    Button { composing = true } label: { Label(tr("Neue Nachricht", "New message"), systemImage: "square.and.pencil") }
                }
            }
        }
        .sheet(isPresented: $composing) { MessageComposer(reply: nil, language: language) }
        .task {
            webURL = await data.client.untisWebURL(fragment: "/messages")
            await data.loadMessageRules()
            await load(.normal)
        }
        .onChange(of: box) { _, _ in Task { await load(.normal) } }
    }

    private func load(_ mode: LoadMode) async {
        switch box {
        case .inbox:
            await data.loadMessages(mode)
            await data.loadMessageStatus(mode)
        case .sent: await data.loadSentMessages(mode)
        case .eduvidual:
            await data.loadConversations(mode)
            await data.loadDirectUnread(mode)
        }
    }

    private var tabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) { ForEach(boxes, id: \.self) { tab($0) } }.padding(Theme.insets(vertical: 12))
        }
    }

    private func tab(_ item: Box) -> some View {
        let count = item == .inbox ? data.schoolUnread : item == .eduvidual ? data.directUnread.value ?? 0 : 0
        return Button { Haptics.tap(); picked = item } label: {
            HStack(spacing: 6) {
                Text(name(item))
                if count > 0 { CountBadge(count: count) }
            }.choice(box == item)
        }.buttonStyle(.plain).accessibilityAddTraits(box == item ? .isSelected : [])
    }

    private func name(_ item: Box) -> String {
        switch item {
        case .inbox: return tr("Schule", "School")
        case .sent: return tr("Gesendet", "Sent")
        case .eduvidual: return "Eduvidual"
        }
    }

    @ViewBuilder private func list(_ entry: Entry<[UntisMessage]>, sent: Bool) -> some View {
        let messages = entry.state == .forbidden ? [] : entry.value ?? []
        LoadNotice(state: entry.state, message: untisErrorText(entry.error, language: language), savedAt: entry.savedAt,
                   language: language) { Task { await load(.force) } }
        if entry.state == .firstLoad { PlaceholderRows(rows: 4, language: language) }
        if messages.isEmpty, entry.state == .content || entry.state == .contentStale {
            VStack(spacing: 8) {
                Image(systemName: "envelope.open").font(Theme.font(.largeTitle)).foregroundStyle(Theme.textSecondary)
                Text(tr("Keine Nachrichten.", "No messages.")).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
            }.frame(maxWidth: .infinity).padding(.vertical, 32).schulpultCard()
        }
        ForEach(messages) { message in
            NavigationLink {
                UntisMessageDetailView(message: message, language: language, webURL: webURL, sent: sent)
            } label: { UntisMessageRow(message: message, sent: sent, language: language) }.buttonStyle(.plain)
        }
    }
}

private struct UntisMessageRow: View {
    let message: UntisMessage
    let sent: Bool
    let language: String
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Circle().fill(message.isRead ? Color.clear : Theme.accent).frame(width: 9, height: 9).padding(.top, 6)
                .accessibilityLabel(message.isRead ? "" : tr("Ungelesen", "Unread"))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(message.subject.isEmpty ? "–" : message.subject)
                        .font(Theme.font(.body, message.isRead ? .regular : .bold))
                        .foregroundStyle(Theme.textPrimary).lineLimit(1)
                    if message.hasAttachments {
                        Image(systemName: "paperclip").font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                            .accessibilityLabel(tr("Anhänge", "Attachments"))
                    }
                    if message.needsConfirmation == true {
                        Image(systemName: "checkmark.seal").font(Theme.font(.caption)).foregroundStyle(Theme.substitution)
                            .accessibilityLabel(tr("Lesebestätigung offen", "Read confirmation pending"))
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(Theme.font(.caption, .semibold)).foregroundStyle(Theme.textSecondary)
                }
                let meta = [message.sender.isEmpty ? "" : sent ? tr("An \(message.sender)", "To \(message.sender)") : tr("Von \(message.sender)", "From \(message.sender)"),
                            message.sentDateTime.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty { Text(meta).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary) }
                let preview = UntisMessages.plainText(message.body)
                if !preview.isEmpty { Text(preview).font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary).lineLimit(2) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .schulpultCard(padding: 14)
        .contentShape(Rectangle())
    }
}
