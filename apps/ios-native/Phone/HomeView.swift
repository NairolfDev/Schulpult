import SwiftUI

/// Startseite mit Startkarten; Reihenfolge und Sichtbarkeit kommen aus `homeCardOrder` und `homeHiddenCards` (Gerätesync).
struct HomeView: View {
    let input: HomeInput
    let client: SchoolClient
    let language: String
    var server = ""
    var schoolName = ""
    var username = ""
    var keepOffline = false
    /// Wechselt zum Reiter, der zur Karte gehört.
    var openTab: (Int) -> Void = { _ in }
    @AppStorage("homeCardOrder") private var orderText = ""
    @AppStorage("homeHiddenCards") private var hiddenText = ""
    @State private var school = SchoolCalendar()
    @State private var messages: [UntisMessage] = []
    @State private var news: [UntisNewsItem] = []
    @State private var newsDay = 0
    private let cache = TimetableCache()
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    private var cards: [HomeCard] {
        HomeCards.visible(order: HomeCards.decode(orderText) ?? [], hidden: HomeCards.hidden(HomeCards.decode(hiddenText)))
    }

    private var shown: [(HomeCard, [String])] {
        var data = input
        data.school = school
        data.messages = messages
        data.news = news
        data.newsDay = newsDay
        let now = Date()
        return cards.map { ($0, HomeContent.lines($0, data, now: now, language: language)) }.filter { !$0.1.isEmpty }
    }

    var body: some View {
        List {
            if shown.isEmpty {
                Text(cards.isEmpty ? tr("Alle Startkarten sind ausgeblendet.", "All home cards are hidden.")
                                   : tr("Gerade gibt es nichts anzuzeigen.", "There is nothing to show right now."))
                    .foregroundStyle(.secondary)
            }
            ForEach(shown, id: \.0.id) { card, lines in
                Section {
                    if card == .messages {
                        NavigationLink {
                            UntisMessagesView(client: client, language: language, server: server, schoolName: schoolName, username: username, keepOffline: keepOffline)
                        } label: { rows(lines) }
                    } else if let tab = Self.tab(for: card) {
                        Button { openTab(tab) } label: { rows(lines) }.buttonStyle(.plain)
                    } else { rows(lines) }
                } header: { Label(card.title(language), systemImage: card.symbol) }
            }
        }
        .navigationTitle(tr("Start", "Home"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink { HomeCardsEditor(language: language) } label: { Image(systemName: "slider.horizontal.3") }
                    .accessibilityLabel(tr("Startkarten anpassen", "Customize home cards"))
            }
        }
        .task { await loadExtras() }
        .refreshable { await loadExtras() }
    }

    private func rows(_ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                Text(line).font(index == 0 ? .headline : .subheadline).foregroundStyle(index == 0 ? .primary : .secondary)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 0 Stundenplan, 1 Kurse, 2 WebUntis.
    static func tab(for card: HomeCard) -> Int? {
        switch card {
        case .now, .day, .changes: return 0
        case .eduvidual: return 1
        case .absences, .exams, .homework: return 2
        case .holidays, .news, .messages: return nil
        }
    }

    @MainActor private func loadExtras() async {
        if messages.isEmpty, keepOffline, let snapshot = cache.loadMessages(server: server, school: schoolName, username: username) {
            messages = snapshot.messages
        }
        if news.isEmpty, keepOffline, let snapshot = cache.loadNews(server: server, school: schoolName, username: username) {
            news = snapshot.items; newsDay = snapshot.day
        }
        school = await client.untisSchoolCalendar()
        let day = AbsenceStats.number(Date(), .current)
        if let items = try? await client.untisNews(day: day) {
            news = items; newsDay = day
            if keepOffline { cache.saveNews(items, day: day, server: server, school: schoolName, username: username) }
        }
        if let fresh = try? await client.untisMessages() {
            messages = UntisMessages.merge(fresh: fresh, previous: messages)
        }
    }
}

/// Reihenfolge ändern (Ziehen) und Karten ein- oder ausblenden.
struct HomeCardsEditor: View {
    let language: String
    @AppStorage("homeCardOrder") private var orderText = ""
    @AppStorage("homeHiddenCards") private var hiddenText = ""
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    private var order: [String] { HomeCards.order(HomeCards.decode(orderText)) }
    private var hidden: [String] { HomeCards.hidden(HomeCards.decode(hiddenText)) }

    var body: some View {
        List {
            Section(footer: Text(tr("Ziehen ändert die Reihenfolge. Die Einstellung gilt auch auf deinen anderen Geräten, wenn der Gerätesync aktiv ist.",
                                    "Drag to reorder. The setting also applies on your other devices when device sync is on."))) {
                ForEach(order, id: \.self) { id in
                    if let card = HomeCard(rawValue: id) {
                        Toggle(isOn: Binding(get: { !hidden.contains(id) }, set: { visible in
                            hiddenText = HomeCards.encode(visible ? hidden.filter { $0 != id } : hidden + [id])
                        })) { Label(card.title(language), systemImage: card.symbol) }
                    }
                }.onMove { source, target in
                    var next = order
                    next.move(fromOffsets: source, toOffset: target)
                    orderText = HomeCards.encode(next)
                }
            }
            Section {
                Button(tr("Zurücksetzen", "Reset")) {
                    orderText = HomeCards.encode(HomeCards.ids)
                    hiddenText = "[]"
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle(tr("Startkarten", "Home cards"))
    }
}
