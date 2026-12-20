import SwiftUI

@MainActor
struct SchoolView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("language") private var language = "de"
    @AppStorage("syncToWatch") private var syncToWatch = true
    @AppStorage("remindNextLesson") private var remindNextLesson = false
    @AppStorage("remindNextLessonLead") private var remindNextLessonLead = 5
    @AppStorage("remindBriefing") private var remindBriefing = false
    @AppStorage("remindBriefingMinutes") private var remindBriefingMinutes = 405
    @AppStorage("remindExams") private var remindExams = true
    @AppStorage("remindExamDays") private var remindExamDays = 1
    @AppStorage("remindHomework") private var remindHomework = true
    @AppStorage("remindExcuse") private var remindExcuse = true
    @AppStorage("remindEveningMinutes") private var remindEveningMinutes = 1080
    @AppStorage("excuseDeadlineDays") private var excuseDeadlineDays = 7
    @AppStorage("absenceThresholdHours") private var absenceThresholdHours = 32
    @AppStorage("calendarSync") private var calendarSync = false
    @AppStorage("homeCardOrder") private var homeCardOrder = ""
    @AppStorage("homeHiddenCards") private var homeHiddenCards = ""
    @AppStorage("startTab") private var startTab = StartTab.fallback
    @AppStorage("themeMode") private var themeMode = "system"
    @AppStorage("accentColor") private var accentColor = "blue"
    @AppStorage("compactDensity") private var compactDensity = false
    @AppStorage("amoledDark") private var amoledDark = false
    @AppStorage("mergeDoubleLessons") private var mergeDoubleLessons = true
    @AppStorage("preferLongTeacherNames") private var longTeacherNames = false
    @AppStorage("dimPastLessons") private var dimPastLessons = true
    @AppStorage("timeAxisMode") private var timeAxisMode = "time"
    @AppStorage("showLegend") private var showLegend = true
    @AppStorage("haptics") private var haptics = true
    @State private var timeGrid: [TimegridSlot] = []
    @State private var startTabApplied = false
    @State private var calendarDenied = false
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
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var dest = AppDest.home
    @State private var loginStep = 0
    @State private var setupStep: Int?
    @State private var taskSegment = 0
    @State private var unread = 0
    @State private var subjectNames: [String: String] = [:]
    @State private var showSearch = false
    @State private var showFilter = false
    @State private var cachedAt: Date?
    @State private var connected = false
    private let timetableCache = TimetableCache()
    @State private var week = Self.startOfWeek(Date())
    @State private var courses: [SchoolCourse] = []
    @State private var courseUsername = ""
    @State private var coursePassword = ""
    @State private var coursesLoaded = false
    @State private var rememberEduvidual = false
    @State private var courseCachedAt: Date?
    @State private var courseSyncedAt: Date?
    @State private var courseError: String?
    @State private var linkedCourseUsername: String?
    @State private var courseCacheScope: EduvidualCache.Scope?
    @State private var confirmCourseDisconnect = false
    @State private var courseCacheRevision = 0
    private let eduvidualCache = EduvidualCache()
    private var eduvidualProfile: String { EduvidualCache.profileKey(server: server, school: school, username: username) }
    @State private var restored = false
    @State private var registry = ProfileRegistry()
    @State private var addingProfile = false
    @State private var removeCandidate: ProfileEntry?
    private let registryStore = ProfileRegistryStore()
    private var activeProfileId: String { ProfileSync.profileId(server: server, school: school, user: username) }
    @State private var client = SchoolClient()
    @State private var settingsSync = FirebaseLanguageClient()
    @State private var syncEmail = ""
    @State private var syncPassword = ""
    @State private var syncConnected = false
    @State private var syncBusy = false
    @State private var syncAgain = false
    @State private var signingOut = false
    @State private var syncStatus: SyncStatus?
    @State private var profileSyncGeneration = UUID()
    @State private var profileSyncRevision = 0
    @State private var watchRefresh: Task<Void, Never>?
    @State private var reminderLessons: [SchoolLesson] = []
    /// Vergangene Stunden seit der ältesten offenen Prüfung (für Ergebnisfragen), nicht nur die letzten zwei Wochen.
    @State private var promptLessons: [SchoolLesson] = []
    @State private var schoolReminderStatus: PlannerReminderScheduler.Result?
    @State private var reminderExams: [UntisModuleItem] = []
    @State private var reminderHomework: [UntisModuleItem] = []
    @State private var reminderAbsences: [AbsenceEntry]?
    @State private var reminderDeadlines: [EduvidualDeadline] = []
    @State private var openPromptCount = 0
    @Environment(\.colorScheme) private var colorScheme
    private var dark: Bool { colorScheme == .dark }
    private var activeAccent: Color { Theme.accent(key: accentColor, dark: dark) }
    private var activeOnAccent: Color { Theme.onAccent(dark: dark, amoled: amoledDark) }
    private var activeNested: Color { Theme.nested(dark: dark, amoled: amoledDark) }
    private var activeBorder: Color { Theme.border(dark: dark, amoled: amoledDark) }

    private enum SyncStatus { case updated, signInFailed, updateFailed }

    private var resolvedLanguage: String {
        if language != "system" { return language }
        return Locale.preferredLanguages.first?.lowercased().hasPrefix("en") == true ? "en" : "de"
    }

    private func tr(_ de: String, _ en: String) -> String { resolvedLanguage == "en" ? en : de }

    var body: some View {
        Group {
            if signedIn && setupStep == nil { mainView } else if signedIn { setupView } else { loginView }
        }
        .task {
            guard !restored else { return }
            restored = true
            do {
                var stored = registryStore.load()
                if let legacy = try CredentialVault.migrateLegacy() {
                    stored.upsert(server: legacy.server, school: legacy.school, username: legacy.username)
                    registryStore.save(stored)
                }
                registry = stored
                if let entry = stored.active, try CredentialVault.load(profile: entry.id) != nil {
                    await openStored(entry, syncSettings: false)
                }
            } catch { self.error = tr("Anmeldung konnte nicht geladen werden.", "Could not load the saved sign-in.") }
        }
        .onChange(of: profileSyncRevision) { _, _ in
            refreshOpenPromptCount()
            Task { await refreshPlannerReminders() }
        }
        .onChange(of: GeneralSettingsStore.read()) { _, _ in if syncConnected { Task { await syncLanguage() } } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, syncConnected { Task { await syncLanguage() } }
        }
    }

    private var loginView: some View {
        let languageBinding = Binding(get: { language }, set: { value in
            language = value
            if syncConnected { Task { await syncLanguage() } }
        })
        return Group {
            switch loginStep {
            case 0:
                WelcomeStep(language: resolvedLanguage, languageSetting: languageBinding, canCancel: addingProfile && registry.active != nil,
                            onStart: { loginStep = 1 }, onCancel: { Task { await cancelAddingProfile() } })
            case 1:
                SchoolSearchStep(language: resolvedLanguage, server: $server, school: $school, useQR: $useQR,
                                 onPick: { loginStep = 2 }, onBack: { loginStep = 0 })
            default:
                CredentialsStep(language: resolvedLanguage, server: server, school: school, username: $username, password: $password, qrLink: $qrLink,
                                useQR: $useQR, remember: $remember, busy: busy, error: error, onScan: { showQRScanner = true },
                                onSignIn: { Task { await signIn() } }, onBack: { loginStep = 1; error = nil })
            }
        }
        .sheet(isPresented: $showQRScanner) {
            QRScannerView(language: resolvedLanguage) { qrLink = $0 }
        }
    }

    /// Schritte nach der ersten Anmeldung: Eduvidual und Schulpult-Konto (beide optional), dann fertig.
    private var setupView: some View {
        Group {
            switch setupStep ?? 3 {
            case 3:
                EduvidualStep(language: resolvedLanguage, username: $courseUsername, password: $coursePassword, remember: $rememberEduvidual,
                              busy: busy, error: courseError, onConnect: {
                    Task { await loadCourses(); if courseError == nil, coursesLoaded { setupStep = 4 } }
                }, onSkip: { courseError = nil; setupStep = 4 })
            case 4:
                AccountStep(language: resolvedLanguage, email: $syncEmail, password: $syncPassword, busy: syncBusy, failed: syncStatus == .signInFailed,
                            onConnect: { Task { await connectLanguageSync(); if syncConnected { setupStep = 5 } } }, onSkip: { setupStep = 5 })
            default:
                DoneStep(language: resolvedLanguage) { setupStep = nil }
            }
        }
    }

    /// Breit (iPad, Mac): Seitenleiste. Schmal: untere Leiste mit Start, Plan, Aufgaben, Noten, Mehr.
    private var wide: Bool { sizeClass == .regular }

    private var mainView: some View {
        Group {
            if wide { splitView } else { phoneTabs }
        }
        .task(id: connected) {
            guard connected else { return }
            refreshOpenPromptCount()
            subjectNames = await client.untisSubjectNames()
            if let inbox = try? await client.untisMessages() { unread = inbox.filter { !$0.isRead }.count }
        }
        .onAppear {
            guard !startTabApplied else { return }
            startTabApplied = true
            dest = AppDest(startTab: startTab)
        }
        .sheet(isPresented: $showFilter) { FilterView(client: client, language: resolvedLanguage, wrapInStack: true, showClose: true) }
        .sheet(isPresented: $showSearch) {
            GlobalSearchView(server: server, school: school, username: username, language: resolvedLanguage, exams: reminderExams,
                             homeworks: reminderHomework, courses: courses, lessons: lessons, scope: courseCacheScope, client: client, keepOffline: remember) { dest = AppDest(tag: $0) }
        }
    }

    private var phoneTabs: some View {
        TabView(selection: Binding(get: { dest.phoneTab }, set: { dest = $0 })) {
            NavigationStack { destinationView(.home) }
                .tabItem { Label(AppDest.home.title(resolvedLanguage), systemImage: AppDest.home.symbol) }.tag(AppDest.home)
            NavigationStack { destinationView(.plan) }
                .tabItem { Label(AppDest.plan.title(resolvedLanguage), systemImage: AppDest.plan.symbol) }.tag(AppDest.plan)
            NavigationStack { destinationView(.tasks) }
                .tabItem { Label(AppDest.tasks.title(resolvedLanguage), systemImage: AppDest.tasks.symbol) }.tag(AppDest.tasks)
            NavigationStack { destinationView(.grades) }
                .tabItem { Label(AppDest.grades.title(resolvedLanguage), systemImage: AppDest.grades.symbol) }.tag(AppDest.grades)
            MoreTab(target: $dest, language: resolvedLanguage, username: username, school: school, unread: unread) { destinationView($0) }
                .tabItem { Label(AppDest.more.title(resolvedLanguage), systemImage: AppDest.more.symbol) }.badge(unread).tag(AppDest.more)
        }
    }

    private var splitView: some View {
        NavigationSplitView {
            SidebarView(selection: Binding(get: { dest == .more ? .home : dest }, set: { dest = $0 }), language: resolvedLanguage,
                        username: username, unread: unread) { showSearch = true }
                .navigationSplitViewColumnWidth(min: 240, ideal: 280, max: 320)
                .toolbar(.hidden, for: .navigationBar)
        } detail: {
            Group {
                if dest == .filter {
                    FilterView(client: client, language: resolvedLanguage, embedded: true, wrapInStack: true, showClose: false)
                } else {
                    NavigationStack { destinationView(dest == .more ? .home : dest) }
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
    }

    @ViewBuilder private func destinationView(_ item: AppDest) -> some View {
        switch item {
        case .home, .more:
            HomeView(input: homeInput, client: client, language: resolvedLanguage, server: server, schoolName: school, username: username,
                     keepOffline: remember, openTab: { dest = AppDest(tag: $0) },
                     openTasks: { segment in taskSegment = segment; dest = .tasks },
                     promptCount: openPromptCount,
                     onOpenGrades: { dest = .grades },
                     onUnreadChanged: { unread = $0 },
                     names: subjectNames, wide: wide,
                     hasExam: { lessonHasExam($0) },
                     hasHomework: { lessonHasHomework($0) },
                     lessonBadge: { lessonBadge($0) },
                     onSyncNotes: { Task { await syncLanguage(); await refreshPlannerReminders() } },
                     onSearch: { showSearch = true }, onRefresh: { Task { if !busy { await loadWeek() } } }, onProfile: { dest = .settings })
        case .plan:
            timetableView
        case .tasks:
            TasksScreen(language: resolvedLanguage, counts: taskCounts, segment: $taskSegment) { segment in
                switch segment {
                case 0:
                    UntisModulesView(client: client, language: resolvedLanguage, server: server, schoolName: school, username: username, keepOffline: remember,
                                     profileChanged: { Task { await syncLanguage(); await refreshPlannerReminders() } }, fixed: .homeworks)
                case 1:
                    UntisModulesView(client: client, language: resolvedLanguage, server: server, schoolName: school, username: username, keepOffline: remember,
                                     profileChanged: { Task { await syncLanguage(); await refreshPlannerReminders() } }, fixed: .exams)
                default:
                    plannerView
                }
            }
        case .grades:
            GradeBookView(server: server, school: school, username: username, language: resolvedLanguage, profileRevision: profileSyncRevision,
                          lessons: lessons + reminderLessons + promptLessons, subjectNames: subjectNames) { Task { await syncLanguage(); await refreshPlannerReminders() } }
        case .absences:
            UntisModulesView(client: client, language: resolvedLanguage, server: server, schoolName: school, username: username, keepOffline: remember,
                             profileChanged: { Task { await syncLanguage(); await refreshPlannerReminders() } }, fixed: .absences, hideNavBar: wide)
        case .filter:
            FilterView(client: client, language: resolvedLanguage, wrapInStack: false, showClose: false)
        case .planner:
            plannerView
        case .messages:
            UntisMessagesView(client: client, language: resolvedLanguage, server: server, schoolName: school, username: username,
                              keepOffline: remember, onUnreadChanged: { unread = $0 })
        case .courses:
            coursesView
        case .settings:
            settingsView
        }
    }

    private func refreshOpenPromptCount() {
        guard signedIn, !server.isEmpty, !school.isEmpty, !username.isEmpty,
              let book = try? GradeBookStore().load(server: server, school: school, username: username) else {
            openPromptCount = 0
            return
        }
        openPromptCount = book.prompts(lessons: lessons + reminderLessons + promptLessons, now: .now).count
    }

    private var plannerView: some View {
        PlannerView(server: server, school: school, username: username, language: resolvedLanguage,
                    profileRevision: profileSyncRevision, lessons: lessons + reminderLessons + promptLessons) { Task { await syncLanguage(); await refreshPlannerReminders() } }
    }

    /// Zähler der Aufgaben-Reiter: offene Hausübungen, kommende Prüfungen, offene Planer-Aufgaben.
    private var taskCounts: [Int] {
        let today = Self.dateNumber(Date())
        let planner = (try? PlannerStore().load(server: server, school: school, username: username)) ?? PlannerData()
        let open = reminderHomework.filter { !$0.completed && !planner.homeworkDone.contains($0.rawID) && $0.date >= today }.count
        return [open, reminderExams.filter { $0.date >= today }.count, planner.todos.filter { !$0.done }.count]
    }

    private func sameSubject(_ a: String, _ b: String) -> Bool {
        !a.isEmpty && !b.isEmpty && (a.caseInsensitiveCompare(b) == .orderedSame || subjectNames[b]?.caseInsensitiveCompare(a) == .orderedSame)
    }

    private func lessonHasExam(_ lesson: SchoolLesson) -> Bool {
        reminderExams.contains { item in
            item.date == lesson.date && sameSubject(item.subject, lesson.subject)
                && (item.startTime == 0 || (item.startTime < lesson.endTime && (item.endTime == 0 || item.endTime > lesson.startTime)))
        }
    }

    private func lessonHasHomework(_ lesson: SchoolLesson) -> Bool {
        reminderHomework.contains { !$0.completed && $0.date == lesson.date && sameSubject($0.subject, lesson.subject) }
    }

    private func lessonBadge(_ lesson: SchoolLesson) -> LessonBadge? {
        LessonBadge.badge(for: lesson, exam: lessonHasExam(lesson), homework: lessonHasHomework(lesson))
    }

    private var timetableView: some View {
        let context = TimetableContext(language: resolvedLanguage, longTeacher: longTeacherNames, dimPast: dimPastLessons, periods: timeAxisMode == "periods",
                                       grid: timeGrid, names: subjectNames, badge: { lessonBadge($0) },
                                       hasExam: { lessonHasExam($0) }, hasHomework: { lessonHasHomework($0) })
        return TimetableScreen(lessons: shownLessons, week: week, context: context, wide: wide, showLegend: showLegend, busy: busy, error: error, cachedAt: cachedAt,
                               onMove: { moveWeek($0) }, onToday: { week = Self.startOfWeek(Date()); Task { await loadWeek() } },
                               onSearch: { showSearch = true }, onFilter: { showFilter = true }, onRefresh: { Task { if !busy { await loadWeek() } } }) { lesson in
            LessonNotesView(lesson: lesson, server: server, school: school, username: username, language: resolvedLanguage) { Task { await syncLanguage() } }
        }
        .task(id: "\(timeAxisMode)-\(connected)") {
            if timeAxisMode == "periods", connected, timeGrid.isEmpty { timeGrid = await client.untisSchoolCalendar().grid }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var coursesView: some View {
        Form {
            Section {
                Text(tr("Melde dich bei eduvidual an, um deine Kurse zu laden.", "Sign in to eduvidual to load your courses."))
                    .foregroundStyle(.secondary)
                TextField(tr("Benutzername", "Username"), text: $courseUsername)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField(tr("Passwort", "Password"), text: $coursePassword)
                Toggle(tr("Eduvidual-Anmeldung auf diesem Gerät speichern", "Remember Eduvidual sign-in on this device"), isOn: $rememberEduvidual)
                Button(tr("Kurse laden", "Load courses")) { Task { await loadCourses() } }
                    .disabled(busy || courseUsername.isEmpty || coursePassword.isEmpty)
            } header: { Text("eduvidual") }
            if busy { ProgressView() }
            if let courseError { Text(courseError).foregroundStyle(.red) }
            if let account = linkedCourseUsername {
                Section {
                    LabeledContent(tr("Verbundenes Konto", "Linked account"), value: account)
                    if let date = courseCachedAt ?? courseSyncedAt {
                        LabeledContent(
                            courseCachedAt == nil ? tr("Letzter Abgleich", "Last sync") : tr("Offline-Stand", "Offline snapshot"),
                            value: date.formatted(date: .abbreviated, time: .shortened)
                        )
                    }
                    Button(tr("Jetzt abgleichen", "Sync now")) { Task { await refreshCourses() } }
                    StorageRow(profile: eduvidualProfile, language: resolvedLanguage, revision: courseCacheRevision)
                    if courseCacheScope != nil {
                        Button(tr("Offline-Daten leeren", "Clear offline data")) { clearEduvidualCache() }
                    }
                    Button(tr("Eduvidual trennen", "Disconnect Eduvidual"), role: .destructive) {
                        confirmCourseDisconnect = true
                    }
                }.disabled(busy)
            }
            if coursesLoaded {
                Section {
                    NavigationLink(tr("Benachrichtigungen", "Notifications")) {
                        MoodleNotificationsView(client: client, language: resolvedLanguage, cacheScope: courseCacheScope)
                            .id(courseCacheRevision)
                    }
                    NavigationLink(tr("Materialien", "Materials")) {
                        MaterialsView(courses: courses, knownSubjects: Array(Set(lessons.map(\.subject))), client: client, language: resolvedLanguage, cacheScope: courseCacheScope)
                            .id(courseCacheRevision)
                    }
                }
                Section(tr("Meine Kurse", "My courses")) {
                    if courses.isEmpty { Text(tr("Keine Kurse gefunden.", "No courses found.")).foregroundStyle(.secondary) }
                    ForEach(courses, id: \.id) { course in
                        NavigationLink { CourseContentsView(course: course, client: client, language: resolvedLanguage, cacheScope: courseCacheScope).id(courseCacheRevision) } label: {
                            Label(course.title, systemImage: "book.closed").foregroundStyle(Theme.accent)
                        }
                    }
                }
            }
        }
        .navigationTitle(tr("Kurse", "Courses"))
        .refreshable { await refreshCourses() }
        .confirmationDialog(tr("Eduvidual und Offline-Daten entfernen?", "Remove Eduvidual and its offline data?"), isPresented: $confirmCourseDisconnect) {
            Button(tr("Eduvidual trennen", "Disconnect Eduvidual"), role: .destructive) { Task { await disconnectEduvidual() } }
        }
    }

    private func settingsCard<Content: View>(_ title: String, symbol: String, color: Color? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                IconTile(symbol: symbol, color: color)
                Text(title).font(.headline).foregroundStyle(Theme.textPrimary)
                Spacer()
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .schulpultCard(padding: 16)
    }

    private var settingsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if wide { ScreenHeader(title: tr("Einstellungen", "Settings"), subtitle: school) }
                if let error {
                    Text(error).font(.subheadline).foregroundStyle(Theme.cancelled)
                        .frame(maxWidth: .infinity, alignment: .leading).schulpultCard(padding: 14)
                }
                settingsCard(tr("Konto", "Account"), symbol: "person.circle", color: activeAccent) {
                    LabeledContent(tr("Schule", "School"), value: school)
                    Divider().overlay(activeBorder)
                    LabeledContent(tr("Benutzername", "Username"), value: username)
                    Divider().overlay(activeBorder)
                    Button(tr("Profil entfernen", "Remove profile"), role: .destructive) {
                        removeCandidate = ProfileEntry(id: activeProfileId, server: server, school: school, username: username)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.cancelled)
                    .disabled(busy)
                }
                settingsCard(tr("Profile", "Profiles"), symbol: "person.2", color: Theme.teal) {
                    ForEach(Array(registry.entries.enumerated()), id: \.element.id) { index, entry in
                        HStack(spacing: 10) {
                            Button { Task { await switchProfile(entry) } } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.username).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                                        Text(entry.school).font(.caption).foregroundStyle(Theme.textSecondary)
                                    }
                                    Spacer()
                                    if entry.id == activeProfileId {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.teal)
                                    }
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            IconButton(symbol: "trash", label: tr("Entfernen", "Remove")) { removeCandidate = entry }
                                .foregroundStyle(Theme.cancelled)
                        }
                        if index < registry.entries.count - 1 { Divider().overlay(activeBorder) }
                    }
                    Divider().overlay(activeBorder)
                    Button { Task { await startAddingProfile() } } label: {
                        Label(tr("Profil hinzufügen", "Add profile"), systemImage: "plus")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(activeAccent)
                    }.buttonStyle(.plain).disabled(busy)
                }
                languagePicker
                languageSyncSection
                settingsCard(tr("Apple Watch", "Apple Watch"), symbol: "applewatch", color: Theme.textSecondary) {
                    Toggle(tr("Stundenplan an die Uhr senden", "Send timetable to the watch"), isOn: $syncToWatch)
                        .tint(activeAccent)
                        .onChange(of: syncToWatch) { _, enabled in
                            if enabled, week == Self.startOfWeek(Date()), connected, cachedAt == nil {
                                refreshUpcoming(currentLessons: lessons, currentWeek: week)
                            } else if !enabled {
                                WatchPublisher.shared.clear(language: resolvedLanguage)
                            }
                        }
                }
                settingsCard(tr("Darstellung", "Appearance"), symbol: "paintbrush", color: activeAccent) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(tr("Design", "Theme")).font(.subheadline).foregroundStyle(Theme.textSecondary)
                        Picker(tr("Design", "Theme"), selection: $themeMode) {
                            Text(tr("System", "System")).tag("system")
                            Text(tr("Hell", "Light")).tag("light")
                            Text(tr("Dunkel", "Dark")).tag("dark")
                        }.pickerStyle(.segmented)
                    }
                    Divider().overlay(activeBorder)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(tr("Akzentfarbe", "Accent color")).font(.subheadline).foregroundStyle(Theme.textSecondary)
                        let options: [(String, String, Color)] = [
                            ("blue", tr("Blau", "Blue"), Theme.blue),
                            ("teal", tr("Türkis", "Teal"), Theme.teal),
                            ("green", tr("Grün", "Green"), Theme.success),
                            ("orange", tr("Orange", "Orange"), Theme.substitution),
                            ("pink", "Pink", Theme.exam),
                            ("system", tr("System", "System"), Theme.textSecondary),
                        ]
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(options, id: \.0) { key, label, swatch in
                                    let selected = accentColor == key
                                    Button { Haptics.tap(); accentColor = key } label: {
                                        HStack(spacing: 6) {
                                            Circle().fill(swatch).frame(width: 12, height: 12)
                                            Text(label).font(.caption.weight(.semibold))
                                        }
                                        .foregroundStyle(selected ? activeOnAccent : Theme.textPrimary)
                                        .padding(.horizontal, 11).padding(.vertical, 7)
                                        .background(Capsule().fill(selected ? activeAccent : activeNested))
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    Divider().overlay(activeBorder)
                    Toggle(tr("AMOLED-Schwarz im Dunkelmodus", "AMOLED black in dark mode"), isOn: $amoledDark).tint(activeAccent)
                    Toggle(tr("Kompakte Dichte", "Compact density"), isOn: $compactDensity).tint(activeAccent)
                    Toggle(tr("Haptisches Feedback", "Haptic feedback"), isOn: $haptics).tint(activeAccent)
                }
                settingsCard(tr("Stundenplan", "Timetable"), symbol: "calendar.day.timeline.left", color: Theme.homework) {
                    Toggle(tr("Doppelstunden zusammenfassen", "Merge double lessons"), isOn: $mergeDoubleLessons).tint(activeAccent)
                    Toggle(tr("Vergangene Stunden abdunkeln", "Dim past lessons"), isOn: $dimPastLessons).tint(activeAccent)
                    Toggle(tr("Legende anzeigen", "Show legend"), isOn: $showLegend).tint(activeAccent)
                    Divider().overlay(activeBorder)
                    HStack {
                        Text(tr("Zeitachse", "Time axis")).foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Picker(tr("Zeitachse", "Time axis"), selection: $timeAxisMode) {
                            Text(tr("Uhrzeit", "Time")).tag("time")
                            Text(tr("Stunden", "Periods")).tag("periods")
                        }.labelsHidden()
                    }
                }
                settingsCard(tr("Startseite", "Home"), symbol: "square.grid.2x2", color: Theme.success) {
                    HStack {
                        Text(tr("Start-Tab", "Start tab")).foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Picker(tr("Start-Tab", "Start tab"), selection: $startTab) {
                            ForEach(StartTab.ids, id: \.self) { Text(StartTab.title($0, resolvedLanguage)).tag($0) }
                        }.labelsHidden()
                    }
                    Divider().overlay(activeBorder)
                    NavigationLink { HomeCardsEditor(language: resolvedLanguage) } label: {
                        HStack {
                            Text(tr("Startkarten anpassen", "Customize home cards")).font(.subheadline.weight(.semibold)).foregroundStyle(activeAccent)
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                        }
                    }.buttonStyle(.plain)
                }
                timetableReminderSettings
                settingsCard(tr("Fehlzeiten", "Absences"), symbol: "calendar.badge.exclamationmark", color: Theme.roomChange) {
                    Stepper(tr("Grenze", "Limit") + ": \(absenceThresholdHours) h", value: $absenceThresholdHours, in: 4...200, step: 2)
                        .font(.subheadline).foregroundStyle(Theme.textPrimary)
                    Divider().overlay(activeBorder)
                    Stepper(tr("Frist", "Deadline") + ": \(excuseDeadlineDays) " + tr("Tage", "days"), value: $excuseDeadlineDays, in: 1...60)
                        .font(.subheadline).foregroundStyle(Theme.textPrimary)
                    Text(tr("Bestimmt die Ring-Anzeige und Erinnerungen an offene Entschuldigungen.", "Controls the absence gauge and reminders for open excuses."))
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                calendarSettings
            }
            .padding(Theme.pagePadding)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .canvasBackground()
        .navigationTitle(tr("Einstellungen", "Settings"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(wide ? .hidden : .automatic, for: .navigationBar)
        .confirmationDialog(tr("Profil mit allen Offline-Daten entfernen?", "Remove this profile and its offline data?"),
                            isPresented: Binding(get: { removeCandidate != nil }, set: { if !$0 { removeCandidate = nil } }), titleVisibility: .visible, presenting: removeCandidate) { entry in
            Button(tr("Profil entfernen", "Remove profile"), role: .destructive) { Task { await removeProfile(entry) } }
        }
    }

    private var calendarSettings: some View {
        settingsCard(tr("Kalender", "Calendar"), symbol: "calendar", color: Theme.roomChange) {
            Toggle(tr("Im Gerätekalender anzeigen", "Show in device calendar"), isOn: $calendarSync)
                .tint(activeAccent)
                .onChange(of: calendarSync) { _, enabled in Task { await setCalendar(enabled) } }
            Text(tr("Schulpult legt einen eigenen Kalender „Schulpult“ an (Prüfungen, Entfälle, Änderungen, Abgabefristen). Andere Kalender bleiben unberührt; beim Ausschalten wird er entfernt.",
                    "Schulpult creates its own “Schulpult” calendar (exams, cancelled lessons, changes, due dates). Other calendars stay untouched; turning this off removes it."))
                .font(.footnote).foregroundStyle(Theme.textSecondary)
            if calendarDenied {
                Text(tr("Kalenderzugriff wurde nicht erlaubt. Erlaube ihn in den iOS-Einstellungen.", "Calendar access was not allowed. Allow it in iOS Settings."))
                    .font(.footnote).foregroundStyle(Theme.cancelled)
            }
        }
    }

    private func setCalendar(_ enabled: Bool) async {
        if enabled {
            calendarDenied = false
            guard await DeviceCalendar.shared.requestAccess() else { calendarSync = false; calendarDenied = true; return }
            await refreshCalendar()
        } else {
            DeviceCalendar.shared.remove()
        }
        BackgroundCalendarRefresh.schedule()
    }

    /// Schreibt Prüfungen, Entfälle, Änderungen und Fristen in den Schulpult-Kalender (nur mit Erlaubnis und Schalter).
    private func refreshCalendar() async {
        guard signedIn, !signingOut, calendarSync else { return }
        let current = profileSyncGeneration
        let names = await client.untisSubjectNames()
        guard current == profileSyncGeneration, signedIn, calendarSync else { return }
        let now = Date()
        let german = resolvedLanguage != "en"
        let entries = CalendarSync.desired(now: now, german: german, lessons: reminderLessons, exams: reminderExams, homework: reminderHomework,
                                           deadlines: reminderDeadlines, subjectNames: names)
        await DeviceCalendar.shared.sync(profile: activeProfileId, desired: entries, now: now, german: german, lessonDays: Set(reminderLessons.map(\.date)))
    }

    private var homeInput: HomeInput {
        var seen = Set<String>()
        let merged = (reminderLessons + lessons).filter { seen.insert("\($0.id)-\($0.date)-\($0.startTime)").inserted }
        let done = Set((try? PlannerStore().load(server: server, school: school, username: username).homeworkDone) ?? [])
        return HomeInput(lessons: merged, exams: reminderExams, homework: reminderHomework, homeworkDone: done, absences: reminderAbsences,
                         absenceLimit: absenceThresholdHours, deadlines: reminderDeadlines)
    }

    private var timetableReminderSettings: some View {
        settingsCard(tr("Erinnerungen zum Stundenplan", "Timetable reminders"), symbol: "bell", color: Theme.substitution) {
            Toggle(tr("Morgenübersicht", "Morning briefing"), isOn: $remindBriefing)
                .tint(activeAccent)
                .onChange(of: remindBriefing) { _, enabled in Task { await refreshSchoolReminders(requestPermission: enabled) } }
            if remindBriefing {
                let minutes = Binding<Date>(get: {
                    Calendar.current.date(bySettingHour: remindBriefingMinutes / 60, minute: remindBriefingMinutes % 60, second: 0, of: .now) ?? .now
                }, set: { value in
                    let parts = Calendar.current.dateComponents([.hour, .minute], from: value)
                    remindBriefingMinutes = (parts.hour ?? 6) * 60 + (parts.minute ?? 45)
                    Task { await refreshSchoolReminders() }
                })
                DatePicker(tr("Uhrzeit", "Time"), selection: minutes, displayedComponents: .hourAndMinute)
            }
            Toggle(tr("Nächste Stunde", "Next lesson"), isOn: $remindNextLesson)
                .tint(activeAccent)
                .onChange(of: remindNextLesson) { _, enabled in Task { await refreshSchoolReminders(requestPermission: enabled) } }
            if remindNextLesson {
                HStack {
                    Text(tr("Vorlauf", "Advance notice")).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Picker(tr("Vorlauf", "Advance notice"), selection: $remindNextLessonLead) {
                        ForEach([2, 5, 10, 15], id: \.self) { Text("\($0) min").tag($0) }
                    }.labelsHidden().onChange(of: remindNextLessonLead) { _, _ in Task { await refreshSchoolReminders() } }
                }
            }
            Divider().overlay(activeBorder)
            Toggle(tr("Prüfungen", "Exams"), isOn: $remindExams)
                .tint(activeAccent)
                .onChange(of: remindExams) { _, enabled in Task { await refreshExtraReminders(requestPermission: enabled) } }
            if remindExams {
                HStack {
                    Text(tr("Tage vorher", "Days before")).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Picker(tr("Tage vorher", "Days before"), selection: $remindExamDays) {
                        ForEach([1, 2, 3, 5, 7], id: \.self) { Text("\($0)").tag($0) }
                    }.labelsHidden().onChange(of: remindExamDays) { _, _ in Task { await refreshExtraReminders() } }
                }
            }
            Toggle(tr("Hausübungen und Eduvidual-Abgaben", "Homework and Eduvidual deadlines"), isOn: $remindHomework)
                .tint(activeAccent)
                .onChange(of: remindHomework) { _, enabled in Task { await refreshExtraReminders(requestPermission: enabled) } }
            Toggle(tr("Entschuldigungsfrist", "Excuse deadline"), isOn: $remindExcuse)
                .tint(activeAccent)
                .onChange(of: remindExcuse) { _, enabled in Task { await refreshExtraReminders(requestPermission: enabled) } }
            if remindExams || remindHomework || remindExcuse {
                let evening = Binding<Date>(get: {
                    Calendar.current.date(bySettingHour: remindEveningMinutes / 60, minute: remindEveningMinutes % 60, second: 0, of: .now) ?? .now
                }, set: { value in
                    let parts = Calendar.current.dateComponents([.hour, .minute], from: value)
                    remindEveningMinutes = (parts.hour ?? 18) * 60 + (parts.minute ?? 0)
                    Task { await refreshExtraReminders() }
                })
                DatePicker(tr("Abendzeit", "Evening time"), selection: evening, displayedComponents: .hourAndMinute)
            }
            if let schoolReminderStatus {
                switch schoolReminderStatus {
                case .ready(let count): Text(tr("Geplant", "Scheduled") + " · \(count)").font(.footnote).foregroundStyle(Theme.textSecondary)
                case .permissionRequired: Text(tr("Aktiviere Schulpult-Mitteilungen in den iOS-Einstellungen.", "Enable Schulpult notifications in iOS Settings.")).font(.footnote).foregroundStyle(Theme.textSecondary)
                case .failed: Text(tr("Erinnerungen konnten nicht geplant werden.", "Could not schedule reminders.")).font(.footnote).foregroundStyle(Theme.cancelled)
                case .replaced: EmptyView()
                }
            }
        }
    }

    private var languagePicker: some View {
        let selection = Binding(get: { language }, set: { value in
            language = value
            if syncConnected { Task { await syncLanguage() } }
        })
        return settingsCard(tr("Sprache", "Language"), symbol: "globe", color: Theme.homework) {
            Picker(tr("Sprache", "Language"), selection: selection) {
                Text("Deutsch").tag("de")
                Text("English").tag("en")
                Text(tr("System", "System")).tag("system")
            }.pickerStyle(.segmented).disabled(syncBusy)
        }
    }

    private var languageSyncSection: some View {
        settingsCard(tr("Schulpult-Gerätesync", "Schulpult device sync"), symbol: "icloud", color: activeAccent) {
            if syncConnected {
                Button(tr("Jetzt abgleichen", "Sync now")) { Task { await syncLanguage() } }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(activeAccent).disabled(syncBusy)
                Divider().overlay(activeBorder)
                Button(tr("Sync-Konto abmelden", "Sign out of sync"), role: .destructive) {
                    Task {
                        syncBusy = true
                        await settingsSync.disconnect()
                        syncConnected = false
                        syncBusy = false
                        syncStatus = nil
                        syncEmail = ""
                    }
                }.font(.subheadline.weight(.semibold)).foregroundStyle(Theme.cancelled).disabled(syncBusy)
            } else {
                TextField(tr("E-Mail-Adresse", "Email address"), text: $syncEmail)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.emailAddress)
                    .textContentType(.username).disabled(syncBusy)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(activeNested))
                SecureField(tr("Passwort für Schulpult-Sync", "Schulpult sync password"), text: $syncPassword)
                    .textContentType(.password).disabled(syncBusy)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(activeNested))
                Button { Task { await connectLanguageSync() } } label: {
                    Text(tr("Sync-Konto verbinden", "Connect sync account"))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(activeOnAccent)
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                        .background(Capsule().fill(activeAccent.opacity(syncBusy || syncEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || syncPassword.isEmpty ? 0.45 : 1)))
                }
                .buttonStyle(.plain)
                .disabled(syncBusy || syncEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || syncPassword.isEmpty)
            }
            if syncBusy { ProgressView(tr("Geräte werden abgeglichen …", "Syncing devices…")) }
            switch syncStatus {
            case .updated: Text(tr("Daten abgeglichen.", "Data synced.")).font(.footnote).foregroundStyle(Theme.success)
            case .signInFailed: Text(tr("Das Sync-Konto konnte nicht verbunden werden.", "Could not connect the sync account.")).font(.footnote).foregroundStyle(Theme.cancelled)
            case .updateFailed: Text(tr("Der Geräteabgleich ist fehlgeschlagen. Du kannst es erneut versuchen.", "Device sync failed. You can try again.")).font(.footnote).foregroundStyle(Theme.cancelled)
            case nil: EmptyView()
            }
            Text(tr("Gleicht Sprache, Fehlzeiten-Einstellungen, Aufgaben, Noten und Notizen mit deinen Geräten ab. Die Anmeldung gilt für diese Sitzung.", "Syncs language, absence settings, tasks, grades and notes with your devices. Sign-in lasts for this session."))
                .font(.footnote).foregroundStyle(Theme.textSecondary)
        }
    }

    private var absenceSettings: AbsenceSettings {
        AbsenceSettings(thresholdHours: absenceThresholdHours, excuseDays: excuseDeadlineDays, remindExcuse: remindExcuse)
    }

    private func apply(_ settings: AbsenceSettings) {
        let value = settings.clamped()
        if absenceThresholdHours != value.thresholdHours { absenceThresholdHours = value.thresholdHours }
        if excuseDeadlineDays != value.excuseDays { excuseDeadlineDays = value.excuseDays }
        if remindExcuse != value.remindExcuse { remindExcuse = value.remindExcuse }
    }

    private func connectLanguageSync() async {
        guard !syncBusy else { return }
        syncBusy = true
        syncStatus = nil
        defer { syncBusy = false; syncPassword = "" }
        do {
            let current = LanguageSync.Language(rawValue: language) ?? .de
            let synced = try await settingsSync.connect(email: syncEmail, password: syncPassword, local: current, absence: absenceSettings, general: GeneralSettingsStore.read())
            language = synced.0.rawValue
            apply(synced.1)
            GeneralSettingsStore.apply(synced.2)
            syncConnected = true
            do {
                try await syncSchoolProfile()
                syncStatus = .updated
            } catch { syncStatus = .updateFailed }
        } catch { syncStatus = .signInFailed }
        if syncAgain { Task { await syncLanguage() } }
    }

    private func syncLanguage() async {
        guard syncConnected else { return }
        if syncBusy { syncAgain = true; return }
        syncBusy = true
        syncStatus = nil
        defer { syncBusy = false }
        repeat {
            syncAgain = false
            do {
                let current = LanguageSync.Language(rawValue: language) ?? .de
                let synced = try await settingsSync.sync(local: current, absence: absenceSettings, general: GeneralSettingsStore.read())
                language = synced.0.rawValue
                apply(synced.1)
                GeneralSettingsStore.apply(synced.2)
                try await syncSchoolProfile()
                syncStatus = .updated
            } catch { syncStatus = .updateFailed }
        } while syncConnected && syncAgain && !Task.isCancelled
    }

    private func syncSchoolProfile() async throws {
        guard signedIn, !signingOut else { return }
        let current = profileSyncGeneration
        let (host, schoolName, user) = (server, school, username)
        let id = ProfileSync.profileId(server: host, school: schoolName, user: user)
        let grades = GradeBookStore()
        let plan = PlannerStore()
        let sentGrades = try grades.snapshot(server: host, school: schoolName, username: user)
        let sentPlan = try plan.snapshot(server: host, school: schoolName, username: user)
        let sent = try ProfileSync.values(book: sentGrades.value, planner: sentPlan.value)
        let edited = sentGrades.editedAt.merging(sentPlan.editedAt, uniquingKeysWith: max)
        let merged = try await settingsSync.syncProfile(id: id, local: sent, editedAt: edited)
        guard current == profileSyncGeneration, signedIn, syncConnected, !Task.isCancelled else { return }
        let latestGrades = try grades.snapshot(server: host, school: schoolName, username: user)
        let latestPlan = try plan.snapshot(server: host, school: schoolName, username: user)
        if latestGrades.value != sentGrades.value || latestPlan.value != sentPlan.value ||
            latestGrades.editedAt != sentGrades.editedAt || latestPlan.editedAt != sentPlan.editedAt {
            syncAgain = true
            return
        }
        let updated = try ProfileSync.apply(merged, currentBook: sentGrades.value)
        var changed = false
        defer { if changed { profileSyncRevision += 1 } }
        if updated.book != latestGrades.value {
            try grades.save(updated.book, server: host, school: schoolName, username: user, recordEdits: false)
            changed = true
        }
        if updated.planner != latestPlan.value {
            try plan.save(updated.planner, server: host, school: schoolName, username: user, recordEdits: false)
            changed = true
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
            if remember {
                try CredentialVault.save(login)
                registry.upsert(server: login.server, school: login.school, username: login.username)
            } else {
                try CredentialVault.clear(profile: CredentialVault.id(login))
                registry.remove(CredentialVault.id(login))
            }
            registryStore.save(registry)
            addingProfile = false
            connected = true
            setupStep = 3
            signedIn = true
            profileSyncGeneration = UUID()
            PlannerReminderScheduler.shared.activate(profile: eduvidualProfile)
            let eduvidual = prepareEduvidualRestore()
            await loadWeek()
            await restoreEduvidual(eduvidual)
            if syncConnected { await syncLanguage() }
        } catch {
            connected = false
            self.error = tr("Anmeldung fehlgeschlagen.", "Sign-in failed.")
        }
    }

    /// Beendet die laufende Sitzung, ohne gespeicherte Daten zu löschen (Wechsel, Hinzufügen).
    private func endSession() async {
        profileSyncGeneration = UUID()
        watchRefresh?.cancel()
        courseCacheScope?.invalidate()
        reminderLessons = []; promptLessons = []
        schoolReminderStatus = nil
        reminderExams = []; reminderHomework = []; reminderAbsences = nil; reminderDeadlines = []
        await client.signOut()
        connected = false; cachedAt = nil
        WatchPublisher.shared.clear(language: resolvedLanguage)
        signedIn = false; password = ""; loginStep = 0; setupStep = nil; dest = .home
        lessons = []; timeGrid = []; error = nil; openPromptCount = 0
        resetEduvidualView()
    }

    /// Öffnet ein gespeichertes Profil; das Passwort kommt erst beim Laden aus dem Schlüsselbund.
    private func openStored(_ entry: ProfileEntry, syncSettings: Bool) async {
        server = entry.server; school = entry.school; username = entry.username
        remember = true
        error = nil
        profileSyncGeneration = UUID()
        signedIn = true
        PlannerReminderScheduler.shared.activate(profile: eduvidualProfile)
        let eduvidual = prepareEduvidualRestore()
        await loadWeek()
        await restoreEduvidual(eduvidual)
        if syncSettings, syncConnected { await syncLanguage() }
    }

    private func switchProfile(_ entry: ProfileEntry) async {
        guard !busy, entry.id != activeProfileId else { return }
        guard (try? CredentialVault.load(profile: entry.id)) != nil else {
            error = tr("Zugangsdaten für dieses Profil fehlen.", "Credentials for this profile are missing.")
            return
        }
        await endSession()
        registry.activate(entry.id)
        registryStore.save(registry)
        await openStored(entry, syncSettings: true)
    }

    private func startAddingProfile() async {
        guard !busy else { return }
        await endSession()
        server = ""; school = ""; username = ""; useQR = false
        remember = true
        addingProfile = true
    }

    private func cancelAddingProfile() async {
        addingProfile = false
        if let entry = registry.active { await openStored(entry, syncSettings: false) }
    }

    /// Löscht genau dieses Profil (Schlüsselbund, Caches, Erinnerungen) und wechselt ggf. zum nächsten.
    private func removeProfile(_ entry: ProfileEntry) async {
        guard !busy else { return }
        let wasActive = entry.id == activeProfileId
        let key = EduvidualCache.profileKey(server: entry.server, school: entry.school, username: entry.username)
        busy = true
        signingOut = wasActive
        do {
            try eduvidualCache.clear(profile: key)
            try MaterialStore().clear(profile: key)
            try DraftKeyVault.store()?.clear(profile: key)
            try EduvidualVault.clear(profile: key)
            try CredentialVault.clear(profile: entry.id)
        } catch {
            self.error = tr("Anmeldung konnte nicht entfernt werden.", "Could not remove the saved sign-in.")
            busy = false; signingOut = false
            return
        }
        timetableCache.clear(server: entry.server, school: entry.school, username: entry.username)
        await PlannerReminderScheduler.shared.clear(profile: key)
        registry.remove(entry.id)
        registryStore.save(registry)
        if wasActive { await endSession() }
        busy = false; signingOut = false
        if wasActive, let next = registry.active { await openStored(next, syncSettings: true) }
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
                guard let login = try CredentialVault.load(profile: activeProfileId) else { throw SchoolClient.ClientError.notSignedIn }
                try await client.signIn(login)
                connected = true
            }
            let end = Calendar.current.date(byAdding: .day, value: 6, to: requestedWeek) ?? requestedWeek
            let result = try await client.timetable(from: Self.dateNumber(requestedWeek), through: Self.dateNumber(end))
            guard requestedWeek == week else { return }
            lessons = result; cachedAt = nil
            refreshOpenPromptCount()
            if remember { timetableCache.save(result, server: server, school: school, username: username, week: weekNumber) }
            if requestedWeek == Self.startOfWeek(Date()) { refreshUpcoming(currentLessons: result, currentWeek: requestedWeek) }
        } catch {
            if requestedWeek == week {
                self.error = snapshot == nil ? tr("Stundenplan konnte nicht geladen werden.", "Could not load the timetable.") : tr("Aktualisierung fehlgeschlagen. Gespeicherter Stand wird angezeigt.", "Update failed. Showing the saved snapshot.")
            }
        }
    }

    private func refreshUpcoming(currentLessons: [SchoolLesson], currentWeek: Date) {
        watchRefresh?.cancel()
        let calendar = Calendar.current
        let today = Self.dateNumber(Date())
        let current = profileSyncGeneration
        let visible = currentLessons.filter { $0.date >= today }
        reminderLessons = visible
        if syncToWatch { WatchPublisher.shared.publish(lessons: visible, language: resolvedLanguage, merge: mergeDoubleLessons) }
        watchRefresh = Task {
            guard let nextWeek = calendar.date(byAdding: .day, value: 7, to: currentWeek),
                  let nextEnd = calendar.date(byAdding: .day, value: 6, to: nextWeek),
                  let examsEnd = calendar.date(byAdding: .day, value: 45, to: Date()) else { return }
            let following = (try? await client.timetable(from: Self.dateNumber(nextWeek), through: Self.dateNumber(nextEnd))) ?? []
            guard !Task.isCancelled, signedIn, current == profileSyncGeneration else { return }
            reminderLessons = visible + following
            await refreshSchoolReminders()
            // Nur erfolgreich geladene Bereiche ersetzen den bisherigen Stand.
            let school = await client.untisSchoolCalendar()
            let year = school.schoolYear(containing: Date(), calendar: calendar)
            let exams = try? await client.untisModule(.exams, from: today, through: Self.dateNumber(examsEnd))
            let homework = try? await client.untisModule(.homeworks, from: today, through: Self.dateNumber(examsEnd))
            let absences = try? await client.untisAbsences(from: year.lowerBound, through: year.upperBound)
            let deadlines = try? await client.eduvidualOpenDeadlines()
            let pastExams = try? await client.untisModule(.exams, from: year.lowerBound, through: today)
            let released = try? await client.untisGrades(from: year.lowerBound, through: today)
            guard !Task.isCancelled, signedIn, current == profileSyncGeneration else { return }
            if let exams { reminderExams = exams }
            if pastExams != nil || released != nil { importGrades(exams: pastExams ?? [], grades: released ?? []) }
            await loadPromptLessons()
            if let homework { reminderHomework = homework }
            if let absences { reminderAbsences = absences }
            if let deadlines { reminderDeadlines = deadlines }
            await refreshExtraReminders()
            await refreshSchoolReminders()
            await refreshCalendar()
            guard !Task.isCancelled, current == profileSyncGeneration, syncToWatch else { return }
            let summary = AbsenceStats.summary(reminderAbsences ?? [], year: year, calendar: calendar, school: school)
            let extras = WatchExtras(
                exam: UntisModuleParser.nextWatchExam(reminderExams, from: today),
                abs: reminderAbsences == nil ? nil : WatchAbsence(hours: summary.openHours, limit: absenceThresholdHours),
                due: EduvidualDeadline.nextWatchDue(reminderDeadlines, at: Date(), calendar: calendar))
            WatchPublisher.shared.publish(lessons: visible + following, language: resolvedLanguage, extras: extras, merge: mergeDoubleLessons)
        }
    }

    /// Lädt den Stundenplan seit der ältesten Prüfung, die auf ihr Ergebnis wartet, in Abschnitten (ganzer Stundenplan statt zwei Wochen).
    private func loadPromptLessons() async {
        let current = profileSyncGeneration
        guard let book = try? GradeBookStore().load(server: server, school: school, username: username),
              let range = book.resultPromptRange(now: .now) else { promptLessons = []; return }
        var all: [SchoolLesson] = []
        for part in DayRange.chunks(from: range.from, through: range.through) {
            guard let lessons = try? await client.timetable(from: part.from, through: part.through) else { continue }
            all += lessons
        }
        guard !Task.isCancelled, signedIn, current == profileSyncGeneration else { return }
        promptLessons = all
        refreshOpenPromptCount()
    }

    /// Legt Einträge für beendete Prüfungen an und füllt freigegebene Noten ein (wie Flutter `_updateGradeBookFromSync`).
    private func importGrades(exams: [UntisModuleItem], grades: [UntisGrade]) {
        let store = GradeBookStore()
        guard let book = try? store.load(server: server, school: school, username: username) else { return }
        let next = book.syncingExams(exams, now: .now).applyingUntisGrades(grades + exams.compactMap(UntisGradeParser.fromExam))
        guard next != book, (try? store.save(next, server: server, school: school, username: username)) != nil else { return }
        profileSyncRevision += 1
        Task { await syncLanguage() }
    }

    private func briefingExtras() -> BriefingExtras {
        let planner = (try? PlannerStore().load(server: server, school: school, username: username)) ?? PlannerData()
        return BriefingExtras(exams: reminderExams, homework: reminderHomework, homeworkDone: Set(planner.homeworkDone),
                              deadlines: reminderDeadlines, todos: planner.todos)
    }

    /// Erinnerungen neu planen, wenn sich Planerdaten ändern (Morgenübersicht und Hausübungen).
    private func refreshPlannerReminders() async {
        refreshOpenPromptCount()
        await refreshSchoolReminders()
        await refreshExtraReminders()
    }

    private func refreshSchoolReminders(requestPermission: Bool = false) async {
        guard signedIn, !signingOut else { return }
        let current = profileSyncGeneration
        let plan = TimetableReminder.plan(reminderLessons, after: .now, language: resolvedLanguage,
            briefingMinute: remindBriefing ? remindBriefingMinutes : nil,
            lead: remindNextLesson ? remindNextLessonLead : nil, extras: briefingExtras())
        let result = await PlannerReminderScheduler.shared.refreshTimetable(plan, profile: eduvidualProfile, requestPermission: requestPermission)
        if case .replaced = result { return }
        if current == profileSyncGeneration { schoolReminderStatus = result }
    }

    private func refreshExtraReminders(requestPermission: Bool = false) async {
        guard signedIn, !signingOut else { return }
        let current = profileSyncGeneration
        let settings = SchoolReminderSettings(exams: remindExams, examDays: remindExamDays, homework: remindHomework,
                                              excuse: remindExcuse, excuseDays: excuseDeadlineDays, eveningMinute: remindEveningMinutes)
        let done = Set((try? PlannerStore().load(server: server, school: school, username: username).homeworkDone) ?? [])
        let plan = SchoolReminderPlan.plan(exams: reminderExams, homework: reminderHomework, absences: reminderAbsences ?? [],
                                           deadlines: reminderDeadlines, settings: settings, homeworkDone: done, after: .now, language: resolvedLanguage)
        let result = await PlannerReminderScheduler.shared.refreshExtras(plan, profile: eduvidualProfile, requestPermission: requestPermission)
        guard current == profileSyncGeneration else { return }
        switch result {
        case .permissionRequired, .failed: schoolReminderStatus = result
        default: break
        }
    }

    private func prepareEduvidualRestore() -> EduvidualCredentials? {
        do {
            guard let credentials = try EduvidualVault.load(profile: eduvidualProfile) else { return nil }
            rememberEduvidual = true
            courseCacheScope = .init(profile: eduvidualProfile, account: credentials.username)
            courseUsername = credentials.username
            linkedCourseUsername = credentials.username
            if let snapshot = courseCacheScope?.load([SchoolCourse].self, resource: "courses") {
                courses = snapshot.value
                coursesLoaded = true
                courseCachedAt = snapshot.savedAt
            }
            return credentials
        } catch {
            courseError = eduvidualErrorText(error, language: resolvedLanguage)
            return nil
        }
    }

    private func restoreEduvidual(_ credentials: EduvidualCredentials?) async {
        guard !busy, let credentials else { return }
        busy = true
        defer { busy = false }
        do {
            try await client.connectEduvidual(credentials, profile: eduvidualProfile)
            try await syncCourses()
        } catch { courseError = eduvidualErrorText(error, language: resolvedLanguage) }
    }

    private func loadCourses() async {
        let name = courseUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !busy, !name.isEmpty, !coursePassword.isEmpty else { return }
        busy = true
        let credentials = EduvidualCredentials(username: name, password: coursePassword)
        let persist = rememberEduvidual
        let profile = eduvidualProfile
        coursePassword = ""
        courseError = nil
        defer { busy = false }

        do {
            // Validate the replacement before changing the prior account or its offline data.
            let cleared = try await client.replaceEduvidual(
                credentials, profile: profile, persist: persist, replacingAccount: linkedCourseUsername != name
            )
            if cleared {
                courses = []
                coursesLoaded = false
                courseCachedAt = nil
                courseSyncedAt = nil
                courseCacheRevision += 1
            }
            linkedCourseUsername = name
            courseCacheScope?.invalidate()
            courseCacheScope = persist ? .init(profile: profile, account: name) : nil
            try await syncCourses()
        } catch { courseError = eduvidualErrorText(error, language: resolvedLanguage) }
    }

    private func refreshCourses() async {
        guard !busy, linkedCourseUsername != nil else { return }
        busy = true
        courseError = nil
        defer { busy = false }
        do { try await syncCourses() }
        catch {
            if coursesLoaded { courseCachedAt = courseCachedAt ?? courseSyncedAt }
            courseError = eduvidualErrorText(error, language: resolvedLanguage)
        }
    }

    private func syncCourses() async throws {
        let result = try await client.eduvidualCourses()
        let syncedAt = Date()
        courses = result
        coursesLoaded = true
        courseCachedAt = nil
        courseSyncedAt = syncedAt
        courseCacheScope?.save(result, resource: "courses", at: syncedAt)
    }

    private func clearEduvidualCache() {
        do {
            try eduvidualCache.clear(profile: eduvidualProfile)
            try MaterialStore().clear(profile: eduvidualProfile)
            courseCacheScope?.invalidate()
            if let account = linkedCourseUsername { courseCacheScope = .init(profile: eduvidualProfile, account: account) }
            courseCacheRevision += 1
            if courseCachedAt != nil {
                courses = []
                coursesLoaded = false
                courseCachedAt = nil
            }
        } catch { courseError = eduvidualErrorText(error, language: resolvedLanguage) }
    }

    private func disconnectEduvidual() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try eduvidualCache.clear(profile: eduvidualProfile)
            try MaterialStore().clear(profile: eduvidualProfile)
            try DraftKeyVault.store()?.clear(profile: eduvidualProfile)
            try EduvidualVault.clear(profile: eduvidualProfile)
            courseCacheScope?.invalidate()
            await client.disconnectEduvidual()
            resetEduvidualView()
            // Abgaben des getrennten Kontos dürfen weder erinnern noch auf der Uhr stehen bleiben.
            reminderDeadlines = []
            await refreshExtraReminders()
            await refreshSchoolReminders()
            if syncToWatch, week == Self.startOfWeek(Date()), connected, cachedAt == nil {
                refreshUpcoming(currentLessons: lessons, currentWeek: week)
            }
        } catch { courseError = eduvidualErrorText(error, language: resolvedLanguage) }
    }

    private func resetEduvidualView() {
        courses = []
        coursesLoaded = false
        linkedCourseUsername = nil
        courseCacheScope?.invalidate()
        courseCacheScope = nil
        courseUsername = ""
        coursePassword = ""
        courseCachedAt = nil
        courseSyncedAt = nil
        courseError = nil
        rememberEduvidual = false
        courseCacheRevision += 1
    }

    private var shownLessons: [SchoolLesson] { DisplayOptions.merge(lessons, enabled: mergeDoubleLessons) }

    private func isPast(_ lesson: SchoolLesson) -> Bool {
        let now = Date()
        let parts = Calendar.current.dateComponents([.hour, .minute], from: now)
        return DisplayOptions.isPast(lesson, today: Self.dateNumber(now), time: (parts.hour ?? 0) * 100 + (parts.minute ?? 0))
    }

    private func moveWeek(_ amount: Int) {
        Haptics.tap()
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

private func eduvidualErrorText(_ error: Error, language: String) -> String {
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
        if error is CredentialVault.VaultError {
            return tr("Der System-Schlüsselbund ist nicht verfügbar.", "The system keychain is unavailable.")
        }
        if error is URLError {
            return tr("Eduvidual ist über das Netzwerk nicht erreichbar.", "Eduvidual could not be reached over the network.")
        }
        return tr("Eduvidual-Daten konnten nicht aktualisiert werden.", "Could not update Eduvidual data.")
    }
}

private struct EduvidualReadView<Value: Codable, Content: View>: View {
    let language: String
    let scope: EduvidualCache.Scope?
    let resource: String
    var refreshRevision = 0
    let fetch: () async throws -> Value
    @ViewBuilder let content: (Value?) -> Content
    @State private var value: Value?
    @State private var savedAt: Date?
    @State private var loadedAt: Date?
    @State private var failure: String?
    @State private var loading = false

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        List {
            if let date = savedAt {
                LabeledContent(tr("Offline-Stand", "Offline snapshot"), value: date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if loading && value == nil { ProgressView() }
            if let failure {
                Text(failure).foregroundStyle(.red)
                if value == nil {
                    Text(tr("Keine gespeicherten Daten verfügbar.", "No saved data available.")).foregroundStyle(.secondary)
                }
                Button(tr("Erneut versuchen", "Try again")) { Task { await load() } }.disabled(loading)
            }
            content(value)
        }
        .task(id: refreshRevision) { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        failure = nil
        defer { loading = false }
        if value == nil, let snapshot = scope?.load(Value.self, resource: resource) {
            value = snapshot.value
            savedAt = snapshot.savedAt
        }
        do {
            let result = try await fetch()
            try Task.checkCancellation()
            let now = Date()
            value = result
            savedAt = nil
            loadedAt = now
            scope?.save(result, resource: resource, at: now)
        } catch {
            guard !Task.isCancelled else { return }
            savedAt = savedAt ?? loadedAt
            failure = eduvidualErrorText(error, language: language)
        }
    }
}

private struct CourseContentsView: View {
    let course: SchoolCourse
    let client: SchoolClient
    let language: String
    let cacheScope: EduvidualCache.Scope?

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        EduvidualReadView(language: language, scope: cacheScope, resource: "contents-\(course.id)", fetch: {
            try await client.eduvidualContents(courseID: course.id)
        }) { sections in
            Section(tr("Aktivitäten", "Activities")) {
                NavigationLink(tr("Noten", "Grades")) {
                    MoodleGradesView(courseID: course.id, client: client, language: language, cacheScope: cacheScope)
                }
                NavigationLink(tr("Aufgaben", "Assignments")) { activityList("assignment") }
                NavigationLink(tr("Foren", "Forums")) { activityList("forum") }
                NavigationLink(tr("Tests", "Quizzes")) { activityList("quiz") }
            }
            if let sections {
                if sections.isEmpty { Text(tr("Keine Kursinhalte gefunden.", "No course contents found.")).foregroundStyle(.secondary) }
                let progress = CourseProgress(sections)
                if progress.total > 0 {
                    Section(tr("Fortschritt", "Progress")) {
                        ProgressView(value: progress.fraction) {
                            Text(tr("\(progress.done) von \(progress.total) Aktivitäten abgeschlossen", "\(progress.done) of \(progress.total) activities completed"))
                        }.tint(Theme.accent)
                    }
                }
                ForEach(sections) { section in
                    Section(section.name) {
                        if section.activities.isEmpty { Text(tr("Keine Aktivitäten.", "No activities.")).foregroundStyle(.secondary) }
                        ForEach(section.activities) { activity in
                            HStack {
                                Text(activity.name)
                                if (activity.tracking ?? 0) > 0 {
                                    Spacer()
                                    Image(systemName: (1...3).contains(activity.state ?? 0) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle((1...3).contains(activity.state ?? 0) ? Color.green : Color.secondary)
                                        .accessibilityLabel((1...3).contains(activity.state ?? 0) ? tr("Abgeschlossen", "Completed") : tr("Offen", "Open"))
                                }
                            }
                            ForEach(activity.files ?? []) { file in
                                MaterialFileRow(file: file, client: client, scope: cacheScope, language: language)
                            }
                        }
                    }
                }
            }
        }.navigationTitle(course.title)
    }

    private func activityList(_ kind: String) -> some View {
        MoodleListView(courseID: course.id, client: client, language: language, kind: kind, cacheScope: cacheScope)
    }
}

private struct MoodleListView: View {
    private struct ForumTarget: Identifiable {
        struct ID: Hashable {
            let target: Int
            let generation: Int
        }
        let id: ID
        let subject: String
    }

    let courseID: Int
    let client: SchoolClient
    let language: String
    let kind: String
    let cacheScope: EduvidualCache.Scope?
    var parentID: Int = 0
    @State private var forumPermission: EduvidualForumWrite.Permission?
    @State private var forumPermissionOnline = false
    @State private var forumDrafts: [ForumTarget.ID: EduvidualForumDraft] = [:]
    @State private var forumTarget: ForumTarget?
    @State private var revision = 0
    @State private var confirmedForumID: Int?

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        EduvidualReadView(language: language, scope: cacheScope, resource: "\(kind)-\(courseID)-\(parentID)", fetch: fetch) { items in
            if let confirmedForumID {
                Text(tr("Eduvidual bestätigt den Beitrag (ID \(confirmedForumID)).", "Eduvidual confirmed the post (ID \(confirmedForumID))."))
                    .foregroundStyle(.secondary)
            }
            if kind == "discussion", let target = composeTarget(for: parentID, subject: "") {
                Button(tr("Neues Thema", "New topic")) { forumTarget = target }
            }
            if let items {
                if items.isEmpty { Text(tr("Keine Einträge gefunden.", "No items found.")).foregroundStyle(.secondary) }
                ForEach(items) { item in
                    if kind == "assignment" {
                        NavigationLink {
                            MoodleSubmissionView(item: item, courseID: courseID, client: client, language: language, cacheScope: cacheScope)
                        } label: { row(item) }
                    } else if let childKind {
                        VStack(alignment: .leading, spacing: 8) {
                            NavigationLink {
                                MoodleListView(courseID: courseID, client: client, language: language, kind: childKind, cacheScope: cacheScope, parentID: item.id)
                            } label: { row(item) }
                            if let link = item.link, let url = URL(string: link) {
                                Link(tr("Test im Browser starten", "Start quiz in browser"), destination: url)
                                    .buttonStyle(.borderless)
                            }
                        }
                    } else if kind == "post", let target = composeTarget(for: item.id, subject: "Re: \(item.title)") {
                        VStack(alignment: .leading, spacing: 8) {
                            row(item)
                            Button(tr("Antworten", "Reply")) { forumTarget = target }
                                .buttonStyle(.borderless)
                        }
                    } else { row(item) }
                }
            }
        }
        .id(revision)
        .navigationTitle(title)
        .task(id: revision) { await loadForumPermissions() }
        .sheet(item: $forumTarget) { target in
            if let action = forumAction {
                EduvidualForumComposer(action: action, client: client, scopeID: forumScopeID, targetID: target.id.target,
                                       generation: target.id.generation, language: language, draft: forumDraft(for: target)) { id in
                    forumDrafts.removeValue(forKey: target.id)
                    confirmedForumID = id
                    revision += 1
                } onUncertain: {
                    confirmedForumID = nil
                    revision += 1
                }
            }
        }
    }

    private var forumAction: EduvidualForumWrite? {
        switch kind {
        case "discussion": return .topic
        case "post": return .reply
        default: return nil
        }
    }

    private var forumScopeID: Int { kind == "discussion" ? courseID : parentID }

    @MainActor private func loadForumPermissions() async {
        guard let action = forumAction else { return }
        do {
            let permissions = try await client.moodleForumPermissions(action, scopeID: forumScopeID)
            try Task.checkCancellation()
            forumPermission = permissions
            forumPermissionOnline = true
            forumDrafts = forumDrafts.filter { $0.key.generation == permissions.generation }
        } catch {
            if !Task.isCancelled { forumPermissionOnline = false }
        }
    }

    private func composeTarget(for id: Int, subject: String) -> ForumTarget? {
        guard let forumPermission else { return nil }
        let key = ForumTarget.ID(target: id, generation: forumPermission.generation)
        guard forumDrafts[key] != nil || forumPermissionOnline && forumPermission.targets.contains(id) else { return nil }
        return ForumTarget(id: key, subject: subject)
    }

    private func forumDraft(for target: ForumTarget) -> Binding<EduvidualForumDraft> {
        Binding(get: { forumDrafts[target.id] ?? EduvidualForumDraft(subject: target.subject) },
                set: { forumDrafts[target.id] = $0 })
    }

    private var childKind: String? {
        switch kind {
        case "forum": return "discussion"
        case "quiz": return "attempt"
        case "discussion": return "post"
        default: return nil
        }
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

    private func fetch() async throws -> [MoodleItem] {
        switch kind {
        case "assignment": return try await client.moodleAssignments(courseID: courseID)
        case "forum": return try await client.moodleForums(courseID: courseID)
        case "discussion": return try await client.moodleDiscussions(id: parentID)
        case "quiz": return try await client.moodleQuizzes(courseID: courseID)
        case "post": return try await client.moodlePosts(id: parentID)
        default: return try await client.moodleAttempts(id: parentID)
        }
    }
}

private struct MoodleSubmissionView: View {
    let item: MoodleItem
    let courseID: Int
    let client: SchoolClient
    let language: String
    let cacheScope: EduvidualCache.Scope?
    @State private var submissionRevision = 0

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        EduvidualReadView(language: language, scope: cacheScope, resource: "submission-\(item.id)", refreshRevision: submissionRevision, fetch: {
            try await client.moodleSubmission(id: item.id)
        }) { submission in
            if !item.detail.isEmpty { LabeledContent(tr("Fällig", "Due"), value: item.detail) }
            if let submission {
                LabeledContent(tr("Abgabe", "Submission"), value: statusText(submission.state))
                if let grade = submission.grade, !grade.isEmpty { LabeledContent(tr("Bewertung", "Grade"), value: grade) }
            }
            NavigationLink(tr("Online-Text", "Online text")) {
                EduvidualOnlineTextView(client: client, courseID: courseID, assignmentID: item.id, language: language, scope: cacheScope) {
                    submissionRevision += 1
                }
            }
            NavigationLink(tr("Dateien", "Files")) {
                EduvidualFilesView(client: client, courseID: courseID, assignmentID: item.id, language: language, scope: cacheScope) {
                    submissionRevision += 1
                }
            }
        }.navigationTitle(item.title)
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
}

private struct MoodleGradesView: View {
    let courseID: Int
    let client: SchoolClient
    let language: String
    let cacheScope: EduvidualCache.Scope?

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        EduvidualReadView(language: language, scope: cacheScope, resource: "grades-\(courseID)", fetch: {
            try await client.moodleGrades(courseID: courseID)
        }) { grades in
            if let grades {
                if grades.isEmpty { Text(tr("Keine Noten gefunden.", "No grades found.")).foregroundStyle(.secondary) }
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
        }.navigationTitle(tr("Noten", "Grades"))
    }

    private func plain(_ value: String) -> String { value.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression) }
}

private struct MoodleNotificationsView: View {
    let client: SchoolClient
    let language: String
    let cacheScope: EduvidualCache.Scope?
    private let cacheResource = "notifications"
    @State private var items: [MoodleNotification] = []
    @State private var loading = false
    @State private var loaded = false
    @State private var failure: String?
    @State private var cachedAt: Date?
    @State private var lastResultAt: Date?
    @State private var markingID: Int?
    @State private var markFailed = false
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
                Button(tr("Erneut versuchen", "Try again")) { Task { await load() } }
                    .disabled(loading)
            }
            if loaded && items.isEmpty {
                Text(tr("Keine Benachrichtigungen gefunden.", "No notifications found.")).foregroundStyle(.secondary)
            }
            if !items.isEmpty {
                if markFailed { Text(tr("Die Benachrichtigung konnte nicht als gelesen markiert werden.", "Could not mark the notification as read.")).foregroundStyle(.red) }
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(item.subject).font(.headline)
                        if !item.text.isEmpty { Text(item.text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)) }
                        if let created = item.created { Text(created, style: .date).font(.caption).foregroundStyle(.secondary) }
                        if !item.read {
                            Button(tr("Als gelesen markieren", "Mark as read")) { Task { await markRead(item.id) } }
                                .disabled(markingID != nil || loading || cachedAt != nil)
                        } else { Text(tr("Gelesen", "Read")).font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
        }.navigationTitle(tr("Benachrichtigungen", "Notifications")).task { await load() }.refreshable { await load() }
    }
    private func load() async {
        guard !loading, markingID == nil else { return }
        loading = true
        failure = nil
        defer { loading = false }
        if !loaded, let snapshot = cacheScope?.load([MoodleNotification].self, resource: cacheResource) {
            items = snapshot.value
            loaded = true
            cachedAt = snapshot.savedAt
        }
        do {
            let result = try await client.moodleNotifications()
            try Task.checkCancellation()
            let now = Date()
            items = result
            loaded = true
            lastResultAt = now
            cachedAt = nil
            cacheScope?.save(items, resource: cacheResource, at: now)
        } catch {
            guard !Task.isCancelled else { return }
            failure = eduvidualErrorText(error, language: language)
            cachedAt = cachedAt ?? lastResultAt
        }
    }
    private func markRead(_ id: Int) async {
        guard markingID == nil, !loading, cachedAt == nil else { return }
        markingID = id; markFailed = false
        defer { markingID = nil }
        do {
            try await client.markMoodleNotificationRead(id: id)
            if let index = items.firstIndex(where: { $0.id == id }) {
                items[index].read = true
                cacheScope?.save(items, resource: cacheResource, at: lastResultAt ?? Date())
            }
        } catch { markFailed = true }
    }
}
