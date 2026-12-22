import SwiftUI

/// Sprechstunden der Lehrkräfte einer Klasse, wochenweise. Nur ansehen: Anmeldungen laufen über die Schule.
struct OfficeHoursView: View {
    @Environment(SchoolData.self) private var data
    let language: String
    let lessons: [SchoolLesson]
    @State private var picked: Int?
    @State private var week = SchoolData.monday(Date())
    @State private var query = ""
    @State private var entry = Entry<[OfficeHour]>()

    private struct Request: Equatable {
        let classID: Int?
        let day: Int
    }

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    private var classes: [UntisClass] { data.officeClasses.value ?? [] }
    private var classID: Int? { picked ?? UntisClass.own(classes, lessons: lessons)?.id ?? classes.first?.id }
    private var request: Request { Request(classID: classID, day: SchoolData.number(week)) }

    var body: some View {
        LookList {
            Section {
                Picker(tr("Klasse", "Class"), selection: Binding(get: { classID ?? 0 }, set: { picked = $0 })) {
                    ForEach(classes) { Text($0.name).tag($0.id) }
                }
                weekRow
                TextField(tr("Lehrkraft suchen", "Search teacher"), text: $query)
            }
            Section {
                notice
                let shown = (entry.state == .forbidden ? [] : entry.value ?? []).filter { query.isEmpty || $0.teacher.localizedCaseInsensitiveContains(query) }
                if shown.isEmpty, entry.isKnown { Text(tr("Keine Sprechstunden gefunden.", "No office hours found.")).foregroundStyle(Theme.textSecondary) }
                ForEach(Array(shown.enumerated()), id: \.offset) { _, hour in row(hour) }
            }
        }
        .navigationTitle(tr("Sprechstunden", "Office hours"))
        .task(id: request) { await load(.normal) }
        .task { await data.loadOfficeClasses() }
        .refreshable { await load(.force) }
    }

    private var weekRow: some View {
        HStack {
            Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44).contentShape(Rectangle()) }
                .accessibilityLabel(tr("Vorige Woche", "Previous week"))
            Spacer()
            Text("\(week.formatted(date: .abbreviated, time: .omitted)) – \(SchoolData.adding(6, to: week).formatted(date: .abbreviated, time: .omitted))")
                .font(Theme.font(.subheadline, .semibold)).foregroundStyle(Theme.textPrimary)
            Spacer()
            Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44).contentShape(Rectangle()) }
                .accessibilityLabel(tr("Nächste Woche", "Next week"))
        }.buttonStyle(.borderless)
    }

    @ViewBuilder private var notice: some View {
        if entry.state == .firstLoad { PlaceholderRows(language: language) }
        LoadNotice(state: entry.state, message: untisErrorText(entry.error, language: language), savedAt: entry.savedAt, language: language) {
            Task { await load(.force) }
        }
    }

    private func row(_ hour: OfficeHour) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(hour.teacher).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
            Text([hour.when, hour.end.isEmpty ? hour.start : "\(hour.start)–\(hour.end)", hour.room].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary)
            if let email = hour.email, let url = URL(string: "mailto:\(email)") {
                Link(email, destination: url).font(Theme.font(.subheadline)).buttonStyle(.borderless)
            }
        }
    }

    private func move(_ amount: Int) {
        Haptics.tap()
        week = SchoolData.adding(amount * 7, to: week)
    }

    private func load(_ mode: LoadMode) async {
        let wanted = request, client = data.client
        guard let id = wanted.classID else { return }
        let key = "hours-\(id)-\(wanted.day)"
        let saved = await data.untis([OfficeHour].self, key, policy: .foreign, .saved) { try await client.officeHours(day: wanted.day, classID: id) }
        guard wanted == request, !Task.isCancelled else { return }
        entry = Entry(snapshot: saved.snapshot, loading: true)
        let next = await data.untis([OfficeHour].self, key, policy: .foreign, mode) { try await client.officeHours(day: wanted.day, classID: id) }
        if wanted == request, !Task.isCancelled { entry = next }
    }
}

/// Klassendienste, Befreiungen und Klassenbucheinträge; Bereiche ohne erkannten Inhalt fehlen.
struct ServicesView: View {
    @Environment(SchoolData.self) private var data
    let language: String
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        LookList {
            section(tr("Klassendienste", "Class services"), data.classServices)
            section(tr("Befreiungen", "Exemptions"), data.exemptions)
            section(tr("Klassenbucheinträge", "Register entries"), data.register)
        }
        .navigationTitle(tr("Dienste", "Services"))
        .task { await data.loadServices() }
        .refreshable { await data.loadServices(.force) }
    }

    @ViewBuilder private func section(_ title: String, _ entry: Entry<[SchoolRecord]>) -> some View {
        if !entry.denied, let records = entry.value, !records.isEmpty {
            Section(title) {
                LoadNotice(state: entry.state, message: untisErrorText(entry.error, language: language), savedAt: entry.savedAt, language: language) {
                    Task { await data.loadServices(.force) }
                }
                ForEach(Array(records.enumerated()), id: \.offset) { _, record in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(record.title).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
                        Text(record.from == record.to ? day(record.from) : "\(day(record.from)) – \(day(record.to))")
                            .font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary)
                        if !record.text.isEmpty { Text(record.text).foregroundStyle(Theme.textPrimary) }
                    }
                }
            }
        }
    }

    private func day(_ number: Int) -> String {
        let parts = DateComponents(year: number / 10000, month: number / 100 % 100, day: number % 100)
        return Calendar.current.date(from: parts).map { $0.formatted(date: .abbreviated, time: .omitted) } ?? String(number)
    }
}
