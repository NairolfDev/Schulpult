import BackgroundTasks
import Foundation

/// Gleicht den Schulpult-Kalender im Hintergrund ab (`BGAppRefreshTask`), wenn „Im Gerätekalender anzeigen“ an ist und der Zugriff erlaubt wurde.
/// iOS bestimmt, ob und wann die Aufgabe läuft. Die Zugangsdaten liegen nur bei entsperrtem Gerät im Schlüsselbund; ohne sie endet der Lauf still.
@MainActor
enum BackgroundCalendarRefresh {
    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: BackgroundCalendar.identifier, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { task.setTaskCompleted(success: false); return }
            Task { @MainActor in handle(task) }
        }
    }

    /// Plant den nächsten Lauf oder nimmt ihn zurück, wenn der Kalenderabgleich aus ist.
    static func schedule() {
        let scheduler = BGTaskScheduler.shared
        guard UserDefaults.standard.bool(forKey: "calendarSync") else { scheduler.cancel(taskRequestWithIdentifier: BackgroundCalendar.identifier); return }
        let request = BGAppRefreshTaskRequest(identifier: BackgroundCalendar.identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: BackgroundCalendar.minimumInterval)
        try? scheduler.submit(request)
    }

    private static func handle(_ task: BGAppRefreshTask) {
        schedule()
        let work = Task { @MainActor in
            let finished = await run()
            task.setTaskCompleted(success: finished)
        }
        task.expirationHandler = { work.cancel() }
    }

    /// `false`, wenn etwas fehlschlug (iOS plant dann weiter wie gewohnt); ein Abbruch schreibt nichts halb in den Kalender.
    private static func run() async -> Bool {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: "calendarSync"), DeviceCalendar.shared.hasAccess else { return true }
        guard let entry = ProfileRegistryStore().load().active, let login = (try? CredentialVault.load(profile: entry.id)) ?? nil else { return false }
        let client = SchoolClient()
        guard (try? await client.signIn(login)) != nil else { return false }
        let now = Date()
        let calendar = Calendar.current
        let plan = BackgroundCalendar.spans(now: now, calendar: calendar)
        var lessons: [SchoolLesson]? = []
        for week in plan.weeks {
            guard let rows = try? await client.timetable(from: week.from, through: week.through) else { lessons = nil; break }
            lessons = (lessons ?? []) + rows
        }
        let exams = try? await client.untisModule(.exams, from: plan.ahead.from, through: plan.ahead.through)
        let homework = try? await client.untisModule(.homeworks, from: plan.ahead.from, through: plan.ahead.through)
        let names = (try? await client.untisSubjectNames()) ?? [:]
        var deadlines: [EduvidualDeadline]?
        let profile = EduvidualCache.profileKey(server: entry.server, school: entry.school, username: entry.username)
        var deadlinesFailed = false
        if let credentials = (try? EduvidualVault.load(profile: profile)) ?? nil {
            if (try? await client.connectEduvidual(credentials)) != nil { deadlines = try? await client.eduvidualOpenDeadlines(now: now) }
            deadlinesFailed = deadlines == nil
        }
        await client.signOut()
        // Nicht geladene Fristen würden im Kalender als „abgesagt“ gelten.
        guard !deadlinesFailed else { return false }
        let german = BackgroundCalendar.isGerman(defaults.string(forKey: "language"))
        guard !Task.isCancelled,
              let entries = BackgroundCalendar.entries(now: now, german: german, lessons: lessons, exams: exams, homework: homework,
                                                       deadlines: deadlines, subjectNames: names, calendar: calendar) else { return false }
        await DeviceCalendar.shared.sync(profile: entry.id, desired: entries, now: now, german: german, lessonDays: Set((lessons ?? []).map(\.date)))
        return true
    }
}
