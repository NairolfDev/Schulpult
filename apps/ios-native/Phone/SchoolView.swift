import SwiftUI

private let ink = Color(red: 29 / 255, green: 78 / 255, blue: 216 / 255)
private let teal = Color(red: 13 / 255, green: 148 / 255, blue: 136 / 255)

@MainActor
struct SchoolView: View {
    @Environment(\.scenePhase) private var scenePhase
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
    @State private var settingsSync = FirebaseLanguageClient()
    @State private var syncEmail = ""
    @State private var syncPassword = ""
    @State private var syncConnected = false
    @State private var syncBusy = false
    @State private var syncStatus: SyncStatus?

    private enum SyncStatus { case updated, signInFailed, updateFailed }

    private var resolvedLanguage: String {
        if language != "system" { return language }
        return Locale.preferredLanguages.first?.lowercased().hasPrefix("en") == true ? "en" : "de"
    }

    private func tr(_ de: String, _ en: String) -> String { resolvedLanguage == "en" ? en : de }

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
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, syncConnected { Task { await syncLanguage() } }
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
                languageSyncSection
            }
            .navigationTitle(tr("Willkommen", "Welcome"))
            .sheet(isPresented: $showQRScanner) {
                QRScannerView(language: resolvedLanguage) { qrLink = $0 }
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
                Section {
                    NavigationLink(tr("Benachrichtigungen", "Notifications")) { MoodleNotificationsView(client: client, language: resolvedLanguage) }
                }
                Section(tr("Meine Kurse", "My courses")) {
                    if courses.isEmpty { Text(tr("Keine Kurse gefunden.", "No courses found.")).foregroundStyle(.secondary) }
                    ForEach(courses, id: \.id) { course in
                        NavigationLink { CourseContentsView(course: course, client: client, language: resolvedLanguage) } label: {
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
            languageSyncSection
        }.navigationTitle(tr("Einstellungen", "Settings"))
    }

    private var languagePicker: some View {
        let selection = Binding(get: { language }, set: { value in
            language = value
            if syncConnected { Task { await syncLanguage() } }
        })
        return Section(tr("Sprache", "Language")) {
            Picker(tr("Sprache", "Language"), selection: selection) {
                Text("Deutsch").tag("de")
                Text("English").tag("en")
                Text(tr("System", "System")).tag("system")
            }.pickerStyle(.segmented).disabled(syncBusy)
        }
    }

    private var languageSyncSection: some View {
        Section {
            if syncConnected {
                Button(tr("Jetzt abgleichen", "Sync now")) { Task { await syncLanguage() } }.disabled(syncBusy)
                Button(tr("Sync-Konto abmelden", "Sign out of sync"), role: .destructive) {
                    Task {
                        syncBusy = true
                        await settingsSync.disconnect()
                        syncConnected = false
                        syncBusy = false
                        syncStatus = nil
                        syncEmail = ""
                    }
                }.disabled(syncBusy)
            } else {
                TextField(tr("E-Mail-Adresse", "Email address"), text: $syncEmail)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.emailAddress)
                    .textContentType(.username).disabled(syncBusy)
                SecureField(tr("Passwort für Schulpult-Sync", "Schulpult sync password"), text: $syncPassword)
                    .textContentType(.password).disabled(syncBusy)
                Button(tr("Sync-Konto verbinden", "Connect sync account")) { Task { await connectLanguageSync() } }
                    .disabled(syncBusy || syncEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || syncPassword.isEmpty)
            }
            if syncBusy { ProgressView(tr("Sprache wird abgeglichen …", "Syncing language…")) }
            switch syncStatus {
            case .updated: Text(tr("Sprache abgeglichen.", "Language synced.")).foregroundStyle(.secondary)
            case .signInFailed: Text(tr("Das Sync-Konto konnte nicht verbunden werden.", "Could not connect the sync account.")).foregroundStyle(.red)
            case .updateFailed: Text(tr("Der Sprachabgleich ist fehlgeschlagen. Du kannst es erneut versuchen.", "Language sync failed. You can try again.")).foregroundStyle(.red)
            case nil: EmptyView()
            }
        } header: {
            Text(tr("Schulpult-Gerätesync", "Schulpult device sync"))
        } footer: {
            Text(tr("Gleicht die Sprache mit deinen anderen Geräten ab. Die Anmeldung gilt für diese Sitzung.", "Syncs language with your other devices. Sign-in lasts for this session."))
        }
    }

    private func connectLanguageSync() async {
        guard !syncBusy else { return }
        syncBusy = true
        syncStatus = nil
        defer { syncBusy = false; syncPassword = "" }
        do {
            let current = LanguageSync.Language(rawValue: language) ?? .de
            language = try await settingsSync.connect(email: syncEmail, password: syncPassword, local: current).rawValue
            syncConnected = true
            syncStatus = .updated
        } catch { syncStatus = .signInFailed }
    }

    private func syncLanguage() async {
        guard syncConnected, !syncBusy else { return }
        syncBusy = true
        syncStatus = nil
        defer { syncBusy = false }
        do {
            let current = LanguageSync.Language(rawValue: language) ?? .de
            language = try await settingsSync.sync(local: current).rawValue
            syncStatus = .updated
        } catch { syncStatus = .updateFailed }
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
        WatchPublisher.shared.clear(language: resolvedLanguage)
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
            if requestedWeek == Self.startOfWeek(Date()) { WatchPublisher.shared.publish(lessons: result, language: resolvedLanguage) }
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
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: resolvedLanguage)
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
            Section(tr("Aktivitäten", "Activities")) {
                NavigationLink(tr("Noten", "Grades")) { MoodleGradesView(courseID: course.id, client: client, language: language) }
                NavigationLink(tr("Aufgaben", "Assignments")) { MoodleListView(courseID: course.id, client: client, language: language, kind: "assignment") }
                NavigationLink(tr("Foren", "Forums")) { MoodleListView(courseID: course.id, client: client, language: language, kind: "forum") }
                NavigationLink(tr("Tests", "Quizzes")) { MoodleListView(courseID: course.id, client: client, language: language, kind: "quiz") }
            }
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


private struct MoodleListView: View {
    let courseID: Int
    let client: SchoolClient
    let language: String
    let kind: String
    var parentID: Int = 0
    @State private var items: [MoodleItem] = []
    @State private var loading = true
    @State private var failed = false
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    var body: some View {
        List {
            if loading { ProgressView() }
            else if failed {
                Text(tr("Daten konnten nicht geladen werden.", "Could not load data.")).foregroundStyle(.red)
                Button(tr("Erneut versuchen", "Try again")) { Task { await load() } }
            } else if items.isEmpty { Text(tr("Keine Einträge gefunden.", "No items found.")).foregroundStyle(.secondary) }
            else {
                ForEach(items) { item in
                    if kind == "assignment" {
                        NavigationLink { MoodleSubmissionView(item: item, client: client, language: language) } label: { row(item) }
                    } else if kind == "forum" || kind == "quiz" || kind == "discussion" {
                        NavigationLink { MoodleListView(courseID: courseID, client: client, language: language, kind: kind == "forum" ? "discussion" : (kind == "discussion" ? "post" : "attempt"), parentID: item.id) } label: { row(item) }
                    } else { row(item) }
                }
            }
        }.navigationTitle(title).task { await load() }.refreshable { await load() }
    }
    private var title: String {
        switch kind {
        case "assignment": return tr("Aufgaben", "Assignments")
        case "forum": return tr("Foren", "Forums")
        case "discussion": return tr("Diskussionen", "Discussions")
        case "quiz": return tr("Tests", "Quizzes")
        case "post": return tr("Beiträge", "Posts")
        default: return tr("Versuche", "Attempts")
        }
    }
    private func row(_ item: MoodleItem) -> some View {
        VStack(alignment: .leading) {
            Text(item.title)
            if !item.detail.isEmpty { Text(item.detail).font(.caption).foregroundStyle(.secondary) }
        }
    }
    private func load() async {
        loading = true; failed = false
        do {
            switch kind {
            case "assignment": items = try await client.moodleAssignments(courseID: courseID)
            case "forum": items = try await client.moodleForums(courseID: courseID)
            case "discussion": items = try await client.moodleDiscussions(id: parentID)
            case "quiz": items = try await client.moodleQuizzes(courseID: courseID)
            case "post": items = try await client.moodlePosts(id: parentID)
            default: items = try await client.moodleAttempts(id: parentID)
            }
        } catch { failed = true }
        loading = false
    }
}

private struct MoodleSubmissionView: View {
    let item: MoodleItem
    let client: SchoolClient
    let language: String
    @State private var status: String?
    @State private var grade: String?
    @State private var failed = false
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    var body: some View {
        List {
            if !item.detail.isEmpty { LabeledContent(tr("Fällig", "Due"), value: item.detail) }
            if failed { Text(tr("Abgabestatus konnte nicht geladen werden.", "Could not load submission status.")).foregroundStyle(.red) }
            else if let status {
                LabeledContent(tr("Abgabe", "Submission"), value: statusText(status))
                if let grade, !grade.isEmpty { LabeledContent(tr("Bewertung", "Grade"), value: grade) }
            } else { ProgressView() }
        }.navigationTitle(item.title).task { await load() }.refreshable { await load() }
    }
    private func statusText(_ value: String) -> String {
        switch value {
        case "submitted": return tr("Abgegeben", "Submitted")
        case "draft": return tr("Entwurf", "Draft")
        case "reopened": return tr("Erneut geöffnet", "Reopened")
        case "open", "new": return tr("Offen", "Open")
        default: return value
        }
    }
    private func load() async {
        failed = false
        do { let result = try await client.moodleSubmission(id: item.id); status = result.state; grade = result.grade }
        catch { failed = true }
    }
}

private struct MoodleGradesView: View {
    let courseID: Int
    let client: SchoolClient
    let language: String
    @State private var grades: [MoodleGrade] = []
    @State private var loading = true
    @State private var failed = false
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    var body: some View {
        List {
            if loading { ProgressView() }
            else if failed {
                Text(tr("Noten konnten nicht geladen werden.", "Could not load grades.")).foregroundStyle(.red)
                Button(tr("Erneut versuchen", "Try again")) { Task { await load() } }
            } else if grades.isEmpty { Text(tr("Keine Noten gefunden.", "No grades found.")).foregroundStyle(.secondary) }
            else {
                ForEach(grades) { grade in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(grade.name.isEmpty ? tr("Note", "Grade") : grade.name).font(.headline)
                        if !grade.grade.isEmpty { LabeledContent(tr("Note", "Grade"), value: plain(grade.grade)) }
                        if !grade.range.isEmpty { LabeledContent(tr("Bereich", "Range"), value: plain(grade.range)) }
                        if !grade.percent.isEmpty { LabeledContent(tr("Prozent", "Percent"), value: plain(grade.percent)) }
                        if !grade.feedback.isEmpty { Text(plain(grade.feedback)).font(.caption) }
                    }
                }
            }
        }.navigationTitle(tr("Noten", "Grades")).task { await load() }.refreshable { await load() }
    }
    private func plain(_ value: String) -> String { value.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression) }
    private func load() async {
        loading = true; failed = false
        do { grades = try await client.moodleGrades(courseID: courseID) } catch { failed = true }
        loading = false
    }
}

private struct MoodleNotificationsView: View {
    let client: SchoolClient
    let language: String
    @State private var items: [MoodleNotification] = []
    @State private var loading = true
    @State private var failed = false
    @State private var markingID: Int?
    @State private var markFailed = false
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    var body: some View {
        List {
            if loading { ProgressView() }
            else if failed {
                Text(tr("Benachrichtigungen konnten nicht geladen werden.", "Could not load notifications.")).foregroundStyle(.red)
                Button(tr("Erneut versuchen", "Try again")) { Task { await load() } }
            } else if items.isEmpty { Text(tr("Keine Benachrichtigungen gefunden.", "No notifications found.")).foregroundStyle(.secondary) }
            else {
                if markFailed { Text(tr("Die Benachrichtigung konnte nicht als gelesen markiert werden.", "Could not mark the notification as read.")).foregroundStyle(.red) }
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(item.subject).font(.headline)
                        if !item.text.isEmpty { Text(item.text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)) }
                        if let created = item.created { Text(created, style: .date).font(.caption).foregroundStyle(.secondary) }
                        if !item.read {
                            Button(tr("Als gelesen markieren", "Mark as read")) { Task { await markRead(item.id) } }
                                .disabled(markingID != nil)
                        } else { Text(tr("Gelesen", "Read")).font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
        }.navigationTitle(tr("Benachrichtigungen", "Notifications")).task { await load() }.refreshable { await load() }
    }
    private func load() async {
        loading = true; failed = false
        do { items = try await client.moodleNotifications() } catch { failed = true }
        loading = false
    }
    private func markRead(_ id: Int) async {
        markingID = id; markFailed = false
        do {
            try await client.markMoodleNotificationRead(id: id)
            if let index = items.firstIndex(where: { $0.id == id }) { items[index].read = true }
        } catch { markFailed = true }
        markingID = nil
    }
}
