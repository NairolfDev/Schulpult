import SwiftUI

/// Stand der Daten: heute nur die Uhrzeit, sonst mit Datum.
func standText(_ date: Date) -> String {
    date.formatted(date: Calendar.current.isDateInToday(date) ? .omitted : .abbreviated, time: .shortened)
}

/// Fehlertext eines WebUntis-Bereichs.
func untisErrorText(_ error: Error?, language: String) -> String {
    func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    let failed = tr("Laden fehlgeschlagen. Prüfe deine Verbindung.", "Loading failed. Check your connection.")
    guard let error else { return failed }
    switch error {
    case SchoolClient.UntisModuleError.permission:
        return tr("Deine Schule gibt diesen Bereich nicht frei.", "Your school does not share this section.")
    case SchoolClient.UntisModuleError.unavailable:
        return tr("Dieser Bereich ist an deiner Schule nicht verfügbar.", "This section is unavailable at your school.")
    case SchoolClient.UntisModuleError.sessionExpired, SchoolClient.ClientError.notSignedIn, SchoolClient.ClientError.credentialsRejected:
        return tr("WebUntis nimmt die Anmeldung nicht mehr an. Bitte erneut anmelden.", "WebUntis no longer accepts the sign-in. Please sign in again.")
    default: return failed
    }
}

/// Ruhige Vorschau für etwas, das noch nie geladen wurde: Zeilen in der Form des Inhalts, ohne Bewegung.
struct PlaceholderRows: View {
    var rows = 3
    let language: String

    var body: some View {
        VStack(spacing: 10) {
            ForEach(0..<rows, id: \.self) { _ in
                HStack(alignment: .top, spacing: 14) {
                    RoundedRectangle(cornerRadius: 2).fill(Theme.textSecondary.opacity(0.35)).frame(width: 4, height: 42)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: "Platzhalter").font(Theme.font(.headline, .semibold))
                        Text(verbatim: "Platzhalter für eine Zeile").font(Theme.font(.subheadline))
                    }.foregroundStyle(Theme.textSecondary)
                    Spacer(minLength: 0)
                }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard(padding: 16)
            }
        }
        .redacted(reason: .placeholder)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(language == "en" ? "Not loaded yet" : "Noch nicht geladen")
    }
}

/// Hinweis zum Ladezustand über oder statt dem Inhalt. Bei aktuellem Inhalt leer.
struct LoadNotice: View {
    let state: LoadState
    /// Fertiger Text für `failed`, `forbidden` und `contentStale`.
    let message: String
    let savedAt: Date?
    let language: String
    let retry: () -> Void

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        switch state {
        case .firstLoad, .content: EmptyView()
        case .contentStale:
            Label(savedAt.map { tr("Stand", "Updated") + " \(standText($0)) · " + message } ?? message, systemImage: "arrow.clockwise.circle")
                .font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .failed, .forbidden:
            VStack(spacing: 10) {
                Image(systemName: state == .forbidden ? "lock" : "exclamationmark.triangle").font(Theme.font(.title2)).foregroundStyle(Theme.substitution)
                Text(message).font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
                Button(action: retry) {
                    Text(tr("Erneut versuchen", "Try again")).font(Theme.font(.subheadline, .semibold)).foregroundStyle(Theme.accent)
                        .padding(.horizontal, 12).frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }.frame(maxWidth: .infinity).padding(.vertical, 20).schulpultCard()
        }
    }
}
