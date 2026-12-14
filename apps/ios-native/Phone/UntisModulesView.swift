import SwiftUI

struct UntisModulesView: View {
    let client: SchoolClient
    let language: String
    var schoolName = ""
    var username = ""
    @State private var module: UntisModule = .exams
    @State private var items: [UntisModuleItem] = []
    @State private var absenceEntries: [AbsenceEntry] = []
    @State private var schoolCalendar = SchoolCalendar()
    @State private var error: String?
    @State private var loading = false
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    var body: some View {
        List {
            Picker(tr("Bereich", "Section"), selection: $module) {
                ForEach(UntisModule.allCases) { Text($0.title(language)).tag($0) }
            }.pickerStyle(.segmented)
            Text(module == .absences ? tr("Zeitraum: aktuelles Schuljahr", "Period: current school year") : tr("Zeitraum: sechs Monate vor bis sechs Monate nach heute", "Period: six months before to six months after today"))
                .font(.caption).foregroundStyle(.secondary)
            if loading { ProgressView() }
            else if let error { Text(error).foregroundStyle(.secondary) }
            else if module == .absences { AbsenceYearView(entries: absenceEntries, school: schoolCalendar, schoolName: schoolName, username: username, language: language) }
            else if items.isEmpty { Text(tr("Keine Einträge im Zeitraum.", "No entries in this period.")).foregroundStyle(.secondary) }
            else {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title.isEmpty ? module.title(language) : item.title).font(.headline)
                        if item.date > 0 { Text(formatted(item.date)).font(.subheadline) }
                        ForEach(Array(item.details.enumerated()), id: \.offset) { _, detail in Text(detail).font(.subheadline).foregroundStyle(.secondary) }
                    }
                }
            }
        }
        .navigationTitle(tr("WebUntis", "WebUntis"))
        .task(id: module) { await load() }
        .refreshable { await load() }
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
                let year = AbsenceStats.schoolYear(containing: now, calendar: calendar)
                let rows = try await client.untisAbsences(from: year.lowerBound, through: year.upperBound)
                let calendarData = await client.untisSchoolCalendar()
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
