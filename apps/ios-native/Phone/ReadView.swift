import SwiftUI

func eduvidualErrorText(_ error: Error, language: String) -> String {
    func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    switch error as? SchoolClient.EduvidualError {
    case .credentialsRejected:
        return tr("Eduvidual hat die Anmeldung abgelehnt. Gib deine Zugangsdaten erneut ein.", "Eduvidual rejected the sign-in. Enter your credentials again.")
    case .sessionExpired:
        return tr("Die Eduvidual-Anmeldung ist abgelaufen. Verbinde dein Konto erneut.", "Your Eduvidual session expired. Reconnect your account.")
    case .maintenance:
        return tr("Eduvidual wird gerade gewartet.", "Eduvidual is undergoing maintenance.")
    case .accessDenied:
        return tr("Eduvidual hat den Zugriff verweigert.", "Eduvidual denied access.")
    case .unavailable:
        return tr("Die Eduvidual-App-Schnittstelle ist nicht verfügbar.", "The Eduvidual app service is unavailable.")
    case .unexpectedResponse:
        return tr("Eduvidual hat eine unerwartete Antwort gesendet.", "Eduvidual returned an unexpected response.")
    case nil:
        if let rejection = error as? MoodleRejection, !rejection.message.isEmpty { return rejection.message }
        if error is CredentialVault.VaultError {
            return tr("Der System-Schlüsselbund ist nicht verfügbar.", "The system keychain is unavailable.")
        }
        if error is URLError {
            return tr("Eduvidual ist über das Netzwerk nicht erreichbar.", "Eduvidual could not be reached over the network.")
        }
        return tr("Eduvidual-Daten konnten nicht aktualisiert werden.", "Could not update Eduvidual data.")
    }
}

/// Liste aus einem gespeicherten Datensatz: zeigt sofort den letzten Stand und ersetzt ihn, sobald neue Daten da sind.
struct EduvidualReadView<Value: Codable & Sendable, Content: View>: View {
    @Environment(SchoolData.self) private var data
    let language: String
    let resource: String
    /// Steigt nach einem Schreibvorgang: Dann zählt nur ein neuer Abruf.
    var refreshRevision = 0
    /// Gesetzt: ein Datensatz aus WebUntis mit dieser Frist statt aus Eduvidual.
    var untis: CachePolicy? = nil
    let fetch: @Sendable () async throws -> Value
    @ViewBuilder let content: (Value?) -> Content
    @State private var entry = Entry<Value>()
    @State private var loadedRevision = 0

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        let state = entry.state
        LookList {
            if let date = entry.savedAt, state != .forbidden {
                LabeledContent(tr("Stand", "Updated"), value: standText(date)).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
            }
            if state == .firstLoad { PlaceholderRows(language: language) }
            if let error = entry.error {
                Text(untis == nil ? eduvidualErrorText(error, language: language) : untisErrorText(error, language: language)).foregroundStyle(Theme.cancelled)
                Button(tr("Erneut versuchen", "Try again")) { Task { await load(.force) } }
            }
            content(state == .forbidden ? nil : entry.value)
        }
        .task(id: refreshRevision) {
            let mode: LoadMode = refreshRevision == loadedRevision ? .normal : .afterWrite
            loadedRevision = refreshRevision
            await load(mode)
        }
        .refreshable { await load(.force) }
    }

    private func read(_ mode: LoadMode) async -> Entry<Value> {
        if let untis { return await data.untis(Value.self, resource, policy: untis, mode, fetch: fetch) }
        return await data.eduvidual(Value.self, resource, mode, fetch: fetch)
    }

    /// Zeigt den gespeicherten Stand und ersetzt ihn, sobald neue Daten da sind; ein Fehler lässt ihn stehen.
    private func load(_ mode: LoadMode) async {
        if entry.snapshot == nil {
            let saved = await read(.saved)
            if entry.snapshot == nil { entry.snapshot = saved.snapshot }
        }
        entry.loading = true
        let next = await read(mode)
        guard !Task.isCancelled else { return }
        entry = next
    }
}
