import SwiftUI

struct UntisMessagesView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
    @Environment(SchoolData.self) private var data
    let language: String
    @State private var webURL: URL?
    private var accent: Color { Theme.accent(key: appearance.accentKey, dark: colorScheme == .dark) }
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                LoadNotice(state: data.messages.state, message: untisErrorText(data.messages.error, language: language), savedAt: data.messages.savedAt,
                           language: language) { Task { await data.loadMessages(.force) } }
                if data.messages.state == .firstLoad { PlaceholderRows(rows: 4, language: language) }
                if messages.isEmpty, data.messages.state == .content || data.messages.state == .contentStale {
                    VStack(spacing: 8) {
                        Image(systemName: "envelope.open").font(.largeTitle).foregroundStyle(Theme.textTertiary)
                        Text(tr("Keine Nachrichten.", "No messages.")).font(.headline).foregroundStyle(Theme.textPrimary)
                    }.frame(maxWidth: .infinity).padding(.vertical, 32).schulpultCard()
                }
                ForEach(messages) { message in
                    NavigationLink {
                        UntisMessageDetailView(message: message, language: language, webURL: webURL)
                    } label: { row(message) }.buttonStyle(.plain)
                }
            }
            .padding(Theme.pagePadding)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .canvasBackground()
        .navigationTitle(tr("Nachrichten", "Messages"))
        .task {
            webURL = await data.client.untisWebURL(fragment: "/messages")
            await data.loadMessages()
        }
        .refreshable { await data.loadMessages(.force) }
    }

    private var messages: [UntisMessage] { data.messages.state == .forbidden ? [] : data.messages.value ?? [] }

    private func row(_ message: UntisMessage) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Circle().fill(message.isRead ? Color.clear : accent).frame(width: 9, height: 9).padding(.top, 6)
                .accessibilityLabel(message.isRead ? "" : tr("Ungelesen", "Unread"))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(message.subject.isEmpty ? "–" : message.subject)
                        .font(.headline).fontWeight(message.isRead ? .medium : .bold)
                        .foregroundStyle(Theme.textPrimary).lineLimit(1)
                    if message.hasAttachments {
                        Image(systemName: "paperclip").font(.caption).foregroundStyle(Theme.textSecondary)
                            .accessibilityLabel(tr("Anhänge", "Attachments"))
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                }
                let meta = [message.sender.isEmpty ? "" : tr("Von \(message.sender)", "From \(message.sender)"),
                            message.sentDateTime.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty { Text(meta).font(.caption).foregroundStyle(Theme.textSecondary) }
                let preview = UntisMessages.plainText(message.body)
                if !preview.isEmpty { Text(preview).font(.subheadline).foregroundStyle(Theme.textSecondary).lineLimit(2) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .schulpultCard(padding: 14)
        .contentShape(Rectangle())
    }
}

private struct UntisMessageDetailView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
    @State var message: UntisMessage
    let language: String
    let webURL: URL?
    @Environment(SchoolData.self) private var data
    private var accent: Color { Theme.accent(key: appearance.accentKey, dark: colorScheme == .dark) }
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        let text = UntisMessages.plainText(message.body)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(message.subject.isEmpty ? "–" : message.subject).font(.title2.bold()).foregroundStyle(Theme.textPrimary)
                    let meta = [message.sender.isEmpty ? "" : tr("Von \(message.sender)", "From \(message.sender)"),
                                message.sentDateTime.map { $0.formatted(date: .complete, time: .shortened) } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
                    if !meta.isEmpty { Text(meta).font(.caption).foregroundStyle(Theme.textSecondary) }
                }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard()

                VStack(alignment: .leading, spacing: 10) {
                    Text(Self.linked(text.isEmpty ? tr("Diese Nachricht hat keinen Text.", "This message has no text.") : text))
                        .foregroundStyle(Theme.textPrimary).textSelection(.enabled)
                    if !message.fullLoaded && !text.isEmpty {
                        Text(tr("Nur die Vorschau ist verfügbar.", "Only the preview is available.")).font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard()

                if !message.attachments.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(tr("Anhänge", "Attachments")).font(.headline).foregroundStyle(Theme.textPrimary)
                        ForEach(message.attachments) { attachment in
                            let title = attachment.name.isEmpty ? tr("Anhang", "Attachment") : attachment.name
                            if let url = attachment.openableURL {
                                Link(destination: url) { Label(title, systemImage: "paperclip").foregroundStyle(accent) }
                            } else if let webURL {
                                Link(destination: webURL) { Label("\(title) – " + tr("in WebUntis öffnen", "open in WebUntis"), systemImage: "paperclip").foregroundStyle(accent) }
                            } else {
                                Label(title, systemImage: "paperclip").foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
                } else if message.hasAttachments, let webURL {
                    Link(destination: webURL) {
                        Label(tr("In WebUntis öffnen", "Open in WebUntis"), systemImage: "arrow.up.right.square")
                            .font(.headline).foregroundStyle(accent).frame(maxWidth: .infinity).schulpultCard(padding: 14)
                    }
                }
            }
            .padding(Theme.pagePadding)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .canvasBackground()
        .navigationBarTitleDisplayMode(.inline)
        .task { message = await data.openMessage(message) }
    }

    /// Nur https-Adressen werden zu Links.
    static func linked(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return result }
        for match in detector.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let url = match.url, url.scheme?.lowercased() == "https",
                  let range = Range(match.range, in: text), let target = Range<AttributedString.Index>(range, in: result) else { continue }
            result[target].link = url
        }
        return result
    }
}
