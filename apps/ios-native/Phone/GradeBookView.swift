import SwiftUI
import Charts

private func gradeText(_ value: Double, language: String) -> String {
    value.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: language == "en" ? "en_GB" : "de_AT")))
}

private func gradeNumber(_ text: String, bounds: ClosedRange<Double>) -> Double? {
    let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
    guard let value = Double(normalized), value.isFinite, bounds.contains(value) else { return nil }
    return value
}

/// Abgerundetes Schnitt- oder Noten-Badge in klaren Farben (die Rollen des Looks, kein Lila).
struct GradeBadge: View {
    let value: Double
    let language: String
    var large = false

    var body: some View {
        let color = Theme.gradeColor(value)
        Text(gradeText(value, language: language))
            .font(Theme.font(size: large ? 24 : 16, .bold).monospacedDigit())
            .foregroundStyle(color)
            .padding(.horizontal, large ? 16 : 12)
            .padding(.vertical, large ? 8 : 5)
            .background(Theme.control.fill(Theme.nested))
            .overlay(Theme.control.strokeBorder(color.opacity(0.35), lineWidth: 1))
    }
}

struct GradeBookView: View {
    let server: String
    let school: String
    let username: String
    let language: String
    let profileRevision: Int
    var lessons: [SchoolLesson] = []
    var subjectNames: [String: String] = [:]
    var hideNavBar = true
    let profileChanged: () -> Void
    private let store = GradeBookStore()
    @State private var book = GradeBook()
    @State private var ready = false
    @State private var failed = false
    @State private var editing: GradeEntry?
    @State private var scale: ScaleTarget?
    @State private var targetSubject = ""
    @State private var targetCategory = GradeCategory.test
    @State private var tab = 0


    private struct ScaleTarget: Identifiable {
        let subject: String?
        var id: String { subject ?? ":default" }
    }

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    private func number(_ value: Double) -> String { gradeText(value, language: language) }
    private var subjects: [String] { Array(Set(book.entries.map(\.subject))).sorted() }
    private var averages: [Double] { subjects.compactMap { book.average(subject: $0) } }
    private var overallAverage: Double? { averages.isEmpty ? nil : averages.reduce(0, +) / Double(averages.count) }
    private var gradedCount: Int { book.entries.filter { $0.status != "skipped" && book.result($0) != nil }.count }
    private var target: Int { book.targetGrades[targetSubject] ?? 2 }

    private func displayName(for subject: String) -> String {
        if let long = subjectNames[subject], !long.isEmpty { return long }
        if let fromEntry = book.entries.first(where: { $0.subject == subject && !$0.subjectLongName.isEmpty })?.subjectLongName {
            return fromEntry
        }
        return subject
    }

    private var subtitleText: String {
        if let overall = overallAverage {
            return tr("Gesamtschnitt \(number(overall)) · \(gradedCount) Noten", "Overall average \(number(overall)) · \(gradedCount) grades")
        }
        return tr("\(gradedCount) Noten", "\(gradedCount) grades")
    }

    private func categoryBreakdown(for subject: String) -> [(GradeCategory, Double)] {
        GradeCategory.allCases.compactMap { category in
            let values = book.entries.filter { $0.subject == subject && $0.category == category && $0.status != "skipped" }
                .compactMap(book.result)
            guard !values.isEmpty else { return nil }
            return (category, values.reduce(0, +) / Double(values.count))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: tr("Noten", "Grades"), subtitle: subtitleText) {
                IconButton(symbol: "slider.horizontal.3", label: tr("Standardwerte", "Defaults"), color: Theme.onHeader) {
                    scale = ScaleTarget(subject: nil)
                }
            }
            page
        }
        .canvasBackground(margin: true)
        .toolbar(hideNavBar ? .hidden : .automatic, for: .navigationBar)
        .navigationTitle(tr("Noten", "Grades"))
        .task(id: "\(server)|\(school)|\(username)") { load() }
        .onChange(of: profileRevision) { _, _ in load() }
        .sheet(item: $editing) { entry in editor(entry) }
        .sheet(item: $scale) { scope in scaleEditor(scope) }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if failed {
                    Text(tr("Das Notenbuch konnte nicht gelesen oder gespeichert werden.", "The gradebook could not be loaded or saved."))
                        .font(Theme.font(.subheadline)).foregroundStyle(Theme.cancelled).schulpultCard()
                    if !ready {
                        Button(tr("Erneut versuchen", "Try again"), action: load)
                            .font(Theme.font(.subheadline, .semibold)).foregroundStyle(Theme.accent)
                    }
                }

                if ready {
                    tabBar
                    switch tab {
                    case 0: overviewContent
                    case 1: entriesContent
                    default: statsContent
                    }
                } else if !failed {
                    PlaceholderRows(language: language)
                }
            }
            .padding(Theme.insets())
            .padding(.top, 16)
            .padding(.bottom, 92)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .overlay(alignment: .bottomTrailing) {
            if ready {
                Button { Haptics.tap(); editing = GradeEntry() } label: {
                    Label(tr("Note eintragen", "Add grade"), systemImage: "plus")
                        .font(Theme.font(.subheadline, .bold))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 18).padding(.vertical, 14)
                        .background(Theme.control.fill(Theme.accent))
                }
                .buttonStyle(.plain)
                .padding(.trailing, 20).padding(.bottom, 16)
                .accessibilityLabel(tr("Note eintragen", "Add grade"))
            }
        }
    }

    private func editor(_ entry: GradeEntry) -> some View {
        GradeEntryEditor(entry: entry, language: language) { updated in
            var next = book
            if let index = next.entries.firstIndex(where: { $0.id == updated.id }) {
                next.entries[index] = updated
            } else {
                next.entries.append(updated)
            }
            return save(next)
        }
    }

    private func scaleEditor(_ scope: ScaleTarget) -> some View {
        GradeScaleEditor(subject: scope.subject, key: book.key(for: scope.subject ?? ""),
                         weights: scope.subject.flatMap { book.subjectWeights[$0] } ?? book.defaultWeights, language: language) { key, weights in
            var next = book
            if let subject = scope.subject {
                next.subjectGradeKeys[subject] = key
                next.subjectWeights[subject] = weights
            } else {
                next.gradeKey = key
                next.defaultWeights = weights
            }
            return save(next)
        }
    }

    private var tabBar: some View {
        let titles = [tr("Übersicht", "Overview"), tr("Einträge", "Entries"), tr("Statistik", "Stats")]
        return HStack(spacing: 8) {
            ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                let selected = tab == index
                Button { Haptics.tap(); tab = index } label: {
                    Text(title).lineLimit(1).minimumScaleFactor(0.7).choice(selected)
                }.buttonStyle(.plain)
            }
            Spacer()
        }
    }

    @ViewBuilder private var overviewContent: some View {
        questionsCard
        if subjects.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "graduationcap").font(.system(size: 36)).foregroundStyle(Theme.textSecondary)
                Text(tr("Noch keine Noten vorhanden.", "No grades yet.")).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
                Text(tr("Tippe auf „Note eintragen“, um deine erste Note hinzuzufügen.", "Tap “Add grade” to record your first grade."))
                    .font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
                Button { Haptics.tap(); editing = GradeEntry() } label: {
                    Label(tr("Note eintragen", "Add grade"), systemImage: "plus")
                        .font(Theme.font(.subheadline, .semibold)).foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 18).frame(minHeight: 44)
                        .background(Theme.control.fill(Theme.accent))
                }.buttonStyle(.plain)
            }.frame(maxWidth: .infinity).padding(.vertical, 24).schulpultCard()
        } else {
            VStack(spacing: 12) {
                ForEach(subjects, id: \.self) { subject in
                    let avg = book.average(subject: subject)
                    let count = book.entries.filter { $0.subject == subject && $0.status != "skipped" }.count
                    let breakdown = categoryBreakdown(for: subject)
                    let gradeColor = avg.map(Theme.gradeColor) ?? Theme.textSecondary
                    NavigationLink {
                        SubjectGradesDetailView(
                            subject: subject,
                            longName: displayName(for: subject),
                            language: language,
                            book: book,
                            onEditEntry: { editing = $0 },
                            onAddEntry: {
                                var draft = GradeEntry()
                                draft.subject = subject
                                editing = draft
                            },
                            onDeleteEntry: { id in _ = save(book.removing(ids: [id])) },
                            onEditScale: { scale = ScaleTarget(subject: subject) },
                            onUpdateTarget: { value in
                                var next = book
                                next.targetGrades[subject] = value
                                _ = save(next)
                            }
                        )
                    } label: {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 14) {
                                // Links: quadratisch-gerundete, farbig hinterlegte Schnitt-Kachel (wie de-4-grades.png)
                                Text(avg.map { number($0) } ?? "–")
                                    .font(Theme.font(size: 17, .bold).monospacedDigit())
                                    .foregroundStyle(avg == nil ? Theme.textSecondary : gradeColor)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                                    .frame(width: 58, height: 58)
                                    .background(Theme.control.fill(Theme.nested))
                                    .overlay(Theme.control.strokeBorder(avg == nil ? Theme.border : gradeColor.opacity(0.55), lineWidth: 1.2))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(displayName(for: subject)).font(Theme.font(.headline, .bold)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                    Text("\(subject) · " + tr(count == 1 ? "1 Note" : "\(count) Noten", count == 1 ? "1 grade" : "\(count) grades"))
                                        .font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary).lineLimit(1)
                                }
                                Spacer(minLength: 6)
                                if let avg {
                                    VStack(alignment: .trailing, spacing: 0) {
                                        Text("\(min(5, max(1, Int(avg.rounded()))))")
                                            .font(Theme.font(size: 26, .bold).monospacedDigit())
                                            .foregroundStyle(Theme.textPrimary)
                                        Text(tr("Note", "Grade")).font(Theme.font(.caption2)).foregroundStyle(Theme.textSecondary)
                                    }
                                } else {
                                    Text(tr("Offen", "Open")).font(Theme.font(.caption, .semibold)).foregroundStyle(Theme.textSecondary)
                                        .padding(.horizontal, 10).padding(.vertical, 4)
                                        .background(Theme.control.fill(Theme.nested))
                                }
                            }
                            if !breakdown.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(breakdown, id: \.0) { category, mean in
                                            let pillColor = Theme.gradeColor(mean)
                                            let rounded = min(5, max(1, Int(mean.rounded())))
                                            HStack(spacing: 6) {
                                                Circle().fill(pillColor).frame(width: 8, height: 8)
                                                Text("\(category.label(language)) \(rounded)")
                                                    .font(Theme.font(.caption, .medium))
                                                    .foregroundStyle(Theme.textPrimary)
                                            }
                                            .padding(.horizontal, 10).padding(.vertical, 5)
                                            .background(Theme.control.fill(Theme.nested))
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .schulpultCard(padding: 16)
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }
        Button { scale = ScaleTarget(subject: nil) } label: {
            HStack(spacing: 12) {
                IconTile(symbol: "slider.horizontal.3", color: Theme.textSecondary)
                Text(tr("Notenschlüssel und Gewichtung", "Grade scale and weights")).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
                Spacer()
                Image(systemName: "chevron.right").font(Theme.font(.footnote, .semibold)).foregroundStyle(Theme.textSecondary)
            }.frame(maxWidth: .infinity).schulpultCard(padding: 14)
        }.buttonStyle(.plain)
    }

    @ViewBuilder private var questionsCard: some View {
        let open = book.prompts(lessons: lessons, now: .now)
        if !open.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    IconTile(symbol: "questionmark.bubble", color: Theme.accent)
                    Text(tr("Offene Fragen", "Open questions")).font(Theme.font(.title3, .bold)).foregroundStyle(Theme.textPrimary)
                }
                ForEach(open) { prompt in
                    let name = [prompt.entry.subject, prompt.entry.title].filter { !$0.isEmpty }.joined(separator: " ")
                    VStack(alignment: .leading, spacing: 8) {
                        Text(prompt.kind == .estimate
                             ? tr("Wie ist \(name) gelaufen?", "How did \(name) go?")
                             : tr("Hast du das Ergebnis von \(name) schon?", "Do you have the result of \(name) yet?"))
                            .font(Theme.font(.subheadline, .semibold)).foregroundStyle(Theme.textPrimary)
                        HStack(spacing: 8) {
                            Button(tr("Eintragen", "Enter")) { editing = prompt.entry }
                                .font(Theme.font(.caption, .semibold)).foregroundStyle(Theme.onAccent)
                                .padding(.horizontal, 12).frame(minHeight: 44)
                                .background(Theme.control.fill(Theme.accent))
                            if prompt.kind == .result {
                                Button(tr("Noch nicht zurück", "Not returned yet")) { update(prompt.entry) { $0.lastResultPromptDate = Self.dayNumber() } }
                                    .font(Theme.font(.caption, .semibold)).foregroundStyle(Theme.textPrimary)
                                    .padding(.horizontal, 12).frame(minHeight: 44)
                                    .background(Theme.control.fill(Theme.nested))
                            }
                            Button(tr("Überspringen", "Skip")) { update(prompt.entry) { $0.status = "skipped" } }
                                .font(Theme.font(.caption, .semibold)).foregroundStyle(Theme.cancelled).frame(minHeight: 44)
                        }.buttonStyle(.plain)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.control.fill(Theme.nested))
                }
            }
            .schulpultCard()
        }
    }

    @ViewBuilder private var entriesContent: some View {
        let sorted = book.entries.sorted {
            (PlannerDates.date($0.date) ?? .distantPast) > (PlannerDates.date($1.date) ?? .distantPast)
        }
        if sorted.isEmpty {
            Text(tr("Noch keine Einträge vorhanden.", "No entries yet.")).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity).schulpultCard()
        } else {
            VStack(spacing: 10) {
                ForEach(sorted) { entry in
                    gradeEntryCard(entry, book: book, language: language, onTap: { editing = entry }) {
                        _ = save(book.removing(ids: [entry.id]))
                    }
                }
            }
        }
    }

    @ViewBuilder private var statsContent: some View {
        let points = book.trend()
        if points.count >= 2 {
            VStack(alignment: .leading, spacing: 10) {
                Text(tr("Notenverlauf", "Grade trend")).font(Theme.font(.title3, .bold)).foregroundStyle(Theme.textPrimary)
                GradeTrendChart(points: points, language: language)
            }.schulpultCard()
        }
        if !subjects.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text(tr("Zielnotenrechner", "Target grade calculator")).font(Theme.font(.title3, .bold)).foregroundStyle(Theme.textPrimary)
                HStack {
                    Text(tr("Fach", "Subject")).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Picker(tr("Fach", "Subject"), selection: $targetSubject) {
                        ForEach(subjects, id: \.self) { Text($0).tag($0) }
                    }.labelsHidden()
                }
                HStack {
                    Text(tr("Kategorie", "Category")).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Picker(tr("Kategorie", "Category"), selection: $targetCategory) {
                        ForEach(GradeCategory.allCases) { Text($0.label(language)).tag($0) }
                    }.labelsHidden()
                }
                HStack {
                    Text(tr("Zielnote", "Target grade")).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Picker(tr("Zielnote", "Target grade"), selection: Binding(get: { target }, set: updateTarget)) {
                        ForEach(1...5, id: \.self) { Text(String($0)).tag($0) }
                    }.pickerStyle(.segmented).frame(maxWidth: 200)
                }
                if let requirement = book.requiredGrade(subject: targetSubject, target: target, category: targetCategory) {
                    if requirement.alreadySafe {
                        Text(tr("Die Zielnote ist auch mit einer 5 erreichbar.", "The target is reachable even with a 5."))
                            .font(Theme.font(.subheadline, .semibold)).foregroundStyle(Theme.success)
                    } else {
                        HStack {
                            Text(tr("Höchstens diese Note", "Worst acceptable grade")).foregroundStyle(Theme.textSecondary)
                            Spacer()
                            GradeBadge(value: requirement.grade, language: language)
                        }
                        HStack {
                            Text(tr("Mindestens Prozent", "Minimum percentage")).foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Text(number(requirement.percent) + " %").font(Theme.font(.headline, .semibold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                        }
                    }
                } else {
                    Text(tr("Die Zielnote ist mit der nächsten Note allein nicht erreichbar.", "The next grade alone cannot reach this target."))
                        .font(Theme.font(.subheadline)).foregroundStyle(Theme.cancelled)
                }
            }.schulpultCard()
        }
        let differences = book.entries.compactMap { entry -> Double? in
            guard entry.status != "skipped", let estimate = book.estimate(entry), let result = book.result(entry) else { return nil }
            return abs(estimate - result)
        }
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Statistik", "Statistics")).font(Theme.font(.title3, .bold)).foregroundStyle(Theme.textPrimary)
            ForEach(GradeCategory.allCases) { category in
                let values = book.entries.filter { $0.category == category && $0.status != "skipped" }.compactMap(book.result)
                if !values.isEmpty {
                    let mean = values.reduce(0, +) / Double(values.count)
                    HStack {
                        Text(category.label(language)).foregroundStyle(Theme.textPrimary)
                        Spacer()
                        GradeBadge(value: mean, language: language)
                    }
                }
            }
            if !differences.isEmpty {
                Divider().overlay(Theme.border)
                HStack {
                    Text(tr("Trefferquote bei Einschätzungen", "Estimate hit rate")).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text(number(100 * Double(differences.filter { $0 <= 0.5 }.count) / Double(differences.count)) + " %")
                        .font(Theme.font(.headline, .semibold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                }
                HStack {
                    Text(tr("Mittlere Abweichung", "Mean absolute error")).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text(number(differences.reduce(0, +) / Double(differences.count)))
                        .font(Theme.font(.headline, .semibold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                }
            }
            if averages.isEmpty {
                Text(tr("Ergebnisse werden hier ausgewertet.", "Results will appear here.")).foregroundStyle(Theme.textSecondary)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard()

        if !book.entries.isEmpty, let file = csvFile() {
            ShareLink(item: file) {
                Label(tr("Noten als CSV exportieren", "Export grades as CSV"), systemImage: "tablecells")
                    .font(Theme.font(.headline, .semibold)).frame(maxWidth: .infinity)
                    .foregroundStyle(Theme.accent)
                    .schulpultCard(padding: 14)
            }
        }
    }

    private static func dayNumber() -> Int {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }

    private func update(_ entry: GradeEntry, _ change: (inout GradeEntry) -> Void) {
        var next = book
        guard let index = next.entries.firstIndex(where: { $0.id == entry.id }) else { return }
        change(&next.entries[index])
        _ = save(next)
    }

    private func csvFile() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("units-noten.csv")
        do { try Data(book.csv(language: language).utf8).write(to: url, options: .atomic); return url } catch { return nil }
    }

    private func updateTarget(_ value: Int) {
        guard !targetSubject.isEmpty else { return }
        var next = book
        next.targetGrades[targetSubject] = value
        _ = save(next)
    }

    private func load() {
        ready = false
        do {
            book = try store.load(server: server, school: school, username: username)
            if !subjects.contains(targetSubject) { targetSubject = subjects.first ?? "" }
            ready = true
            failed = false
        } catch { failed = true }
    }

    private func save(_ newBook: GradeBook) -> Bool {
        do {
            try store.save(newBook, server: server, school: school, username: username)
            book = newBook
            if !subjects.contains(targetSubject) { targetSubject = subjects.first ?? "" }
            failed = false
            profileChanged()
            return true
        } catch {
            failed = true
            return false
        }
    }
}

private func gradeEntryCard(_ entry: GradeEntry, book: GradeBook, language: String, onTap: @escaping () -> Void, onDelete: @escaping () -> Void) -> some View {
    let stripe = Theme.paint.subject(entry.subject).fill
    let result = book.result(entry)
    let estimate = book.estimate(entry)
    return Button(action: onTap) {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2).fill(stripe).frame(width: 8, height: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title.isEmpty ? entry.subject : entry.title).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                Text([entry.subject, entry.category.label(language)].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                if let date = PlannerDates.date(entry.date) {
                    Text(date, style: .date).font(Theme.font(.caption2)).foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                if let result {
                    GradeBadge(value: result, language: language)
                }
                if let estimate {
                    Text((language == "en" ? "Est." : "Schätz.") + " " + gradeText(estimate, language: language))
                        .font(Theme.font(.caption2).monospacedDigit()).foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .schulpultCard(padding: 14)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .contextMenu {
        Button(role: .destructive, action: onDelete) {
            Label(language == "en" ? "Delete" : "Löschen", systemImage: "trash")
        }
    }
}

private struct GradeTrendChart: View {
    let points: [GradeTrendPoint]
    let language: String

    var body: some View {
        Chart(points) { point in
            LineMark(x: .value("Date", point.date), y: .value("Grade", 6 - point.grade))
                .foregroundStyle(Theme.accent)
                .interpolationMethod(.catmullRom)
            PointMark(x: .value("Date", point.date), y: .value("Grade", 6 - point.grade))
                .foregroundStyle(Theme.homework)
        }
        .chartYScale(domain: 0.6...5.4)
        .chartYAxis {
            AxisMarks(values: [1, 2, 3, 4, 5]) { value in
                AxisGridLine()
                AxisValueLabel { if let v = value.as(Double.self) { Text(String(Int(6 - v))) } }
            }
        }
        .frame(height: 190)
        .accessibilityLabel(language == "en" ? "Grade trend, grade 1 at the top" : "Notenverlauf, Note 1 oben")
        .accessibilityValue(points.map { gradeText($0.grade, language: language) }.joined(separator: ", "))
    }
}

/// Detailansicht eines Fachs mit Schnitt-Badge, Notenverlauf-Diagramm, Zielnotenrechner und Einträgen.
private struct SubjectGradesDetailView: View {
    let subject: String
    let longName: String
    let language: String
    let book: GradeBook
    let onEditEntry: (GradeEntry) -> Void
    let onAddEntry: () -> Void
    let onDeleteEntry: (String) -> Void
    let onEditScale: () -> Void
    let onUpdateTarget: (Int) -> Void
    @State private var targetCategory = GradeCategory.test

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    private var entries: [GradeEntry] {
        book.entries.filter { $0.subject == subject }.sorted {
            (PlannerDates.date($0.date) ?? .distantPast) > (PlannerDates.date($1.date) ?? .distantPast)
        }
    }
    private var points: [GradeTrendPoint] { book.trend().filter { $0.subject == subject } }
    private var average: Double? { book.average(subject: subject) }
    private var target: Int { book.targetGrades[subject] ?? 2 }

    var body: some View {
        let stripe = Theme.paint.subject(subject).fill
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    RoundedRectangle(cornerRadius: 3).fill(stripe).frame(width: 8, height: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(longName).font(Theme.font(.title2, .bold)).foregroundStyle(Theme.textPrimary)
                        Text(subject + " · " + tr("\(entries.count) Einträge", "\(entries.count) entries"))
                            .font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    if let average { GradeBadge(value: average, language: language, large: true) }
                }.frame(maxWidth: .infinity).schulpultCard()

                if points.count >= 2 {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(tr("Notenverlauf", "Grade trend")).font(Theme.font(.title3, .bold)).foregroundStyle(Theme.textPrimary)
                        GradeTrendChart(points: points, language: language)
                    }.schulpultCard()
                } else {
                    HStack(spacing: 10) {
                        Image(systemName: "chart.xyaxis.line").foregroundStyle(Theme.textSecondary)
                        Text(tr("Ab 2 bewerteten Einträgen erscheint hier das Verlaufsdiagramm.", "A trend chart appears here once there are 2 graded entries."))
                            .font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                    }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard(padding: 12)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text(tr("Zielnote", "Target grade")).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
                    Picker(tr("Zielnote", "Target grade"), selection: Binding(get: { target }, set: onUpdateTarget)) {
                        ForEach(1...5, id: \.self) { Text(String($0)).tag($0) }
                    }.pickerStyle(.segmented)
                    Picker(tr("Kategorie", "Category"), selection: $targetCategory) {
                        ForEach(GradeCategory.allCases) { Text($0.label(language)).tag($0) }
                    }
                    if let req = book.requiredGrade(subject: subject, target: target, category: targetCategory) {
                        Text(req.alreadySafe
                             ? tr("Auch mit einer 5 erreichbar.", "Reachable even with a 5.")
                             : tr("Mindestens \(gradeText(req.grade, language: language)) (\(gradeText(req.percent, language: language)) %)",
                                  "At least \(gradeText(req.grade, language: language)) (\(gradeText(req.percent, language: language)) %)"))
                            .font(Theme.font(.subheadline, .semibold))
                            .foregroundStyle(req.alreadySafe ? Theme.success : Theme.textPrimary)
                    } else {
                        Text(tr("Mit der nächsten Note allein nicht erreichbar.", "Not reachable with the next grade alone."))
                            .font(Theme.font(.subheadline)).foregroundStyle(Theme.cancelled)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard()

                HStack {
                    Text(tr("Noten", "Grades")).font(Theme.font(.title3, .bold)).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Button(action: onAddEntry) {
                        Label(tr("Hinzufügen", "Add"), systemImage: "plus").font(Theme.font(.subheadline, .semibold)).foregroundStyle(Theme.accent)
                    }
                }
                if entries.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "graduationcap").font(Theme.font(.title)).foregroundStyle(Theme.textSecondary)
                        Text(tr("Keine Noten in diesem Fach.", "No grades in this subject."))
                            .font(Theme.font(.subheadline, .semibold)).foregroundStyle(Theme.textPrimary)
                        Button(tr("Note hinzufügen", "Add grade"), action: onAddEntry)
                            .font(Theme.font(.subheadline, .semibold)).foregroundStyle(Theme.accent)
                    }.frame(maxWidth: .infinity).padding(.vertical, 20).schulpultCard()
                } else {
                    ForEach(entries) { entry in
                        gradeEntryCard(entry, book: book, language: language, onTap: { onEditEntry(entry) }) {
                            onDeleteEntry(entry.id)
                        }
                    }
                }
            }
            .padding(Theme.pageInsets)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .canvasBackground(margin: true)
        .navigationTitle(subject)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onEditScale) { Image(systemName: "slider.horizontal.3") }
                    .accessibilityLabel(tr("Notenschlüssel und Gewichtung", "Grade scale and weights"))
            }
        }
    }
}

private struct GradeEntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var entry: GradeEntry
    @State private var date: Date
    @State private var values: [String]
    @State private var failed = false
    let language: String
    let onSave: (GradeEntry) -> Bool

    init(entry: GradeEntry, language: String, onSave: @escaping (GradeEntry) -> Bool) {
        _entry = State(initialValue: entry)
        _date = State(initialValue: PlannerDates.date(entry.date) ?? .now)
        _values = State(initialValue: [entry.actualGrade, entry.actualPercent, entry.estimateGrade, entry.estimatePercent].map { $0.map { gradeText($0, language: language) } ?? "" })
        self.language = language
        self.onSave = onSave
    }

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    private var parsed: [Double?] { values.enumerated().map { gradeNumber($0.element, bounds: $0.offset.isMultiple(of: 2) ? 1...5 : 0...100) } }
    private var valid: Bool {
        !entry.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && zip(values, parsed).allSatisfy { $0.0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || $0.1 != nil }
            && parsed.contains { $0 != nil }
    }

    var body: some View {
        NavigationStack {
            LookForm {
                Section {
                    TextField(tr("Fach", "Subject"), text: $entry.subject).textInputAutocapitalization(.characters)
                    TextField(tr("Titel", "Title"), text: $entry.title)
                    DatePicker(tr("Datum", "Date"), selection: $date, displayedComponents: .date)
                    Picker(tr("Kategorie", "Category"), selection: $entry.category) {
                        ForEach(GradeCategory.allCases) { Text($0.label(language)).tag($0) }
                    }
                }
                Section(tr("Ergebnis", "Result")) {
                    TextField(tr("Note (1–5)", "Grade (1–5)"), text: $values[0]).keyboardType(.decimalPad)
                    TextField(tr("Prozent (0–100)", "Percentage (0–100)"), text: $values[1]).keyboardType(.decimalPad)
                }
                Section(tr("Einschätzung", "Estimate")) {
                    TextField(tr("Note (1–5)", "Grade (1–5)"), text: $values[2]).keyboardType(.decimalPad)
                    TextField(tr("Prozent (0–100)", "Percentage (0–100)"), text: $values[3]).keyboardType(.decimalPad)
                }
                TextField(tr("Notiz", "Note"), text: $entry.note, axis: .vertical)
                if failed { Text(tr("Die Note konnte nicht gespeichert werden.", "Could not save the grade.")).foregroundStyle(Theme.cancelled) }
            }
            .navigationTitle(tr("Note bearbeiten", "Edit grade"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Abbrechen", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(tr("Speichern", "Save"), action: save).disabled(!valid) }
            }
        }
    }

    private func save() {
        guard valid else { return }
        let values = parsed
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        entry.subject = entry.subject.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        entry.title = entry.title.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.date = formatter.string(from: date)
        entry.actualGrade = values[0]
        entry.actualPercent = values[1]
        entry.estimateGrade = values[2]
        entry.estimatePercent = values[3]
        entry.status = entry.actualGrade != nil || entry.actualPercent != nil ? "done" : "awaitingResult"
        if onSave(entry) { dismiss() } else { failed = true }
    }
}

private struct GradeScaleEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var key: [String]
    @State private var weights: [String: String]
    @State private var failed = false
    let subject: String?
    let language: String
    let onSave: ([Double], [String: Double]) -> Bool

    init(subject: String?, key: [Double], weights: [String: Double], language: String, onSave: @escaping ([Double], [String: Double]) -> Bool) {
        self.subject = subject
        self.language = language
        self.onSave = onSave
        _key = State(initialValue: key.map { gradeText($0, language: language) })
        let allWeights = GradeBook.weights.merging(weights) { _, selected in selected }
        _weights = State(initialValue: allWeights.mapValues { gradeText($0, language: language) })
    }

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    private var thresholds: [Double] { key.compactMap { gradeNumber($0, bounds: 0...100) } }
    private var valid: Bool {
        thresholds.count == 4 && zip(thresholds, thresholds.dropFirst()).allSatisfy { $0.0 > $0.1 }
            && GradeCategory.allCases.allSatisfy { gradeNumber(weights[$0.rawValue] ?? "", bounds: 0...100) != nil }
    }

    var body: some View {
        NavigationStack {
            LookForm {
                Section(tr("Mindestprozent je Note", "Minimum percentage for each grade")) {
                    ForEach(key.indices, id: \.self) { index in
                        TextField(tr("Note \(index + 1)", "Grade \(index + 1)"), text: $key[index]).keyboardType(.decimalPad)
                    }
                    Text(tr("Grenzen müssen von Note 1 bis 4 absteigen.", "Thresholds must descend from grades 1 to 4.")).font(Theme.font(.footnote))
                }
                Section(tr("Kategoriegewichtung", "Category weights")) {
                    ForEach(GradeCategory.allCases) { category in
                        let name = category.rawValue
                        TextField(category.label(language), text: Binding(get: { weights[name] ?? "" }, set: { weights[name] = $0 })).keyboardType(.decimalPad)
                    }
                }
                if failed { Text(tr("Die Einstellungen konnten nicht gespeichert werden.", "Could not save the settings.")).foregroundStyle(Theme.cancelled) }
            }
            .navigationTitle(subject ?? tr("Standardwerte", "Defaults"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Abbrechen", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(tr("Speichern", "Save"), action: save).disabled(!valid) }
            }
        }
    }

    private func save() {
        guard valid else { return }
        if onSave(thresholds, weights.compactMapValues { gradeNumber($0, bounds: 0...100) }) { dismiss() } else { failed = true }
    }
}
