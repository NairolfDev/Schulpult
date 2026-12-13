import SwiftUI

private let ink = Color(red: 29 / 255, green: 78 / 255, blue: 216 / 255)
private let teal = Color(red: 13 / 255, green: 148 / 255, blue: 136 / 255)

@MainActor
struct SchoolView: View {
    @AppStorage("language") private var language = "de"
    @State private var server = ""
    @State private var school = ""
    @State private var username = ""
    @State private var password = ""
    @State private var qrLink = ""
    @State private var useQR = false
    @State private var showQRScanner = false
    @State private var remember = false
    @State private var signedIn = false
    @State private var busy = false
    @State private var error: String?
    @State private var lessons: [SchoolLesson] = []
    @State private var cachedAt: Date?
    @State private var connected = false
    private let timetableCache = TimetableCache()
    @State private var week = Self.startOfWeek(Date())
    @State private var courses: [SchoolCourse] = []
    @State private var courseUsername = ""
    @State private var coursePassword = ""
    @State private var coursesLoaded = false
    @State private var restored = false
    @State private var client = SchoolClient()

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        Group {
            if signedIn { mainView } else { loginView }
        }
        .task {
            guard !restored else { return }
            restored = true
            do {
                if let login = try CredentialVault.load() {
                    server = login.server
                    school = login.school
                    username = login.username
                    remember = true
                    signedIn = true
                    await loadWeek()
                }
            } catch { self.error = tr("Anmeldung konnte nicht geladen werden.", "Could not load the saved sign-in.") }
        }
    }

    private var loginView: some View {
        NavigationStack {
            Form {
                Section {
                    Label("Schulpult", systemImage: "graduationcap.fill")
                        .font(.largeTitle.bold()).foregroundStyle(ink)
                }
                Section {
                    Picker(tr("Anmeldung", "Sign-in method"), selection: $useQR) {
                        Text(tr("Passwort", "Password")).tag(false)
                        Text(tr("QR-Link", "QR link")).tag(true)
                    }.pickerStyle(.segmented)
                    if useQR {
                        SecureField(tr("QR-Link einfügen", "Paste QR link"), text: $qrLink)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button { showQRScanner = true } label: {
                            Label(tr("QR-Code scannen", "Scan QR code"), systemImage: "qrcode.viewfinder")
                        }
                        Text(tr("Füge den Link aus dem WebUntis-QR-Code ein.", "Paste the link from the WebUntis QR code."))
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        TextField(tr("Server (z. B. server.webuntis.com)", "Server (e.g. server.webuntis.com)"), text: $server)
                            .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                        TextField(tr("Schule", "School"), text: $school).autocorrectionDisabled()
                        TextField(tr("Benutzername", "Username"), text: $username)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        SecureField(tr("Passwort", "Password"), text: $password)
                    }
                    Toggle(tr("Anmeldung sicher merken", "Remember sign-in securely"), isOn: $remember)
                } header: {
                    Text(tr("Bei WebUntis anmelden", "Sign in to WebUntis"))
                } footer: {
                    Text(tr("Wenn aktiviert, werden deine Zugangsdaten im Schlüsselbund gespeichert.", "When enabled, your credentials are stored in the keychain."))
                }
                if let error { Section { Text(error).foregroundStyle(.red) } }
                Section {
                    Button { Task { await signIn() } } label: {
                        HStack { Spacer(); if busy { ProgressView() }; Text(tr("Anmelden", "Sign in")).bold(); Spacer() }
                    }.disabled(busy || (useQR ? qrLink.isEmpty : (server.isEmpty || school.isEmpty || username.isEmpty || password.isEmpty)))
                }
                languagePicker
            }
            .navigationTitle(tr("Willkommen", "Welcome"))
            .sheet(isPresented: $showQRScanner) {
                QRScannerView(language: language) { qrLink = $0 }
            }
        }
    }

    private var mainView: some View {
        TabView {
            NavigationStack { timetableView }
                .tabItem { Label(tr("Stundenplan", "Timetable"), systemImage: "calendar") }
            NavigationStack { coursesView }
                .tabItem { Label(tr("Kurse", "Courses"), systemImage: "books.vertical") }
            NavigationStack { settingsView }
                .tabItem { Label(tr("Einstellungen", "Settings"), systemImage: "gearshape") }
        }
    }

    private var timetableView: some View {
        List {
            Section {
                HStack {
                    Button { moveWeek(-1) } label: { Image(systemName: "chevron.left") }
                        .accessibilityLabel(tr("Vorherige Woche", "Previous week"))
                    Spacer()
                    Button(weekLabel) { week = Self.startOfWeek(Date()); Task { await loadWeek() } }
                        .font(.headline).foregroundStyle(ink)
                    Spacer()
                    Button { moveWeek(1) } label: { Image(systemName: "chevron.right") }
                        .accessibilityLabel(tr("Nächste Woche", "Next week"))
                }.buttonStyle(.plain).disabled(busy)
            }
            if let cachedAt {
                Section {
                    Label(tr("Gespeicherter Stand", "Saved snapshot") + " · " + cachedAt.formatted(date: .abbreviated, time: .shortened), systemImage: "externaldrive")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if busy { Section { ProgressView(tr("Wird geladen …", "Loading…")) } }
            if let error { Section { Text(error).foregroundStyle(.red) } }
            if !busy && lessons.isEmpty && error == nil {
                Section { ContentUnavailableView(tr("Keine Stunden", "No lessons"), systemImage: "calendar", description: Text(tr("Für diese Woche sind keine Stunden vorhanden.", "There are no lessons for this week."))) }
            }
            ForEach(groupedDates, id: \.self) { date in
                Section(dayLabel(date)) {
                    ForEach(lessons.filter { $0.date == date }.sorted { $0.startTime < $1.startTime }, id: \.id) { lesson in
                        HStack(alignment: .top, spacing: 14) {
                            VStack(alignment: .leading) {
                                Text(timeLabel(lesson.startTime)).bold()
                                Text(timeLabel(lesson.endTime)).foregroundStyle(.secondary)
                            }.font(.subheadline.monospacedDigit()).frame(width: 52, alignment: .leading)
                            RoundedRectangle(cornerRadius: 2).fill(teal).frame(width: 4)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(lesson.subject.isEmpty ? tr("Unterricht", "Lesson") : lesson.subject).font(.headline)
                                let details = [lesson.room, lesson.teacher].filter { !$0.isEmpty }.joined(separator: " · ")
                                if !details.isEmpty { Text(details).font(.subheadline).foregroundStyle(.secondary) }
                                if lesson.code == "cancelled" {
                                    Text(tr("Entfallen", "Cancelled")).font(.caption).foregroundStyle(teal)
                                } else if lesson.code == "irregular" {
                                    Text(tr("Geändert", "Changed")).font(.caption).foregroundStyle(teal)
                                }
                            }
                        }.padding(.vertical, 3)
                    }
                }
            }
        }
        .navigationTitle(tr("Stundenplan", "Timetable"))
        .refreshable { if !busy { await loadWeek() } }
    }

    private var coursesView: some View {
        Form {
            Section {
                Text(tr("Melde dich bei eduvidual an, um deine Kurse zu laden.", "Sign in to eduvidual to load your courses."))
                    .foregroundStyle(.secondary)
                TextField(tr("Benutzername", "Username"), text: $courseUsername)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField(tr("Passwort", "Password"), text: $coursePassword)
                Button(tr("Kurse laden", "Load courses")) { Task { await loadCourses() } }
                    .disabled(busy || courseUsername.isEmpty || coursePassword.isEmpty)
            } header: { Text("eduvidual") }
            if busy { ProgressView() }
            if let error { Text(error).foregroundStyle(.red) }
            if coursesLoaded {
                Section(tr("Meine Kurse", "My courses")) {
                    if courses.isEmpty { Text(tr("Keine Kurse gefunden.", "No courses found.")).foregroundStyle(.secondary) }
                    ForEach(courses, id: \.id) { course in
                        NavigationLink { CourseContentsView(course: course, client: client, language: language) } label: {
                            Label(course.title, systemImage: "book.closed").foregroundStyle(ink)
                        }
                    }
                }
            }
        }.navigationTitle(tr("Kurse", "Courses"))
    }

    private var settingsView: some View {
        Form {
            if let error { Section { Text(error).foregroundStyle(.red) } }
            Section(tr("Konto", "Account")) {
                LabeledContent(tr("Schule", "School"), value: school)
                LabeledContent(tr("Benutzername", "Username"), value: username)
                Button(tr("Abmelden", "Sign out"), role: .destructive) { Task { await signOut() } }
                    .disabled(busy)
            }
            languagePicker
        }.navigationTitle(tr("Einstellungen", "Settings"))
    }

    private var languagePicker: some View {
        Section(tr("Sprache", "Language")) {
            Picker(tr("Sprache", "Language"), selection: $language) {
                Text("Deutsch").tag("de")
                Text("English").tag("en")
            }.pickerStyle(.segmented)
        }
    }

    private func signIn() async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false; password = ""; qrLink = "" }
        do {
            let login = useQR ? try UntisQR.parse(qrLink) : SchoolLogin(server: server.trimmingCharacters(in: .whitespacesAndNewlines), school: school.trimmingCharacters(in: .whitespacesAndNewlines), username: username.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
            try await client.signIn(login)
            server = login.server; school = login.school; username = login.username
            if remember { try CredentialVault.save(login) } else { try CredentialVault.clear() }
            connected = true
            signedIn = true
            await loadWeek()
        } catch {
            connected = false
            self.error = tr("Anmeldung fehlgeschlagen.", "Sign-in failed.")
        }
    }

    private func signOut() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do { try CredentialVault.clear() }
        catch {
            self.error = tr("Anmeldung konnte nicht entfernt werden.", "Could not remove the saved sign-in.")
            return
        }
        timetableCache.clear(server: server, school: school, username: username)
        await client.signOut()
        connected = false; cachedAt = nil
        WatchPublisher.shared.clear(language: language)
        signedIn = false; password = ""; coursePassword = ""; courseUsername = ""
        lessons = []; courses = []; coursesLoaded = false; error = nil
    }

    private func loadWeek() async {
        busy = true; error = nil
        let requestedWeek = week
        let weekNumber = Self.dateNumber(requestedWeek)
        let snapshot = remember ? timetableCache.load(server: server, school: school, username: username, week: weekNumber) : nil
        lessons = snapshot?.lessons ?? []; cachedAt = snapshot?.savedAt
        defer { busy = false }
        do {
            if !connected {
                guard let login = try CredentialVault.load() else { throw SchoolClient.ClientError.notSignedIn }
                try await client.signIn(login)
                connected = true
            }
            let end = Calendar.current.date(byAdding: .day, value: 6, to: requestedWeek) ?? requestedWeek
            let result = try await client.timetable(from: Self.dateNumber(requestedWeek), through: Self.dateNumber(end))
            guard requestedWeek == week else { return }
            lessons = result; cachedAt = nil
            if remember { timetableCache.save(result, server: server, school: school, username: username, week: weekNumber) }
            if requestedWeek == Self.startOfWeek(Date()) { WatchPublisher.shared.publish(lessons: result, language: language) }
        } catch {
            if requestedWeek == week {
                self.error = snapshot == nil ? tr("Stundenplan konnte nicht geladen werden.", "Could not load the timetable.") : tr("Aktualisierung fehlgeschlagen. Gespeicherter Stand wird angezeigt.", "Update failed. Showing the saved snapshot.")
            }
        }
    }

    private func loadCourses() async {
        guard !busy else { return }
        busy = true
        error = nil
        courses = []; coursesLoaded = false
        defer { busy = false; coursePassword = "" }
        do {
            courses = try await client.eduvidualCourses(username: courseUsername, password: coursePassword)
            coursesLoaded = true
        } catch { self.error = tr("Eduvidual konnte nicht verbunden werden.", "Could not connect to Eduvidual.") }
    }

    private func moveWeek(_ amount: Int) {
        if let next = Calendar.current.date(byAdding: .day, value: amount * 7, to: week) {
            week = next; lessons = []; cachedAt = nil; Task { await loadWeek() }
        }
    }

    private var groupedDates: [Int] { Array(Set(lessons.map(\.date))).sorted() }
    private var weekLabel: String {
        let end = Calendar.current.date(byAdding: .day, value: 6, to: week) ?? week
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: language == "en" ? "en" : "de")
        formatter.dateStyle = .medium
        return "\(formatter.string(from: week)) – \(formatter.string(from: end))"
    }
    private func dayLabel(_ number: Int) -> String {
        var components = DateComponents(); components.year = number / 10000; components.month = number / 100 % 100; components.day = number % 100
        guard let date = Calendar.current.date(from: components) else { return String(number) }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: language == "en" ? "en" : "de")
        formatter.dateFormat = "EEEE, d. MMMM"
        return formatter.string(from: date)
    }
    private func timeLabel(_ time: Int) -> String { String(format: "%02d:%02d", time / 100, time % 100) }
    private static func dateNumber(_ date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return (parts.year ?? 0) * 10000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
    }
    private static func startOfWeek(_ date: Date) -> Date {
        var calendar = Calendar.current; calendar.firstWeekday = 2; calendar.minimumDaysInFirstWeek = 4
        return calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }
}

private struct CourseContentsView: View {
    let course: SchoolCourse
    let client: SchoolClient
    let language: String
    @State private var sections: [SchoolCourseSection] = []
    @State private var loading = true
    @State private var failed = false

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        List {
            if loading {
                ProgressView(tr("Kursinhalte werden geladen …", "Loading course contents…"))
            } else if failed {
                Text(tr("Kursinhalte konnten nicht geladen werden.", "Could not load course contents.")).foregroundStyle(.red)
                Button(tr("Erneut versuchen", "Try again")) { Task { await load() } }
            } else if sections.isEmpty {
                Text(tr("Keine Kursinhalte gefunden.", "No course contents found.")).foregroundStyle(.secondary)
            } else {
                ForEach(sections) { section in
                    Section(section.name) {
                        if section.activities.isEmpty {
                            Text(tr("Keine Aktivitäten.", "No activities.")).foregroundStyle(.secondary)
                        }
                        ForEach(section.activities) { activity in Text(activity.name) }
                    }
                }
            }
        }
        .navigationTitle(course.title)
        .task { await load() }
    }

    private func load() async {
        loading = true; failed = false
        do { sections = try await client.eduvidualContents(courseID: course.id) }
        catch { failed = true }
        loading = false
    }
}
