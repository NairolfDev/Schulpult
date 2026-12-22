import SwiftUI

struct UntisModulesView: View {
    @Environment(SchoolData.self) private var data
    let language: String
    var server = ""
    var schoolName = ""
    var username = ""
    var profileChanged: () -> Void = {}
    private let store = PlannerStore()
    @State private var planner = PlannerData()
    @State private var plannerError: String?
    /// Fester Bereich (Aufgaben, Fehlzeiten); ohne Angabe wählt man per Umschalter.
    var fixed: UntisModule? = nil
    var hideNavBar = false
    @State private var picked: UntisModule = .exams
    private var module: UntisModule { fixed ?? picked }
    @State private var showAllHomework = false
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    private var entry: Entry<[UntisModuleItem]> { module == .exams ? data.exams : data.homework }
    private var state: LoadState { module == .absences ? data.absences.state : entry.state }
    private var hasContent: Bool { state == .content || state == .contentStale }
    private var items: [UntisModuleItem] { (entry.value ?? []).sorted { ($0.date, $0.startTime) < ($1.date, $1.startTime) } }

    private var visibleItems: [UntisModuleItem] {
        guard module == .homeworks, !showAllHomework else { return items }
        return items.filter { !PlannerLogic.isHomeworkDone(planner, id: $0.rawID, completedInUntis: $0.completed) }
    }

    private var homeworkFilter: some View {
        HStack(spacing: 8) {
            filterHalf(tr("Offen", "Open"), selected: !showAllHomework) { showAllHomework = false }
            filterHalf(tr("Alle", "All"), selected: showAllHomework) { showAllHomework = true }
        }
    }

    private func filterHalf(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button { Haptics.tap(); action() } label: { Text(title).choice(selected) }
            .buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }

    var body: some View {
        VStack(spacing: 0) {
            if fixed == .absences && hideNavBar {
                ScreenHeader(title: tr("Fehlzeiten", "Absences"), subtitle: tr("Aktuelles Schuljahr", "Current school year"))
            }
            page
        }
        .canvasBackground(margin: true)
        .toolbar(hideNavBar ? .hidden : .automatic, for: .navigationBar)
        .navigationTitle(fixed.map { $0.title(language) } ?? tr("WebUntis", "WebUntis"))
        .task(id: module) { planner = (try? store.load(server: server, school: schoolName, username: username)) ?? PlannerData(); await load() }
        .refreshable { await load(.force) }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if fixed == nil {
                    NavigationLink {
                        UntisMessagesView(language: language)
                    } label: {
                        HStack(spacing: 12) {
                            IconTile(symbol: "envelope", color: Theme.accent)
                            Text(tr("Nachrichten", "Messages")).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right").font(Theme.font(.footnote, .semibold)).foregroundStyle(Theme.textSecondary)
                        }.schulpultCard(padding: 14)
                    }.buttonStyle(.plain)
                    Picker(tr("Bereich", "Section"), selection: $picked) {
                        ForEach(UntisModule.allCases) { Text($0.title(language)).tag($0) }
                    }.pickerStyle(.segmented)
                }
                if module == .homeworks && hasContent && !items.isEmpty {
                    homeworkFilter
                }
                if let plannerError {
                    Text(plannerError).font(Theme.font(.footnote)).foregroundStyle(Theme.cancelled).schulpultCard(padding: 12)
                }
                LoadNotice(state: state, message: untisErrorText(module == .absences ? data.absences.error : entry.error, language: language),
                           savedAt: module == .absences ? data.absences.savedAt : entry.savedAt, language: language) { Task { await load(.force) } }
                if state == .firstLoad { PlaceholderRows(language: language) }
                if hasContent { list }
            }
            .padding(Theme.pageInsets)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private var list: some View {
        if module == .absences {
            AbsenceYearView(entries: data.absences.value ?? [], school: data.school, schoolName: schoolName, username: username, language: language,
                            report: { report in try await data.reportAbsence(report) })
        } else if visibleItems.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: module == .exams ? "doc.text" : "checkmark.circle").font(Theme.font(.largeTitle)).foregroundStyle(Theme.textSecondary)
                Text(module == .homeworks && !items.isEmpty
                     ? tr("Alle Hausübungen erledigt.", "All homework done.")
                     : tr("Keine Einträge im Zeitraum.", "No entries in this period."))
                    .font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
            }.frame(maxWidth: .infinity).padding(.vertical, 32).schulpultCard()
        } else if module == .exams {
            let parts = ExamList.split(items, today: Self.dateNumber(Date()))
            examSection(tr("Kommende", "Upcoming"), parts.upcoming, empty: tr("Keine kommenden Prüfungen.", "No upcoming exams."))
            if !parts.past.isEmpty { examSection(tr("Vergangene", "Past"), parts.past, empty: "") }
        } else {
            VStack(spacing: 10) { ForEach(visibleItems) { itemCard($0) } }
        }
    }

    private func examSection(_ title: String, _ exams: [UntisModuleItem], empty: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(Theme.font(.subheadline, .bold)).foregroundStyle(Theme.textSecondary).padding(.horizontal, 4)
            if exams.isEmpty { Text(empty).font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary).padding(.horizontal, 4) }
            ForEach(exams) { itemCard($0) }
        }
    }

    private func itemCard(_ item: UntisModuleItem) -> some View {
        let itemAccent = module == .exams ? Theme.exam : Theme.homework
        let done = module == .homeworks && PlannerLogic.isHomeworkDone(planner, id: item.rawID, completedInUntis: item.completed)
        return HStack(alignment: .top, spacing: 14) {
            if module == .homeworks, item.rawID > 0 {
                homeworkCheck(item)
            } else {
                RoundedRectangle(cornerRadius: 2).fill(item.subject.isEmpty ? itemAccent : Theme.paint.subject(item.subject).fill).frame(width: 8, height: 42)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(item.title.isEmpty ? module.title(language) : item.title)
                    .font(Theme.font(.headline, .semibold))
                    .strikethrough(done)
                    .foregroundStyle(done ? Theme.textSecondary : Theme.textPrimary)
                ForEach(Array(item.details.enumerated()), id: \.offset) { _, detail in
                    Text(detail).font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary)
                }
                if item.date > 0 { dateLabel(item, accent: itemAccent) }
                if module == .exams, item.rawID > 0, item.date > 0 { studyPlanRow(item) }
            }
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard(padding: 16)
    }

    private func dateLabel(_ item: UntisModuleItem, accent: Color) -> some View {
        let exam = module == .exams
        let countdown = exam ? ExamList.countdown(item.date, today: Self.dateNumber(Date()), language: language) : nil
        return Text((exam ? "" : tr("fällig ", "due ")) + formatted(item.date) + (countdown.map { " · " + $0 } ?? ""))
            .font(Theme.font(.caption, exam ? .bold : .medium))
            .foregroundStyle(exam ? Theme.accent : Theme.textSecondary)
            .padding(.horizontal, exam ? 8 : 0)
            .padding(.vertical, exam ? 3 : 0)
            .background(exam ? Theme.nested : Color.clear)
            .clipShape(Theme.control)
    }

    private func homeworkCheck(_ item: UntisModuleItem) -> some View {
        let done = PlannerLogic.isHomeworkDone(planner, id: item.rawID, completedInUntis: item.completed)
        return Button { Haptics.tap(); savePlanner(PlannerLogic.settingHomework(planner, id: item.rawID, done: !done)) } label: {
            ZStack {
                if done {
                    Circle().fill(Theme.success)
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.canvas)
                } else {
                    Circle().stroke(Theme.homework, lineWidth: 2.2)
                }
            }
            .frame(width: 26, height: 26)
            .frame(width: 44, height: 44).contentShape(Rectangle())
            .padding(.leading, -9).padding(.top, -8).padding(.trailing, -9)
        }
        .buttonStyle(.plain).disabled(item.completed)
        .accessibilityLabel(done ? tr("Als offen markieren", "Mark incomplete") : tr("Als erledigt markieren", "Mark complete"))
    }
    @ViewBuilder private func studyPlanRow(_ item: UntisModuleItem) -> some View {
        if PlannerLogic.hasStudyPlan(planner, examID: item.rawID) {
            Button(tr("Lernplan entfernen", "Remove study plan"), role: .destructive) {
                savePlanner(PlannerLogic.removingStudyPlan(planner, examID: item.rawID))
            }.font(Theme.font(.subheadline, .semibold)).foregroundStyle(Theme.cancelled).buttonStyle(.plain).frame(minHeight: 44)
        } else if item.date >= Self.dateNumber(Date()) {
            Button {
                let tasks = PlannerLogic.studyPlan(examID: item.rawID, subject: item.subject.isEmpty ? item.title : item.subject,
                                                   text: item.details.first ?? "", examDate: item.date, today: Date(), language: language)
                if tasks.isEmpty { plannerError = tr("Für einen Lernplan ist die Zeit zu knapp.", "Too little time left for a study plan.") }
                else { var next = planner; next.todos.append(contentsOf: tasks); savePlanner(next) }
            } label: {
                Label(tr("Lernplan erstellen", "Create study plan"), systemImage: "calendar.badge.plus")
                    .font(Theme.font(.subheadline, .semibold)).foregroundStyle(Theme.accent).frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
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
    private func load(_ mode: LoadMode = .normal) async {
        switch module {
        case .exams: await data.loadExams(mode)
        case .homeworks: await data.loadHomework(mode)
        case .absences: await data.loadAbsences(mode)
        }
    }
}
