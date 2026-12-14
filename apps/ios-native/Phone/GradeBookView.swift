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

struct GradeBookView: View {
    let server: String
    let school: String
    let username: String
    let language: String
    let profileRevision: Int
    var lessons: [SchoolLesson] = []
    let profileChanged: () -> Void
    private let store = GradeBookStore()
    @State private var book = GradeBook()
    @State private var ready = false
    @State private var failed = false
    @State private var editing: GradeEntry?
    @State private var scale: ScaleTarget?
    @State private var targetSubject = ""
    @State private var targetCategory = GradeCategory.test

    private struct ScaleTarget: Identifiable {
        let subject: String?
        var id: String { subject ?? ":default" }
    }

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    private func number(_ value: Double) -> String { gradeText(value, language: language) }
    private var subjects: [String] { Array(Set(book.entries.map(\.subject))).sorted() }
    private var averages: [Double] { subjects.compactMap { book.average(subject: $0) } }
    private var target: Int { book.targetGrades[targetSubject] ?? 2 }

    var body: some View {
        List {
            if failed {
                Section {
                    Text(tr("Das Notenbuch konnte nicht gelesen oder gespeichert werden.", "The gradebook could not be loaded or saved.")).foregroundStyle(.red)
                    if !ready { Button(tr("Erneut versuchen", "Try again"), action: load) }
                }
            }
            if ready {
                questions
                overview
                entries
                if !subjects.isEmpty { calculator }
                statistics
                trendAndExport
                Section(tr("Notenschlüssel und Gewichtung", "Grade scale and weights")) {
                    Button(tr("Standard bearbeiten", "Edit defaults")) { scale = ScaleTarget(subject: nil) }
                    ForEach(subjects, id: \.self) { subject in
                        Button(subject) { scale = ScaleTarget(subject: subject) }
                    }
                }
            }
        }
        .navigationTitle(tr("Notenbuch", "Gradebook"))
        .task(id: "\(server)|\(school)|\(username)") { load() }
        .onChange(of: profileRevision) { _, _ in load() }
        .sheet(item: $editing) { entry in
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
        .sheet(item: $scale) { scope in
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
    }

    @ViewBuilder private var questions: some View {
        let open = book.prompts(lessons: lessons, now: .now)
        if !open.isEmpty {
            Section(tr("Offene Fragen", "Open questions")) {
                ForEach(open) { prompt in
                    let name = [prompt.entry.subject, prompt.entry.title].filter { !$0.isEmpty }.joined(separator: " ")
                    VStack(alignment: .leading, spacing: 6) {
                        Text(prompt.kind == .estimate ? tr("Wie ist \(name) gelaufen?", "How did \(name) go?")
                                                      : tr("Hast du das Ergebnis von \(name) schon?", "Do you have the result of \(name) yet?"))
                        HStack {
                            Button(tr("Eintragen", "Enter")) { editing = prompt.entry }
                            if prompt.kind == .result {
                                Button(tr("Noch nicht zurück", "Not returned yet")) { update(prompt.entry) { $0.lastResultPromptDate = Self.dayNumber() } }
                            }
                            Button(tr("Nicht verfolgen", "Skip"), role: .destructive) { update(prompt.entry) { $0.status = "skipped" } }
                        }.buttonStyle(.borderless).font(.footnote)
                    }
                }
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

    private var overview: some View {
        Section(tr("Übersicht", "Overview")) {
            if !averages.isEmpty { LabeledContent(tr("Gesamtschnitt", "Overall average"), value: number(averages.reduce(0, +) / Double(averages.count))) }
            ForEach(subjects, id: \.self) { subject in
                LabeledContent(subject, value: book.average(subject: subject).map(number) ?? tr("Ohne Ergebnis", "No result"))
            }
            if subjects.isEmpty { Text(tr("Noch keine Noten vorhanden.", "No grades yet.")).foregroundStyle(.secondary) }
        }
    }

    private var entries: some View {
        let sorted = book.entries.sorted {
            (PlannerDates.date($0.date) ?? .distantPast) > (PlannerDates.date($1.date) ?? .distantPast)
        }
        return Section(tr("Einträge", "Entries")) {
            ForEach(sorted) { entry in
                Button { editing = entry } label: { entryRow(entry) }
                    .buttonStyle(.plain)
            }.onDelete { offsets in
                let ids = Set(offsets.map { sorted[$0].id })
                let next = book.removing(ids: ids)
                _ = save(next)
            }
            Button { editing = GradeEntry() } label: { Label(tr("Note hinzufügen", "Add grade"), systemImage: "plus") }
        }
    }

    private func entryRow(_ entry: GradeEntry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.title.isEmpty ? entry.subject : entry.title).font(.headline)
            Text([entry.subject, entry.category.label(language)].joined(separator: " · ")).foregroundStyle(.secondary)
            if let date = PlannerDates.date(entry.date) { Text(date, style: .date).font(.caption) }
            if let result = book.result(entry) { Text(tr("Ergebnis", "Result") + " · " + number(result)) }
            if let estimate = book.estimate(entry) { Text(tr("Einschätzung", "Estimate") + " · " + number(estimate)) }
        }
    }

    private var calculator: some View {
        Section(tr("Zielnotenrechner", "Target grade calculator")) {
            Picker(tr("Fach", "Subject"), selection: $targetSubject) {
                ForEach(subjects, id: \.self) { Text($0).tag($0) }
            }
            Picker(tr("Kategorie der nächsten Note", "Next grade category"), selection: $targetCategory) {
                ForEach(GradeCategory.allCases) { Text($0.label(language)).tag($0) }
            }
            Picker(tr("Zielnote", "Target grade"), selection: Binding(get: { target }, set: updateTarget)) {
                ForEach(1...5, id: \.self) { Text(String($0)).tag($0) }
            }
            if let requirement = book.requiredGrade(subject: targetSubject, target: target, category: targetCategory) {
                if requirement.alreadySafe {
                    Text(tr("Die Zielnote ist auch mit einer 5 erreichbar.", "The target is reachable even with a 5."))
                } else {
                    LabeledContent(tr("Höchstens diese Note", "Worst acceptable grade"), value: number(requirement.grade))
                    LabeledContent(tr("Mindestens dieser Prozentsatz", "Minimum percentage"), value: number(requirement.percent) + " %")
                }
            } else {
                Text(tr("Die Zielnote ist mit der nächsten Note allein nicht erreichbar.", "The next grade alone cannot reach this target."))
            }
        }
    }

    private var statistics: some View {
        let differences = book.entries.compactMap { entry -> Double? in
            guard entry.status != "skipped", let estimate = book.estimate(entry), let result = book.result(entry) else { return nil }
            return abs(estimate - result)
        }
        return Section(tr("Statistik", "Statistics")) {
            ForEach(GradeCategory.allCases) { category in
                let values = book.entries.filter { $0.category == category && $0.status != "skipped" }.compactMap(book.result)
                if !values.isEmpty { LabeledContent(category.label(language), value: number(values.reduce(0, +) / Double(values.count))) }
            }
            if !differences.isEmpty {
                LabeledContent(tr("Trefferquote bei Einschätzungen", "Estimate hit rate"), value: number(100 * Double(differences.filter { $0 <= 0.5 }.count) / Double(differences.count)) + " %")
                LabeledContent(tr("Mittlere Abweichung", "Mean absolute error"), value: number(differences.reduce(0, +) / Double(differences.count)))
            }
            if averages.isEmpty { Text(tr("Ergebnisse werden hier ausgewertet.", "Results will appear here.")).foregroundStyle(.secondary) }
        }
    }

    @ViewBuilder private var trendAndExport: some View {
        let points = book.trend()
        if points.count >= 2 {
            Section(tr("Notenverlauf", "Grade trend")) {
                Chart(points) { point in
                    LineMark(x: .value("Date", point.date), y: .value("Grade", 6 - point.grade)).foregroundStyle(Color(red: 37 / 255, green: 99 / 255, blue: 235 / 255))
                    PointMark(x: .value("Date", point.date), y: .value("Grade", 6 - point.grade)).foregroundStyle(Color(red: 13 / 255, green: 148 / 255, blue: 136 / 255))
                }
                .chartYScale(domain: 0.6...5.4)
                .chartYAxis {
                    AxisMarks(values: [1, 2, 3, 4, 5]) { value in
                        AxisGridLine()
                        AxisValueLabel { if let v = value.as(Double.self) { Text(String(Int(6 - v))) } }
                    }
                }
                .frame(height: 190)
                .accessibilityLabel(tr("Notenverlauf, Note 1 oben", "Grade trend, grade 1 at the top"))
                .accessibilityValue(points.map { gradeText($0.grade, language: language) }.joined(separator: ", "))
            }
        }
        if !book.entries.isEmpty, let file = csvFile() {
            Section {
                ShareLink(item: file) { Label(tr("Noten als CSV exportieren", "Export grades as CSV"), systemImage: "tablecells") }
            }
        }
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
            Form {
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
                if failed { Text(tr("Die Note konnte nicht gespeichert werden.", "Could not save the grade.")).foregroundStyle(.red) }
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
            Form {
                Section(tr("Mindestprozent je Note", "Minimum percentage for each grade")) {
                    ForEach(key.indices, id: \.self) { index in
                        TextField(tr("Note \(index + 1)", "Grade \(index + 1)"), text: $key[index]).keyboardType(.decimalPad)
                    }
                    Text(tr("Grenzen müssen von Note 1 bis 4 absteigen.", "Thresholds must descend from grades 1 to 4.")).font(.footnote)
                }
                Section(tr("Kategoriegewichtung", "Category weights")) {
                    ForEach(GradeCategory.allCases) { category in
                        let name = category.rawValue
                        TextField(category.label(language), text: Binding(get: { weights[name] ?? "" }, set: { weights[name] = $0 })).keyboardType(.decimalPad)
                    }
                }
                if failed { Text(tr("Die Einstellungen konnten nicht gespeichert werden.", "Could not save the settings.")).foregroundStyle(.red) }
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
