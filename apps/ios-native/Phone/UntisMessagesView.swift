import SwiftUI

private let blue = Color(red: 37 / 255, green: 99 / 255, blue: 235 / 255)

struct UntisMessagesView: View {
    let client: SchoolClient
    let language: String
    var server = ""
    var schoolName = ""
    var username = ""
    /// Offline-Kopie nur, wenn der Nutzer „Anmeldung merken“ gewählt hat.
    var keepOffline = false
    private let cache = TimetableCache()
    @State private var messages: [UntisMessage] = []
    @State private var loading = false
    @State private var loaded = false
    @State private var failure: String?
    @State private var cachedAt: Date?
    @State private var webURL: URL?
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        List {
            if let cachedAt {
                LabeledContent(tr("Offline-Stand", "Offline snapshot"), value: cachedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if loading && !loaded { ProgressView() }
            if let failure {
                Text(failure).foregroundStyle(.red)
                Button(tr("Erneut versuchen", "Try again")) { Task { await load() } }.disabled(loading)
            }
            if loaded && messages.isEmpty && failure == nil {
                Text(tr("Keine Nachrichten.", "No messages.")).foregroundStyle(.secondary)
            }
            ForEach(messages) { message in
                NavigationLink {
                    UntisMessageDetailView(message: message, language: language, client: client, webURL: webURL, offline: cachedAt != nil) { update($0) }
                } label: { row(message) }
            }
        }
        .navigationTitle(tr("Nachrichten", "Messages"))
        .task { await load() }
        .refreshable { await load() }
    }

    private func row(_ message: UntisMessage) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(message.isRead ? Color.clear : blue).frame(width: 8, height: 8).padding(.top, 6)
                .accessibilityLabel(message.isRead ? "" : tr("Ungelesen", "Unread"))
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(message.subject.isEmpty ? "–" : message.subject).font(.headline).fontWeight(message.isRead ? .regular : .bold).lineLimit(1)
                    if message.hasAttachments { Image(systemName: "paperclip").foregroundStyle(.secondary).accessibilityLabel(tr("Anhänge", "Attachments")) }
                }
                let meta = [message.sender.isEmpty ? "" : tr("Von \(message.sender)", "From \(message.sender)"),
                            message.sentDateTime.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty { Text(meta).font(.caption).foregroundStyle(.secondary) }
                let preview = UntisMessages.plainText(message.body)
                if !preview.isEmpty { Text(preview).font(.subheadline).foregroundStyle(.secondary).lineLimit(2) }
            }
        }
    }

    private func update(_ message: UntisMessage) {
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[index] = message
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
        }
        webURL = await client.untisWebURL(fragment: "/messages")
        do {
            let fresh = try await client.untisMessages()
            try Task.checkCancellation()
            messages = UntisMessages.sorted(UntisMessages.merge(fresh: fresh, previous: messages))
            loaded = true
            cachedAt = nil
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
    @State var message: UntisMessage
    let language: String
    let client: SchoolClient
    let webURL: URL?
    let offline: Bool
    let onUpdate: (UntisMessage) -> Void
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        let text = UntisMessages.plainText(message.body)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(message.subject.isEmpty ? "–" : message.subject).font(.title2.bold())
                let meta = [message.sender.isEmpty ? "" : tr("Von \(message.sender)", "From \(message.sender)"),
                            message.sentDateTime.map { $0.formatted(date: .complete, time: .shortened) } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty { Text(meta).font(.caption).foregroundStyle(.secondary) }
                Divider()
                Text(Self.linked(text.isEmpty ? tr("Diese Nachricht hat keinen Text.", "This message has no text.") : text)).textSelection(.enabled)
                if !message.fullLoaded && !text.isEmpty {
                    Text(tr("Nur die Vorschau ist verfügbar.", "Only the preview is available.")).font(.caption).foregroundStyle(.secondary)
                }
                if !message.attachments.isEmpty {
                    Text(tr("Anhänge", "Attachments")).font(.headline).padding(.top, 8)
                    ForEach(message.attachments) { attachment in
                        let title = attachment.name.isEmpty ? tr("Anhang", "Attachment") : attachment.name
                        if let url = attachment.openableURL { Link(destination: url) { Label(title, systemImage: "paperclip") } }
                        else if let webURL { Link(destination: webURL) { Label("\(title) – " + tr("in WebUntis öffnen", "open in WebUntis"), systemImage: "paperclip") } }
                        else { Label(title, systemImage: "paperclip").foregroundStyle(.secondary) }
                    }
                } else if message.hasAttachments, let webURL {
                    Link(destination: webURL) { Label(tr("In WebUntis öffnen", "Open in WebUntis"), systemImage: "arrow.up.right.square") }.padding(.top, 8)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding()
        }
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
