import SwiftUI

private let teal = Color(red: 13 / 255, green: 148 / 255, blue: 136 / 255)

/// „Suche & Räume“ wie der Filter in Flutter: Wochenpläne von Lehrkräften, Klassen, Räumen und Fächern aus den WebUntis-Stammdaten.
struct FilterView: View {
    @Environment(\.dismiss) private var dismiss
    let client: SchoolClient
    let language: String
    var embedded = false
    @State private var kind = EntityKind.teacher
    @State private var query = ""
    @State private var lists: [Int: [UntisEntity]] = [:]
    @State private var loading = false
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        NavigationStack {
            let all = lists[kind.rawValue] ?? []
            let hits = MasterData.search(all, query: query)
            List {
                Section {
                    Picker(tr("Art", "Type"), selection: $kind) {
                        ForEach(EntityKind.allCases, id: \.self) { Text($0.title(language)).tag($0) }
                    }.pickerStyle(.segmented)
                }
                if loading && all.isEmpty { Section { ProgressView() } }
                if !loading && all.isEmpty {
                    Section {
                        Text(tr("Keine Stammdaten verfügbar. Die Schule gibt sie evtl. nicht frei oder du bist offline.", "No master data available. Your school may not share it, or you are offline.")).foregroundStyle(.secondary)
                    }
                } else if hits.isEmpty && !all.isEmpty {
                    Section { Text(tr("Keine Treffer.", "No results.")).foregroundStyle(.secondary) }
                }
                Section {
                    ForEach(hits) { entity in
                        NavigationLink {
                            EntityPlanView(client: client, language: language, entity: entity, kind: kind)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(entity.title)
                                if !entity.longName.isEmpty { Text(entity.name).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: tr("Name oder Kürzel suchen", "Search name or code"))
            .navigationTitle(tr("Suche & Räume", "Search & rooms"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { if !embedded { ToolbarItem(placement: .cancellationAction) { Button(tr("Schließen", "Close")) { dismiss() } } } }
            .task(id: kind) {
                guard lists[kind.rawValue] == nil else { return }
                loading = true
                let list = await client.untisEntities(kind)
                loading = false
                // Leere Antwort nicht merken, damit ein erneutes Öffnen es noch einmal versucht.
                if !list.isEmpty { lists[kind.rawValue] = list }
            }
        }
    }
}

/// Wochenplan einer Stammdaten-Einheit (nur Anzeige).
private struct EntityPlanView: View {
    let client: SchoolClient
    let language: String
    let entity: UntisEntity
    let kind: EntityKind
    @State private var week = EntityPlanView.monday(Date())
    @State private var lessons: [SchoolLesson] = []
    @State private var loading = false
    @State private var failure: String?
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        List {
            Section {
                HStack {
                    Button { move(-1) } label: { Image(systemName: "chevron.left") }.accessibilityLabel(tr("Vorherige Woche", "Previous week"))
                    Spacer()
                    Text(weekLabel).font(.headline)
                    Spacer()
                    Button { move(1) } label: { Image(systemName: "chevron.right") }.accessibilityLabel(tr("Nächste Woche", "Next week"))
                }.buttonStyle(.plain).disabled(loading)
            }
            if loading { Section { ProgressView(tr("Wird geladen …", "Loading…")) } }
            if let failure { Section { Text(failure).foregroundStyle(.red) } }
            if !loading && failure == nil && lessons.isEmpty {
                Section { Text(tr("Keine Stunden in dieser Woche.", "No lessons this week.")).foregroundStyle(.secondary) }
            }
            ForEach(Array(Set(lessons.map(\.date))).sorted(), id: \.self) { date in
                Section(dayLabel(date)) {
                    ForEach(lessons.filter { $0.date == date }, id: \.id) { lesson in
                        HStack(alignment: .top, spacing: 14) {
                            VStack(alignment: .leading) {
                                Text(time(lesson.startTime)).bold()
                                Text(time(lesson.endTime)).foregroundStyle(.secondary)
                            }.font(.subheadline.monospacedDigit()).frame(width: 52, alignment: .leading)
                            RoundedRectangle(cornerRadius: 2).fill(color(lesson.code)).frame(width: 4)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(lesson.subject.isEmpty ? tr("Unterricht", "Lesson") : lesson.subject).font(.headline)
                                // Die angezeigte Einheit selbst entfällt in der Detailzeile.
                                let details = [kind == .room ? "" : lesson.room, kind == .teacher ? "" : lesson.teacher].filter { !$0.isEmpty }.joined(separator: " · ")
                                if !details.isEmpty { Text(details).font(.subheadline).foregroundStyle(.secondary) }
                                if lesson.code == "cancelled" { Text(tr("Entfallen", "Cancelled")).font(.caption).foregroundStyle(color(lesson.code)) }
                                else if lesson.code == "irregular" { Text(tr("Geändert", "Changed")).font(.caption).foregroundStyle(color(lesson.code)) }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(entity.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: week) { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        loading = true; failure = nil
        defer { loading = false }
        do {
            let end = Calendar.current.date(byAdding: .day, value: 6, to: week) ?? week
            lessons = try await client.timetable(from: Self.number(week), through: Self.number(end), element: entity)
        } catch is CancellationError {
        } catch {
            lessons = []
            failure = tr("Der Plan konnte nicht geladen werden. Eventuell gibt die Schule ihn nicht frei.", "The timetable could not be loaded. Your school may not share it.")
        }
    }

    private func move(_ amount: Int) {
        if let next = Calendar.current.date(byAdding: .day, value: amount * 7, to: week) { lessons = []; week = next }
    }
    private var weekLabel: String {
        let end = Calendar.current.date(byAdding: .day, value: 6, to: week) ?? week
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: language == "en" ? "en" : "de"); formatter.dateStyle = .medium
        return "\(formatter.string(from: week)) – \(formatter.string(from: end))"
    }
    private func dayLabel(_ number: Int) -> String {
        var parts = DateComponents(); parts.year = number / 10000; parts.month = number / 100 % 100; parts.day = number % 100
        guard let date = Calendar.current.date(from: parts) else { return String(number) }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: language == "en" ? "en" : "de"); formatter.dateFormat = "EEEE, d. MMMM"
        return formatter.string(from: date)
    }
    private func time(_ value: Int) -> String { String(format: "%02d:%02d", value / 100, value % 100) }
    private func color(_ code: String?) -> Color {
        switch code {
        case "cancelled": return Color(red: 220 / 255, green: 38 / 255, blue: 38 / 255)
        case "irregular": return Color(red: 234 / 255, green: 88 / 255, blue: 12 / 255)
        default: return teal
        }
    }
    private static func number(_ date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return (parts.year ?? 0) * 10000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
    }
    private static func monday(_ date: Date) -> Date {
        var calendar = Calendar.current; calendar.firstWeekday = 2; calendar.minimumDaysInFirstWeek = 4
        return calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }
}
