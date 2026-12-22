import SwiftUI

struct UntisMessageDetailView: View {
    @State var message: UntisMessage
    let language: String
    let webURL: URL?
    var sent = false
    @State private var replying = false
    @State private var confirming = false
    @State private var confirmFailure: String?
    @Environment(SchoolData.self) private var data
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        let text = UntisMessages.plainText(message.body)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(message.subject.isEmpty ? "–" : message.subject).font(Theme.font(.title2, .bold)).foregroundStyle(Theme.textPrimary)
                    let meta = [message.sender.isEmpty ? "" : sent ? tr("An \(message.sender)", "To \(message.sender)") : tr("Von \(message.sender)", "From \(message.sender)"),
                                message.sentDateTime.map { $0.formatted(date: .complete, time: .shortened) } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
                    if !meta.isEmpty { Text(meta).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary) }
                }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard()

                VStack(alignment: .leading, spacing: 10) {
                    Text(Self.linked(text.isEmpty ? tr("Diese Nachricht hat keinen Text.", "This message has no text.") : text))
                        .foregroundStyle(Theme.textPrimary).textSelection(.enabled)
                    if !message.fullLoaded && !text.isEmpty {
                        Text(tr("Nur die Vorschau ist verfügbar.", "Only the preview is available.")).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard()

                if message.needsConfirmation == true { confirmation }
                attachments
                if let history = message.history, !history.isEmpty { replies(history) }
                if canReply {
                    Button { replying = true } label: { Label(tr("Antworten", "Reply"), systemImage: "arrowshape.turn.up.left").mainButton() }.buttonStyle(.plain)
                }
            }
            .padding(Theme.pageInsets)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .canvasBackground(margin: true)
        .navigationBarTitleDisplayMode(.inline)
        .task { message = await data.openMessage(message) }
        .sheet(isPresented: $replying) { MessageComposer(reply: message, language: language) }
    }

    private var canReply: Bool { !sent && message.canReply == true && !data.messageRules.denied }

    /// Die Schule verlangt eine Bestätigung; sie geht erst mit diesem Knopf hinaus.
    private var confirmation: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Die Schule möchte wissen, dass du diese Nachricht gelesen hast.", "The school wants to know that you have read this message.")).foregroundStyle(Theme.textPrimary)
            if let confirmFailure { Text(confirmFailure).font(Theme.font(.subheadline)).foregroundStyle(Theme.cancelled) }
            Button { Task { await confirm() } } label: {
                Label(tr("Lesen bestätigen", "Confirm reading"), systemImage: "checkmark.seal").mainButton(enabled: !confirming)
            }.buttonStyle(.plain).disabled(confirming)
        }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
    }

    private func confirm() async {
        guard !confirming else { return }
        confirming = true
        confirmFailure = nil
        defer { confirming = false }
        let result = await data.confirmMessage(message)
        message = result.message
        switch result.outcome {
        case .done: break
        case .unknown: confirmFailure = tr("Unklar, ob es angekommen ist. Lade die Nachrichten neu, bevor du noch einmal bestätigst.",
                                           "It is unclear whether it arrived. Reload your messages before confirming again.")
        case .forbidden: confirmFailure = tr("Deine Schule erlaubt das hier nicht.", "Your school does not allow this here.")
        case .notSent: confirmFailure = tr("Die Bestätigung wurde nicht gesendet.", "The confirmation was not sent.")
        }
    }

    private func replies(_ history: [UntisReply]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("Verlauf", "History")).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
            ForEach(Array(history.enumerated()), id: \.offset) { _, reply in
                VStack(alignment: .leading, spacing: 3) {
                    Text([reply.sender, reply.sentDateTime.map { standText($0) } ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                    Text(Self.linked(UntisMessages.plainText(reply.body))).foregroundStyle(Theme.textPrimary).textSelection(.enabled)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
    }

    @ViewBuilder private var attachments: some View {
        if !message.attachments.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(tr("Anhänge", "Attachments")).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
                ForEach(message.attachments) { attachment in
                    let title = attachment.name.isEmpty ? tr("Anhang", "Attachment") : attachment.name
                    if let id = attachment.storageID {
                        RemoteFileRow(name: title, language: language) { [client = data.client] in try await client.untisAttachment(id) }
                    } else if let url = attachment.openableURL {
                        Link(destination: url) { Label(title, systemImage: "paperclip").foregroundStyle(Theme.accent) }
                    } else if let webURL {
                        Link(destination: webURL) { Label("\(title) – " + tr("in WebUntis öffnen", "open in WebUntis"), systemImage: "paperclip").foregroundStyle(Theme.accent) }
                    } else {
                        Label(title, systemImage: "paperclip").foregroundStyle(Theme.textSecondary)
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
        } else if message.hasAttachments, let webURL {
            Link(destination: webURL) {
                Label(tr("In WebUntis öffnen", "Open in WebUntis"), systemImage: "arrow.up.right.square")
                    .font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.accent).frame(maxWidth: .infinity).schulpultCard(padding: 14)
            }
        }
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
