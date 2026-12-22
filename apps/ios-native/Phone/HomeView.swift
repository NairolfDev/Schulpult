import SwiftUI

/// Startseite mit Startkarten; Reihenfolge und Sichtbarkeit kommen aus `homeCardOrder` und `homeHiddenCards` (Gerätesync).
struct HomeView: View {
    let input: HomeInput
    @Environment(SchoolData.self) private var data
    let language: String
    var server = ""
    var schoolName = ""
    var username = ""
    /// Wechselt zum Reiter, der zur Karte gehört.
    var openTab: (Int) -> Void = { _ in }
    var openTasks: ((Int) -> Void)? = nil
    var promptCount = 0
    var onOpenGrades: () -> Void = {}
    var names: [String: String] = [:]
    var wide = false
    var hasExam: (SchoolLesson) -> Bool = { _ in false }
    var hasHomework: (SchoolLesson) -> Bool = { _ in false }
    var lessonBadge: (SchoolLesson) -> LessonBadge? = { _ in nil }
    var onSyncNotes: () -> Void = {}
    var onSearch: () -> Void = {}
    var onRefresh: () async -> Void = {}
    var onProfile: () -> Void = {}
    @AppStorage("mergeDoubleLessons") private var mergeDouble = true
    @AppStorage("homeCardOrder") private var orderText = ""
    @AppStorage("homeHiddenCards") private var hiddenText = ""
    @State private var detailLesson: SchoolLesson?
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    private var cards: [HomeCard] {
        HomeCards.visible(order: HomeCards.decode(orderText) ?? [], hidden: HomeCards.hidden(HomeCards.decode(hiddenText)))
    }

    /// Eine Karte mit ihren Zeilen. Ohne je geladene Daten zeigt sie nur ihren Zustand statt „nichts da“.
    private struct Shown: Identifiable {
        let card: HomeCard
        let lines: [String]
        var state = LoadState.content
        var id: String { card.id }
        /// Es gibt Inhalt, nicht nur einen Zustand.
        var ready: Bool { state != .firstLoad && state != .failed }
    }

    private var shown: [Shown] {
        let now = Date()
        return cards.compactMap { card in
            let state = self.state(of: card)
            switch state {
            case .forbidden: return nil
            case .firstLoad, .failed: return Shown(card: card, lines: [], state: state)
            case .content, .contentStale:
                // „Jetzt“ steht immer da: Ohne Unterricht zeigt es „Frei“.
                if card == .now { return Shown(card: card, lines: []) }
                let lines = HomeContent.lines(card, input, now: now, language: language)
                return lines.isEmpty ? nil : Shown(card: card, lines: lines)
            }
        }
    }

    /// Zustand der Daten hinter einer Karte; ohne Eduvidual-Konto bleibt dessen Karte verborgen.
    private func state(of card: HomeCard) -> LoadState {
        /// Bereiche, die die Schule nicht anbietet, bekommen keine Karte.
        func state<T>(_ entry: Entry<T>) -> LoadState { entry.notOffered ? .forbidden : entry.state }
        switch card {
        case .now, .day, .changes: return data.week(SchoolData.monday(Date())).state
        case .exams: return state(data.exams)
        case .homework: return state(data.homework)
        case .absences: return state(data.absences)
        case .eduvidual: return data.eduScope.isEmpty ? .forbidden : state(data.deadlines)
        case .holidays: return state(data.calendar)
        case .messages: return state(data.messages)
        case .news: return state(data.news)
        }
    }

    private var firstName: String {
        let part = username.split(whereSeparator: { ".- _@".contains($0) }).first.map(String.init) ?? ""
        return part.isEmpty ? "" : part.prefix(1).uppercased() + part.dropFirst()
    }

    private func greeting(_ now: Date) -> String {
        let hour = Calendar.current.component(.hour, from: now)
        let base = hour < 11 ? tr("Guten Morgen", "Good morning") : (hour < 18 ? tr("Guten Tag", "Hello") : tr("Guten Abend", "Good evening"))
        return firstName.isEmpty ? base : "\(base), \(firstName)"
    }

    private var context: TimetableContext {
        TimetableContext(
            language: language, longTeacher: false, dimPast: true, periods: false,
            grid: data.school.grid, names: names, badge: lessonBadge, hasExam: hasExam, hasHomework: hasHomework
        )
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            content(now: timeline.date)
        }
        .canvasBackground(margin: true)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $detailLesson) { lesson in
            LessonDetailSheet(lesson: lesson, context: context) {
                LessonNotesView(lesson: lesson, server: server, school: schoolName, username: username, language: language, profileChanged: onSyncNotes)
            }
        }
        .refreshable { await onRefresh() }
    }

    private func content(now: Date) -> some View {
        let shown = self.shown
        let leftCards = shown.filter { $0.card == .now || $0.card == .day }
        let rightCards = shown.filter { $0.card != .now && $0.card != .day }
        /// Auf dem Handy bilden Gruß und Jetzt eine Fläche, solange Jetzt die erste Karte ist.
        let joined = !wide && shown.first.map { $0.card == .now && $0.ready } == true
        let clock = Self.clock(now)
        let nowInput = NowInput(state: NowState.of(DisplayOptions.merge(input.lessons, enabled: mergeDouble), today: clock.day, time: clock.time),
                                context: context, today: clock.day)
        let alone = !shown.contains { $0.card == .day }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if joined {
                    NowBlock(paint: Theme.paint, input: nowInput, header: true, alone: alone, onOpen: { detailLesson = $0 }) { ink, soft in
                        greetingRow(now: now, ink: ink, soft: soft)
                    }
                } else {
                    greetingHeader(now: now)
                }
                if promptCount > 0 { promptCard.padding(Theme.insets()) }
                if shown.isEmpty {
                    Text(cards.isEmpty ? tr("Alle Startkarten sind ausgeblendet.", "All home cards are hidden.")
                                       : tr("Gerade gibt es nichts anzuzeigen.", "There is nothing to show right now."))
                        .foregroundStyle(Theme.textSecondary).schulpultCard().padding(Theme.insets())
                }
                if wide {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(spacing: 16) { ForEach(leftCards) { card($0, now: now, input: nowInput, alone: alone) } }
                        VStack(spacing: 16) { ForEach(rightCards) { card($0, now: now, input: nowInput, alone: alone) } }
                    }.padding(Theme.insets())
                } else {
                    ForEach(joined ? Array(shown.dropFirst()) : shown) { item in
                        card(item, now: now, input: nowInput, alone: alone)
                            .padding(insets(item))
                    }
                }
                editCards
            }
            .padding(.bottom, 12)
            .frame(maxWidth: wide ? 1100 : .infinity)
            .frame(maxWidth: .infinity)
        }
        .statusStrip(strip(joined ? nowInput : nil))
    }

    /// Die Tagesliste setzt ihre Ränder selbst.
    private func insets(_ item: Shown) -> EdgeInsets { item.card == .day && item.ready ? EdgeInsets() : Theme.insets() }

    /// Farbe hinter der Statusleiste: dieselbe Fläche, die ganz oben steht.
    private func strip(_ joined: NowInput?) -> Color {
        let paint = Theme.paint
        if paint.look == .block, let joined { return joined.color(paint).bar }
        return paint.bar
    }

    private static func clock(_ date: Date) -> (day: Int, time: Int) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (TimetableClock.dayNumber(date), (parts.hour ?? 0) * 100 + (parts.minute ?? 0))
    }

    // MARK: Gruß

    private func greetingHeader(now: Date) -> some View {
        let paint = Theme.paint
        return greetingRow(now: now, ink: paint.onHeader, soft: paint.onHeaderSoft)
            .padding(.leading, Theme.pageInsets.leading).padding(.trailing, 12).padding(.vertical, 12)
            .background(paint.look == .heft ? Color.clear : paint.header)
    }

    /// Im Schulheft ist der Gruß die Überschrift, sonst eine kleine Zeile über der großen Zahl.
    private func greetingRow(now: Date, ink: Color, soft: Color) -> some View {
        let paint = Theme.paint, big = paint.look == .heft || wide
        let dateText = now.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: language == "en" ? "en" : "de")))
        let stand = data.week(SchoolData.monday(now)).savedAt.map { " · \(tr("Stand", "Updated")) \(standText($0))" } ?? ""
        return HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(greeting(now)).font(big ? paint.title(26, relativeTo: .title) : paint.text(16, 600)).foregroundStyle(ink)
                    .lineLimit(big ? 2 : 1).minimumScaleFactor(0.62).accessibilityAddTraits(.isHeader)
                Text(dateText + stand).font(paint.text(big ? 15 : 16, big ? 400 : 600, relativeTo: .subheadline)).foregroundStyle(soft).lineLimit(2)
            }.padding(.top, 2)
            Spacer(minLength: 4)
            IconButton(symbol: "magnifyingglass", label: tr("Suche", "Search"), color: ink, action: onSearch)
            IconButton(symbol: "arrow.clockwise", label: tr("Aktualisieren", "Refresh"), color: ink) { Task { await onRefresh() } }
            Button(action: onProfile) {
                Text(initials).font(paint.text(15, 800, relativeTo: .subheadline)).lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(ink)
                    .frame(width: 36, height: 36).overlay(Circle().strokeBorder(ink, lineWidth: 2))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(tr("Profil", "Profile"))
        }
    }

    private var initials: String { AvatarCircle.initials(username) }

    // MARK: Karten

    private var promptCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                IconTile(symbol: "questionmark.square.dashed")
                Text(promptCount == 1
                     ? tr("1 Frage zu deinen Prüfungen", "1 question about your exams")
                     : tr("\(promptCount) Fragen zu deinen Prüfungen", "\(promptCount) questions about your exams"))
                    .font(Theme.font(.headline)).foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 0)
            }
            Button { Haptics.tap(); onOpenGrades() } label: { Text(tr("Jetzt beantworten", "Answer now")).mainButton() }.buttonStyle(.plain)
        }.schulpultCard()
    }

    private var editCards: some View {
        NavigationLink { HomeCardsEditor(language: language) } label: {
            Label(tr("Startkarten anpassen", "Customize home cards"), systemImage: "slider.horizontal.3").choice(false)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    @ViewBuilder private func card(_ item: Shown, now: Date, input: NowInput, alone: Bool) -> some View {
        if item.state == .firstLoad {
            infoCard(item.card, [tr("Noch nicht geladen", "Not loaded yet")]).redacted(reason: .placeholder).disabled(true)
        } else if item.state == .failed {
            infoCard(item.card, [tr("Noch nie geladen. Prüfe deine Verbindung.", "Never loaded yet. Check your connection.")])
        } else {
            switch item.card {
            case .now: NowBlock(paint: Theme.paint, input: input, alone: alone, onOpen: { detailLesson = $0 })
            case .day: dayCard(now: now)
            default: infoCard(item.card, item.lines)
            }
        }
    }

    private func todaysLessons(_ today: Int) -> [SchoolLesson] {
        var seen = Set<String>()
        let own = input.lessons.filter { $0.date == today && seen.insert("\($0.id)-\($0.startTime)-\($0.subject)").inserted }
        return DisplayOptions.merge(own, enabled: mergeDouble)
    }

    /// Der Tag ohne Karte: Linie, Zeilen auf dem Papier oder Bänder über die volle Breite.
    private func dayCard(now: Date) -> some View {
        let clock = Self.clock(now)
        let lessons = todaysLessons(clock.day)
        let insets = wide ? EdgeInsets() : Theme.insets()
        return VStack(alignment: .leading, spacing: 8) {
            Button { Haptics.tap(); openTab(0) } label: {
                HStack {
                    Text(tr("Heute", "Today")).font(Theme.font(.title3, .bold)).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(lessons.count == 1 ? tr("1 Stunde", "1 lesson") : tr("\(lessons.count) Stunden", "\(lessons.count) lessons"))
                        .font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.textSecondary)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).padding(insets)
            DayLessons(paint: Theme.paint, lessons: lessons, context: context, today: clock.day, time: clock.time, insets: insets) { detailLesson = $0 }
        }
    }

    private func infoCard(_ card: HomeCard, _ lines: [String]) -> some View {
        let paint = Theme.paint
        // Abgaben hängen im Schulheft als gelber Zettel am Papier.
        let sticky = paint.look == .heft && card == .homework
        let ink = sticky ? paint.onNote : paint.text1
        let content = VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if sticky {
                    Image(systemName: card.symbol).font(.system(size: 16, weight: .semibold))
                } else {
                    IconTile(symbol: card.symbol, color: Self.tileColor(for: card))
                }
                Text(card.title(language)).font(Theme.font(.title3, .bold))
                Spacer(minLength: 0)
                if card == .messages || Self.tab(for: card) != nil {
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                }
            }
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                Text(line).font(Theme.font(.subheadline, index == 0 ? .bold : .regular))
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(ink)
        .modifier(HomeCardSurface(sticky: sticky))
        return Group {
            if card == .messages {
                NavigationLink {
                    UntisMessagesView(language: language)
                } label: { content }.buttonStyle(.plain)
            } else if card == .homework, let openTasks {
                Button { openTasks(0) } label: { content }.buttonStyle(.plain)
            } else if card == .exams, let openTasks {
                Button { openTasks(1) } label: { content }.buttonStyle(.plain)
            } else if let tab = Self.tab(for: card) {
                Button { openTab(tab) } label: { content }.buttonStyle(.plain)
            } else { content }
        }
    }

    private static func tileColor(for card: HomeCard) -> Color {
        switch card {
        case .exams: return Theme.exam
        case .homework: return Theme.homework
        case .absences: return Theme.roomChange
        case .changes: return Theme.substitution
        case .eduvidual: return Theme.homework
        case .holidays: return Theme.success
        default: return Theme.accent
        }
    }

    /// 0 Stundenplan, 1 Kurse, 2 WebUntis.
    static func tab(for card: HomeCard) -> Int? {
        switch card {
        case .now, .day, .changes: return 0
        case .eduvidual: return 1
        case .absences: return 9
        case .exams, .homework: return 6
        case .holidays, .news, .messages: return nil
        }
    }
}

/// Karte oder, im Schulheft für Hausübungen, ein leicht schiefer Zettel mit versetzter Kante.
private struct HomeCardSurface: ViewModifier {
    let sticky: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if sticky {
            content.padding(16).background {
                Rectangle().fill(Theme.paint.rulerPast).offset(x: 2, y: 3)
                Rectangle().fill(Theme.paint.note)
            }.rotationEffect(.degrees(-0.6))
        } else {
            content.schulpultCard()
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
        LookList {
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
