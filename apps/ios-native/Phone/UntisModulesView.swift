import SwiftUI

struct UntisModulesView: View {
    let client: SchoolClient
    let language: String
    var server = ""
    var schoolName = ""
    var username = ""
    var keepOffline = false
    var profileChanged: () -> Void = {}
    private let store = PlannerStore()
    @State private var planner = PlannerData()
    @State private var plannerError: String?
    /// Fester Bereich (Aufgaben, Fehlzeiten); ohne Angabe wählt man per Umschalter.
    var fixed: UntisModule? = nil
    @State private var picked: UntisModule = .exams
    private var module: UntisModule { fixed ?? picked }
    @State private var items: [UntisModuleItem] = []
    @State private var absenceEntries: [AbsenceEntry] = []
    @State private var schoolCalendar = SchoolCalendar()
    @State private var error: String?
    @State private var loading = false
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    var body: some View {
        List {
            if fixed == nil { NavigationLink {
                UntisMessagesView(client: client, language: language, server: server, schoolName: schoolName, username: username, keepOffline: keepOffline)
            } label: { Label(tr("Nachrichten", "Messages"), systemImage: "envelope") } }
            if fixed == nil { Picker(tr("Bereich", "Section"), selection: $picked) {
                ForEach(UntisModule.allCases) { Text($0.title(language)).tag($0) }
            }.pickerStyle(.segmented) }
            Text(module == .absences ? tr("Zeitraum: aktuelles Schuljahr", "Period: current school year") : tr("Zeitraum: sechs Monate vor bis sechs Monate nach heute", "Period: six months before to six months after today"))
                .font(.caption).foregroundStyle(.secondary)
            if let plannerError { Text(plannerError).font(.footnote).foregroundStyle(.red) }
            if loading { ProgressView() }
            else if let error { Text(error).foregroundStyle(.secondary) }
            else if module == .absences { AbsenceYearView(entries: absenceEntries, school: schoolCalendar, schoolName: schoolName, username: username, language: language,
                                                      report: { report in try await client.reportAbsence(report); await load() }) }
            else if items.isEmpty { Text(tr("Keine Einträge im Zeitraum.", "No entries in this period.")).foregroundStyle(.secondary) }
            else {
                ForEach(items) { item in
                    HStack(alignment: .top, spacing: 12) {
                        if module == .homeworks, item.rawID > 0 { homeworkCheck(item) }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title.isEmpty ? module.title(language) : item.title).font(.headline).foregroundStyle(Theme.textPrimary)
                            if item.date > 0 {
                                Text(formatted(item.date)).font(.subheadline.weight(.semibold))
                                    .foregroundStyle(module == .exams ? Theme.exam : Theme.homework)
                            }
                            ForEach(Array(item.details.enumerated()), id: \.offset) { _, detail in Text(detail).font(.subheadline).foregroundStyle(Theme.textSecondary) }
                            if module == .exams, item.rawID > 0, item.date > 0 { studyPlanRow(item) }
                        }
                        Spacer(minLength: 0)
                    }
                    .listRowBackground(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surface)
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.border)).padding(.vertical, 4))
                    .listRowSeparator(.hidden)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(fixed.map { $0.title(language) } ?? tr("WebUntis", "WebUntis"))
        .task(id: module) { planner = (try? store.load(server: server, school: schoolName, username: username)) ?? PlannerData(); await load() }
        .refreshable { await load() }
    }
    private func homeworkCheck(_ item: UntisModuleItem) -> some View {
        let done = PlannerLogic.isHomeworkDone(planner, id: item.rawID, completedInUntis: item.completed)
        return Button { savePlanner(PlannerLogic.settingHomework(planner, id: item.rawID, done: !done)) } label: {
            Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundStyle(done ? Theme.success : Theme.textTertiary)
        }
        .buttonStyle(.plain).disabled(item.completed)
        .accessibilityLabel(done ? tr("Als offen markieren", "Mark incomplete") : tr("Als erledigt markieren", "Mark complete"))
    }
    @ViewBuilder private func studyPlanRow(_ item: UntisModuleItem) -> some View {
        if PlannerLogic.hasStudyPlan(planner, examID: item.rawID) {
            Button(tr("Lernplan entfernen", "Remove study plan"), role: .destructive) {
                savePlanner(PlannerLogic.removingStudyPlan(planner, examID: item.rawID))
            }.font(.footnote).buttonStyle(.borderless)
        } else if item.date >= Self.dateNumber(Date()) {
            Button(tr("Lernplan erstellen", "Create study plan")) {
                let tasks = PlannerLogic.studyPlan(examID: item.rawID, subject: item.subject.isEmpty ? item.title : item.subject,
                                                   text: item.details.first ?? "", examDate: item.date, today: Date(), language: language)
                if tasks.isEmpty { plannerError = tr("Für einen Lernplan ist die Zeit zu knapp.", "Too little time left for a study plan.") }
                else { var next = planner; next.todos.append(contentsOf: tasks); savePlanner(next) }
            }.font(.footnote).buttonStyle(.borderless)
        }
    }
    private func savePlanner(_ next: PlannerData) {
        do { try store.save(next, server: server, school: schoolName, username: username); planner = next; plannerError = nil; profileChanged() }
        catch { plannerError = tr("Änderung konnte nicht gespeichert werden.", "Could not save the change.") }
    }
    private static func dateNumber(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }
    private func formatted(_ value: Int) -> String {
        let year = value / 10000, month = value / 100 % 100, day = value % 100
        return language == "en" ? "\(year)-\(String(format: "%02d-%02d", month, day))" : "\(day).\(month).\(year)"
    }
    @MainActor private func load() async {
        let requested = module
        loading = true; error = nil; items = []; absenceEntries = []
        let calendar = Calendar.current
        let now = Date()
        let start = calendar.date(byAdding: .month, value: -6, to: now) ?? now
        let end = calendar.date(byAdding: .month, value: 6, to: now) ?? now
        func number(_ date: Date) -> Int { let c = calendar.dateComponents([.year, .month, .day], from: date); return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0) }
        do {
            if requested == .absences {
                let calendarData = await client.untisSchoolCalendar()
                let year = calendarData.schoolYear(containing: now, calendar: calendar)
                let rows = try await client.untisAbsences(from: year.lowerBound, through: year.upperBound)
                guard requested == module else { return }
                absenceEntries = rows
                schoolCalendar = calendarData
                loading = false
                return
            }
            let result = try await client.untisModule(requested, from: number(start), through: number(end))
            guard requested == module else { return }
            items = result
        } catch {
            guard requested == module else { return }
            switch error {
            case SchoolClient.UntisModuleError.permission: self.error = tr("Für diesen Bereich fehlt die Berechtigung.", "You do not have permission for this section.")
            case SchoolClient.UntisModuleError.unavailable: self.error = tr("Dieser Bereich ist an deiner Schule nicht verfügbar.", "This section is unavailable at your school.")
            case SchoolClient.UntisModuleError.sessionExpired: self.error = tr("Die Sitzung ist abgelaufen. Bitte erneut anmelden.", "Your session expired. Please sign in again.")
            default: self.error = tr("Einträge konnten nicht geladen werden. Bitte erneut versuchen.", "Could not load entries. Please try again.")
            }
        }
        loading = false
    }
}
