import SwiftUI

/// Zentrierter Schritt der Anmeldung: große Überschrift, Inhalt, Hauptknopf und optional „Überspringen“.
struct OnboardingScaffold<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
    let title: String
    var subtitle: String?
    var symbol: String?
    var language = "de"
    var step: Int? = nil
    var primary: String?
    var primaryEnabled = true
    var busy = false
    var secondary: String?
    var onPrimary: () -> Void = {}
    var onSecondary: () -> Void = {}
    var onBack: (() -> Void)?
    @ViewBuilder let content: () -> Content

    var body: some View {
        let dark = colorScheme == .dark
        let accent = Theme.accent(key: appearance.accentKey, dark: dark)
        let onAccent = Theme.onAccent(dark: dark, amoled: appearance.amoled)
        let border = Theme.border(dark: dark, amoled: appearance.amoled)
        ScrollView {
            VStack(spacing: 20) {
                if onBack != nil || step != nil {
                    HStack {
                        if let onBack {
                            Button(action: onBack) {
                                Image(systemName: "chevron.left").font(.title3.weight(.semibold)).frame(width: 44, height: 44)
                            }
                            .foregroundStyle(Theme.textPrimary)
                            .accessibilityLabel(language == "en" ? "Back" : "Zurück")
                        } else {
                            Color.clear.frame(width: 44, height: 44)
                        }
                        Spacer()
                        if let step {
                            HStack(spacing: 6) {
                                ForEach(0..<6, id: \.self) { index in
                                    Capsule()
                                        .fill(index <= step ? accent : border)
                                        .frame(width: index == step ? 18 : 6, height: 6)
                                }
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(language == "en" ? "Step \(step + 1) of 6" : "Schritt \(step + 1) von 6")
                        }
                        Spacer()
                        Color.clear.frame(width: 44, height: 44)
                    }
                }
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 34, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 84, height: 84).background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.nowGradient))
                }
                VStack(spacing: 8) {
                    Text(title).font(.system(size: 32, weight: .bold)).multilineTextAlignment(.center).foregroundStyle(Theme.textPrimary)
                    if let subtitle {
                        Text(subtitle).font(.body).multilineTextAlignment(.center).foregroundStyle(Theme.textSecondary)
                    }
                }
                content()
                if let primary {
                    Button(action: onPrimary) {
                        HStack(spacing: 8) {
                            if busy { ProgressView().tint(onAccent) }
                            Text(primary).font(.headline)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 16).foregroundStyle(onAccent)
                        .background(Capsule().fill(accent.opacity(primaryEnabled && !busy ? 1 : 0.4)))
                    }.buttonStyle(.plain).disabled(!primaryEnabled || busy)
                }
                if let secondary {
                    Button(secondary, action: onSecondary).font(.headline).foregroundStyle(accent).padding(.vertical, 4).disabled(busy)
                }
            }
            .padding(.horizontal, 24).padding(.vertical, 28)
            .frame(maxWidth: 480).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .canvasBackground()
    }
}

/// Eingabefeld im Kartenstil.
struct OnboardingField<Field: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
    @ViewBuilder let field: () -> Field
    var body: some View {
        let dark = colorScheme == .dark
        field().padding(.horizontal, 16).padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.surface(dark: dark, amoled: appearance.amoled)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.border(dark: dark, amoled: appearance.amoled), lineWidth: 1))
    }
}

/// Schule suchen: öffentliche WebUntis-Schulsuche, Liste mit Name und Ort; manuell oder per QR als Alternative.
struct SchoolSearchStep: View {
    let language: String
    @Binding var server: String
    @Binding var school: String
    @Binding var useQR: Bool
    let onPick: () -> Void
    let onBack: () -> Void
    @State private var query = ""
    @State private var hits: [SchoolHit] = []
    @State private var loading = false
    @State private var message: String?
    @State private var manual = false
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        OnboardingScaffold(title: tr("Schule suchen", "Find your school"), subtitle: tr("Gib mindestens drei Buchstaben des Schulnamens ein.", "Enter at least three letters of your school's name."),
                           language: language, step: 1,
                           primary: manual ? tr("Weiter", "Continue") : nil, primaryEnabled: !server.trimmingCharacters(in: .whitespaces).isEmpty && !school.trimmingCharacters(in: .whitespaces).isEmpty,
                           secondary: manual ? tr("Schule suchen", "Search for a school") : tr("Mit QR-Code anmelden", "Sign in with a QR code"),
                           onPrimary: onPick, onSecondary: { if manual { manual = false } else { useQR = true; onPick() } }, onBack: onBack) {
            if manual {
                OnboardingField { TextField(tr("Server (z. B. server.webuntis.com)", "Server (e.g. server.webuntis.com)"), text: $server)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL) }
                OnboardingField { TextField(tr("Schule", "School"), text: $school).autocorrectionDisabled() }
            } else {
                OnboardingField {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(Theme.textTertiary)
                        TextField(tr("Schulname oder Ort", "School name or town"), text: $query).autocorrectionDisabled()
                        if loading { ProgressView() }
                    }
                }
                if let message { Text(message).font(.subheadline).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center) }
                VStack(spacing: 10) {
                    ForEach(hits) { hit in
                        Button { server = hit.server; school = hit.loginName; useQR = false; onPick() } label: {
                            HStack(spacing: 12) {
                                IconTile(symbol: "building.columns")
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(hit.name).font(.headline).foregroundStyle(Theme.textPrimary).multilineTextAlignment(.leading)
                                    if !hit.address.isEmpty { Text(hit.address).font(.subheadline).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.leading) }
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                            }.frame(maxWidth: .infinity).schulpultCard(padding: 12).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
                Button(tr("Schule manuell eingeben", "Enter school manually")) { manual = true }.font(.subheadline).foregroundStyle(Theme.accent)
            }
        }
        .task(id: query) {
            let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard text.count >= 3 else { hits = []; message = nil; loading = false; return }
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            loading = true; message = nil
            defer { loading = false }
            do {
                let found = try await SchoolDirectory.search(text)
                guard !Task.isCancelled else { return }
                hits = found
                if found.isEmpty { message = tr("Keine Schule gefunden.", "No school found.") }
            } catch SchoolDirectory.SearchError.tooMany {
                hits = []; message = tr("Zu viele Treffer. Bitte genauer eingeben.", "Too many results. Please be more specific.")
            } catch {
                guard !Task.isCancelled else { return }
                hits = []; message = tr("Die Schulsuche ist gerade nicht erreichbar.", "School search is unavailable right now.")
            }
        }
    }
}

/// Benutzername und Passwort oder QR-Link.
struct CredentialsStep: View {
    let language: String
    let server: String
    let school: String
    @Binding var username: String
    @Binding var password: String
    @Binding var qrLink: String
    @Binding var useQR: Bool
    @Binding var remember: Bool
    let busy: Bool
    let error: String?
    let onScan: () -> Void
    let onSignIn: () -> Void
    let onBack: () -> Void
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        OnboardingScaffold(title: useQR ? tr("QR-Code scannen", "Scan QR code") : tr("Anmelden", "Sign in"),
                           subtitle: useQR ? tr("Füge den Link aus dem WebUntis-QR-Code ein.", "Paste the link from the WebUntis QR code.") : school,
                           language: language, step: 2,
                           primary: tr("Anmelden", "Sign in"),
                           primaryEnabled: useQR ? !qrLink.isEmpty : (!server.isEmpty && !school.isEmpty && !username.isEmpty && !password.isEmpty),
                           busy: busy, secondary: useQR ? tr("Mit Benutzername anmelden", "Sign in with username") : tr("Stattdessen QR-Code verwenden", "Use a QR code instead"),
                           onPrimary: onSignIn, onSecondary: { useQR.toggle() }, onBack: onBack) {
            if useQR {
                OnboardingField { SecureField(tr("QR-Link einfügen", "Paste QR link"), text: $qrLink).textInputAutocapitalization(.never).autocorrectionDisabled() }
                Button(action: onScan) { Label(tr("QR-Code scannen", "Scan QR code"), systemImage: "qrcode.viewfinder").font(.headline) }.foregroundStyle(Theme.accent)
            } else {
                OnboardingField { TextField(tr("Benutzername", "Username"), text: $username).textInputAutocapitalization(.never).autocorrectionDisabled().textContentType(.username) }
                OnboardingField { SecureField(tr("Passwort", "Password"), text: $password).textContentType(.password) }
            }
            Toggle(tr("Anmeldung sicher merken", "Remember sign-in securely"), isOn: $remember).tint(Theme.accent).padding(.horizontal, 4)
            Text(tr("Wenn aktiviert, werden deine Zugangsdaten im Schlüsselbund gespeichert.", "When enabled, your credentials are stored in the keychain."))
                .font(.footnote).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
            if let error { Text(error).font(.subheadline).foregroundStyle(Theme.cancelled).multilineTextAlignment(.center) }
        }
    }
}

/// Willkommen mit Logo und Sprachwahl.
struct WelcomeStep: View {
    let language: String
    @Binding var languageSetting: String
    let canCancel: Bool
    let onStart: () -> Void
    let onCancel: () -> Void
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        OnboardingScaffold(title: tr("Willkommen bei Schulpult", "Welcome to Schulpult"),
                           subtitle: tr("Dein Stundenplan, Aufgaben, Noten und Fehlzeiten an einem Ort.", "Your timetable, tasks, grades and absences in one place."),
                           symbol: "graduationcap.fill", language: language, step: 0, primary: tr("Los geht's", "Get started"),
                           secondary: canCancel ? tr("Abbrechen", "Cancel") : nil, onPrimary: onStart, onSecondary: onCancel) {
            Picker(tr("Sprache", "Language"), selection: $languageSetting) {
                Text("Deutsch").tag("de")
                Text("English").tag("en")
                Text(tr("System", "System")).tag("system")
            }.pickerStyle(.segmented)
        }
    }
}

/// Eduvidual (optional).
struct EduvidualStep: View {
    let language: String
    @Binding var username: String
    @Binding var password: String
    @Binding var remember: Bool
    let busy: Bool
    let error: String?
    let onConnect: () -> Void
    let onSkip: () -> Void
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        OnboardingScaffold(title: "Eduvidual", subtitle: tr("Optional: Melde dich an, um deine Kurse und Materialien zu laden.", "Optional: sign in to load your courses and materials."),
                           symbol: "books.vertical", language: language, step: 3, primary: tr("Verbinden", "Connect"),
                           primaryEnabled: !username.isEmpty && !password.isEmpty, busy: busy,
                           secondary: tr("Überspringen", "Skip"), onPrimary: onConnect, onSecondary: onSkip) {
            OnboardingField { TextField(tr("Benutzername", "Username"), text: $username).textInputAutocapitalization(.never).autocorrectionDisabled() }
            OnboardingField { SecureField(tr("Passwort", "Password"), text: $password) }
            Toggle(tr("Auf diesem Gerät speichern", "Remember on this device"), isOn: $remember).tint(Theme.accent).padding(.horizontal, 4)
            if let error { Text(error).font(.subheadline).foregroundStyle(Theme.cancelled).multilineTextAlignment(.center) }
        }
    }
}

/// Schulpult-Konto für den Gerätesync (optional).
struct AccountStep: View {
    let language: String
    @Binding var email: String
    @Binding var password: String
    let busy: Bool
    let failed: Bool
    let onConnect: () -> Void
    let onSkip: () -> Void
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        OnboardingScaffold(title: tr("Schulpult-Konto", "Schulpult account"),
                           subtitle: tr("Optional: Gleicht Aufgaben, Noten und Einstellungen mit deinen Geräten ab.", "Optional: syncs tasks, grades and settings across your devices."),
                           symbol: "icloud", language: language, step: 4, primary: tr("Verbinden", "Connect"),
                           primaryEnabled: !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty, busy: busy,
                           secondary: tr("Überspringen", "Skip"), onPrimary: onConnect, onSecondary: onSkip) {
            OnboardingField { TextField(tr("E-Mail-Adresse", "Email address"), text: $email).textInputAutocapitalization(.never).autocorrectionDisabled()
                .keyboardType(.emailAddress).textContentType(.username) }
            OnboardingField { SecureField(tr("Passwort für Schulpult-Sync", "Schulpult sync password"), text: $password).textContentType(.password) }
            if failed { Text(tr("Das Sync-Konto konnte nicht verbunden werden.", "Could not connect the sync account.")).font(.subheadline)
                .foregroundStyle(Theme.cancelled).multilineTextAlignment(.center) }
        }
    }
}

/// Letzter Schritt.
struct DoneStep: View {
    let language: String
    let onFinish: () -> Void
    var body: some View {
        OnboardingScaffold(title: language == "en" ? "All set" : "Fertig",
                           subtitle: language == "en" ? "Your timetable is ready." : "Dein Stundenplan ist bereit.",
                           symbol: "checkmark", language: language, step: 5,
                           primary: language == "en" ? "Open Schulpult" : "Schulpult öffnen", onPrimary: onFinish) { EmptyView() }
    }
}
