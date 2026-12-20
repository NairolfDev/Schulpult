import SwiftUI

struct UntisModulesView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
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
    var hideNavBar = false
    @State private var picked: UntisModule = .exams
    private var module: UntisModule { fixed ?? picked }
    @State private var items: [UntisModuleItem] = []
    @State private var absenceEntries: [AbsenceEntry] = []
    @State private var schoolCalendar = SchoolCalendar()
    @State private var error: String?
    @State private var loading = false
    @State private var showAllHomework = false
    private var dark: Bool { colorScheme == .dark }
    private var accent: Color { Theme.accent(key: appearance.accentKey, dark: dark) }
    private var surface: Color { Theme.surface(dark: dark, amoled: appearance.amoled) }
    private var border: Color { Theme.border(dark: dark, amoled: appearance.amoled) }
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    private var visibleItems: [UntisModuleItem] {
        guard module == .homeworks, !showAllHomework else { return items }
        return items.filter { !PlannerLogic.isHomeworkDone(planner, id: $0.rawID, completedInUntis: $0.completed) }
    }

    private var homeworkFilterPill: some View {
        HStack(spacing: 0) {
            filterHalf(tr("Offen", "Open"), selected: !showAllHomework) { showAllHomework = false }
            filterHalf(tr("Alle", "All"), selected: showAllHomework) { showAllHomework = true }
        }
        .background(Capsule().fill(surface))
        .overlay(Capsule().stroke(border, lineWidth: 1))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func filterHalf(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button { Haptics.tap(); action() } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(selected ? accent : Theme.textSecondary)
                .padding(.horizontal, 18).padding(.vertical, 8)
                .background(Capsule().fill(selected ? accent.opacity(dark ? 0.22 : 0.14) : Color.clear))
        }.buttonStyle(.plain)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if fixed == .absences && hideNavBar {
                    ScreenHeader(
                        title: tr("Fehlzeiten", "Absences"),
                        subtitle: tr("Aktuelles Schuljahr", "Current school year")
                    )
                } else if fixed == nil {
                    NavigationLink {
                        UntisMessagesView(client: client, language: language, server: server, schoolName: schoolName, username: username, keepOffline: keepOffline)
                    } label: {
                        HStack(spacing: 12) {
                            IconTile(symbol: "envelope", color: accent)
                            Text(tr("Nachrichten", "Messages")).font(.headline).foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                        }.schulpultCard(padding: 14)
                    }.buttonStyle(.plain)
                    Picker(tr("Bereich", "Section"), selection: $picked) {
                        ForEach(UntisModule.allCases) { Text($0.title(language)).tag($0) }
                    }.pickerStyle(.segmented)
                }
                if module == .homeworks && !items.isEmpty {
                    homeworkFilterPill
                }
                if fixed != .absences && module != .homeworks {
                    Text(tr("Zeitraum: sechs Monate vor bis sechs Monate nach heute", "Period: six months before to six months after today"))
                        .font(.caption).foregroundStyle(Theme.textSecondary)
                }
                if let plannerError {
                    Text(plannerError).font(.footnote).foregroundStyle(Theme.cancelled).schulpultCard(padding: 12)
                }
                if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 32)
                } else if let error {
                    VStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle").font(.title2).foregroundStyle(Theme.substitution)
                        Text(error).font(.subheadline).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
                        Button(tr("Erneut versuchen", "Try again")) { Task { await load() } }
                            .font(.subheadline.weight(.semibold)).foregroundStyle(accent)
                    }.frame(maxWidth: .infinity).padding(.vertical, 20).schulpultCard()
                } else if module == .absences {
                    AbsenceYearView(entries: absenceEntries, school: schoolCalendar, schoolName: schoolName, username: username, language: language,
                                    report: { report in try await client.reportAbsence(report); await load() })
                } else if visibleItems.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: module == .exams ? "doc.text" : "checkmark.circle").font(.largeTitle).foregroundStyle(Theme.textTertiary)
                        Text(module == .homeworks && !items.isEmpty
                             ? tr("Alle Hausübungen erledigt.", "All homework done.")
                             : tr("Keine Einträge im Zeitraum.", "No entries in this period."))
                            .font(.headline).foregroundStyle(Theme.textPrimary)
                    }.frame(maxWidth: .infinity).padding(.vertical, 32).schulpultCard()
                } else {
                    VStack(spacing: 10) {
                        ForEach(visibleItems) { item in
                            let tint = SubjectTint(item.subject.isEmpty ? item.title : item.subject)
                            let itemAccent = module == .exams ? Theme.exam : Theme.homework
                            let done = module == .homeworks && PlannerLogic.isHomeworkDone(planner, id: item.rawID, completedInUntis: item.completed)
                            HStack(alignment: .top, spacing: 14) {
                                if module == .homeworks, item.rawID > 0 {
                                    homeworkCheck(item)
                                } else {
                                    RoundedRectangle(cornerRadius: 2).fill(item.subject.isEmpty ? itemAccent : tint.stripe).frame(width: 4, height: 42)
                                }
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(item.title.isEmpty ? module.title(language) : item.title)
                                        .font(.headline)
                                        .strikethrough(done)
                                        .foregroundStyle(done ? Theme.textTertiary : Theme.textPrimary)
                                    ForEach(Array(item.details.enumerated()), id: \.offset) { _, detail in
                                        Text(detail).font(.subheadline).foregroundStyle(Theme.textSecondary)
                                    }
                                    if item.date > 0 {
                                        Text((module == .homeworks ? tr("fällig ", "due ") : "") + formatted(item.date))
                                            .font(.caption.weight(module == .exams ? .bold : .medium))
                                            .foregroundStyle(module == .exams ? itemAccent : Theme.textSecondary)
                                            .padding(.horizontal, module == .exams ? 8 : 0)
                                            .padding(.vertical, module == .exams ? 3 : 0)
                                            .background(module == .exams ? AnyShapeStyle(itemAccent.opacity(0.14)) : AnyShapeStyle(Color.clear))
                                            .clipShape(Capsule())
                                    }
                                    if module == .exams, item.rawID > 0, item.date > 0 { studyPlanRow(item) }
                                }
                                Spacer(minLength: 0)
                            }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard(padding: 16)
                        }
                    }
                }
            }
            .padding(Theme.pagePadding)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .canvasBackground()
        .toolbar(hideNavBar ? .hidden : .automatic, for: .navigationBar)
        .navigationTitle(fixed.map { $0.title(language) } ?? tr("WebUntis", "WebUntis"))
        .task(id: module) { planner = (try? store.load(server: server, school: schoolName, username: username)) ?? PlannerData(); await load() }
        .refreshable { await load() }
    }
    private func homeworkCheck(_ item: UntisModuleItem) -> some View {
        let done = PlannerLogic.isHomeworkDone(planner, id: item.rawID, completedInUntis: item.completed)
        return Button { Haptics.tap(); savePlanner(PlannerLogic.settingHomework(planner, id: item.rawID, done: !done)) } label: {
            ZStack {
                if done {
                    Circle().fill(Theme.success)
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                } else {
                    Circle().stroke(Theme.homework, lineWidth: 2.2)
                }
            }
            .frame(width: 24, height: 24)
            .padding(.top, 2)
            .contentShape(Circle())
        }
        .buttonStyle(.plain).disabled(item.completed)
        .accessibilityLabel(done ? tr("Als offen markieren", "Mark incomplete") : tr("Als erledigt markieren", "Mark complete"))
    }
    @ViewBuilder private func studyPlanRow(_ item: UntisModuleItem) -> some View {
        if PlannerLogic.hasStudyPlan(planner, examID: item.rawID) {
            Button(tr("Lernplan entfernen", "Remove study plan"), role: .destructive) {
                savePlanner(PlannerLogic.removingStudyPlan(planner, examID: item.rawID))
            }.font(.caption.weight(.semibold)).foregroundStyle(Theme.cancelled).buttonStyle(.plain).padding(.top, 2)
        } else if item.date >= Self.dateNumber(Date()) {
            Button {
                let tasks = PlannerLogic.studyPlan(examID: item.rawID, subject: item.subject.isEmpty ? item.title : item.subject,
                                                   text: item.details.first ?? "", examDate: item.date, today: Date(), language: language)
                if tasks.isEmpty { plannerError = tr("Für einen Lernplan ist die Zeit zu knapp.", "Too little time left for a study plan.") }
                else { var next = planner; next.todos.append(contentsOf: tasks); savePlanner(next) }
            } label: {
                Label(tr("Lernplan erstellen", "Create study plan"), systemImage: "calendar.badge.plus")
                    .font(.caption.weight(.semibold)).foregroundStyle(accent)
            }.buttonStyle(.plain).padding(.top, 2)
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
