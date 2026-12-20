import SwiftUI

struct UntisMessagesView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
    let client: SchoolClient
    let language: String
    var server = ""
    var schoolName = ""
    var username = ""
    /// Offline-Kopie nur, wenn der Nutzer „Anmeldung merken“ gewählt hat.
    var keepOffline = false
    var onUnreadChanged: (Int) -> Void = { _ in }
    private let cache = TimetableCache()
    @State private var messages: [UntisMessage] = []
    @State private var loading = false
    @State private var loaded = false
    @State private var failure: String?
    @State private var cachedAt: Date?
    @State private var webURL: URL?
    private var accent: Color { Theme.accent(key: appearance.accentKey, dark: colorScheme == .dark) }
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let cachedAt {
                    Label(tr("Offline-Stand", "Offline snapshot") + " · " + cachedAt.formatted(date: .abbreviated, time: .shortened), systemImage: "externaldrive")
                        .font(.caption).foregroundStyle(Theme.textSecondary)
                }
                if loading && !loaded {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 32)
                }
                if let failure {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(failure).font(.subheadline).foregroundStyle(Theme.cancelled)
                        Button(tr("Erneut versuchen", "Try again")) { Task { await load() } }
                            .font(.subheadline.weight(.semibold)).foregroundStyle(accent).disabled(loading)
                    }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
                }
                if loaded && messages.isEmpty && failure == nil {
                    VStack(spacing: 8) {
                        Image(systemName: "envelope.open").font(.largeTitle).foregroundStyle(Theme.textTertiary)
                        Text(tr("Keine Nachrichten.", "No messages.")).font(.headline).foregroundStyle(Theme.textPrimary)
                    }.frame(maxWidth: .infinity).padding(.vertical, 32).schulpultCard()
                }
                ForEach(messages) { message in
                    NavigationLink {
                        UntisMessageDetailView(message: message, language: language, client: client, webURL: webURL, offline: cachedAt != nil) { update($0) }
                    } label: { row(message) }.buttonStyle(.plain)
                }
            }
            .padding(Theme.pagePadding)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .canvasBackground()
        .navigationTitle(tr("Nachrichten", "Messages"))
        .task { await load() }
        .refreshable { await load() }
    }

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

    private func update(_ message: UntisMessage) {
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[index] = message
        onUnreadChanged(UntisMessages.unreadCount(messages))
        persist(at: nil)
    }

    private func persist(at date: Date?) {
        guard keepOffline else { return }
        cache.saveMessages(messages, server: server, school: schoolName, username: username, at: date ?? cachedAt ?? Date())
    }

    @MainActor private func load() async {
        guard !loading else { return }
        loading = true; failure = nil
        defer { loading = false }
        if !loaded, keepOffline, let snapshot = cache.loadMessages(server: server, school: schoolName, username: username) {
            messages = UntisMessages.sorted(snapshot.messages)
            loaded = true
            cachedAt = snapshot.savedAt
            onUnreadChanged(UntisMessages.unreadCount(messages))
        }
        webURL = await client.untisWebURL(fragment: "/messages")
        do {
            let fresh = try await client.untisMessages()
            try Task.checkCancellation()
            messages = UntisMessages.sorted(UntisMessages.merge(fresh: fresh, previous: messages))
            loaded = true
            cachedAt = nil
            onUnreadChanged(UntisMessages.unreadCount(messages))
            persist(at: Date())
        } catch {
            guard !Task.isCancelled else { return }
            switch error {
            case SchoolClient.UntisModuleError.permission: failure = tr("Für Nachrichten fehlt die Berechtigung.", "You do not have permission for messages.")
            case SchoolClient.UntisModuleError.unavailable: failure = tr("Nachrichten sind an deiner Schule nicht verfügbar.", "Messages are unavailable at your school.")
            case SchoolClient.UntisModuleError.sessionExpired: failure = tr("Die Sitzung ist abgelaufen. Bitte erneut anmelden.", "Your session expired. Please sign in again.")
            default: failure = tr("Nachrichten konnten nicht geladen werden. Bitte erneut versuchen.", "Could not load messages. Please try again.")
            }
            if cachedAt == nil && loaded { cachedAt = Date() }
        }
    }
}

private struct UntisMessageDetailView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
    @State var message: UntisMessage
    let language: String
    let client: SchoolClient
    let webURL: URL?
    let offline: Bool
    let onUpdate: (UntisMessage) -> Void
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
        .task { await open() }
    }

    /// Lädt den Volltext (WebUntis markiert dabei als gelesen); ohne Netz wird nur lokal als gelesen markiert.
    @MainActor private func open() async {
        guard !(message.fullLoaded && message.isRead) else { return }
        var next = message
        if !offline, let opened = try? await client.untisMessageDetail(message) { next = opened }
        else { next.isRead = true }
        message = next
        onUpdate(next)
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
