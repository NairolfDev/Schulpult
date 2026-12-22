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
    }

    private var shown: [Shown] {
        let now = Date()
        return cards.compactMap { card in
            let state = self.state(of: card)
            switch state {
            case .forbidden: return nil
            case .firstLoad, .failed: return Shown(card: card, lines: [], state: state)
            case .content, .contentStale:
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
        .canvasBackground()
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $detailLesson) { lesson in
            LessonDetailSheet(lesson: lesson, context: context) {
                LessonNotesView(lesson: lesson, server: server, school: schoolName, username: username, language: language, profileChanged: onSyncNotes)
            }
        }
        .refreshable { await onRefresh() }
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
    private var dark: Bool { colorScheme == .dark }
    private var accent: Color { Theme.accent(key: appearance.accentKey, dark: dark) }
    private var onAccent: Color { Theme.onAccent(dark: dark, amoled: appearance.amoled) }
    private var surface: Color { Theme.surface(dark: dark, amoled: appearance.amoled) }
    private var nested: Color { Theme.nested(dark: dark, amoled: appearance.amoled) }
    private var border: Color { Theme.border(dark: dark, amoled: appearance.amoled) }

    private func content(now: Date) -> some View {
        let dateText = now.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: language == "en" ? "en" : "de")))
        let stand = data.week(SchoolData.monday(now)).savedAt.map { " · " + tr("Stand", "Updated") + " " + standText($0) } ?? ""
        let shown = self.shown
        let leftCards = shown.filter { $0.card == .now || $0.card == .day }
        let rightCards = shown.filter { $0.card != .now && $0.card != .day }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(greeting(now))
                            .font(.system(size: wide ? 30 : 27, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.62)
                        Text(dateText + stand)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 2) {
                        Button(action: onSearch) {
                            Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary).frame(width: 34, height: 34).contentShape(Circle())
                        }.buttonStyle(.plain).accessibilityLabel(tr("Suche", "Search"))
                        Button { Task { await onRefresh() } } label: {
                            Image(systemName: "arrow.clockwise").font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary).frame(width: 34, height: 34).contentShape(Circle())
                        }.buttonStyle(.plain).accessibilityLabel(tr("Aktualisieren", "Refresh"))
                        Button(action: onProfile) {
                            AvatarCircle(name: username, size: 38)
                        }.buttonStyle(.plain).accessibilityLabel(tr("Profil", "Profile")).padding(.leading, 2)
                    }
                }
                if promptCount > 0 {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 12) {
                            Image(systemName: "questionmark.square.dashed")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(accent)
                            Text(promptCount == 1
                                 ? tr("1 Frage zu deinen Prüfungen", "1 question about your exams")
                                 : tr("\(promptCount) Fragen zu deinen Prüfungen", "\(promptCount) questions about your exams"))
                                .font(.headline)
                                .foregroundStyle(Theme.textPrimary)
                            Spacer(minLength: 0)
                        }
                        HStack {
                            Spacer()
                            Button { Haptics.tap(); onOpenGrades() } label: {
                                Text(tr("Jetzt beantworten", "Answer now"))
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(onAccent)
                                    .padding(.horizontal, 20).padding(.vertical, 12)
                                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(accent))
                            }.buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .schulpultCard(padding: 18, fill: accent.opacity(dark ? 0.14 : 0.08))
                    .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).stroke(accent.opacity(0.35), lineWidth: 1))
                }
                if shown.isEmpty {
                    Text(cards.isEmpty ? tr("Alle Startkarten sind ausgeblendet.", "All home cards are hidden.")
                                       : tr("Gerade gibt es nichts anzuzeigen.", "There is nothing to show right now."))
                        .foregroundStyle(Theme.textSecondary).schulpultCard()
                }
                if wide {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(spacing: 16) { ForEach(leftCards) { card($0, now: now) } }
                        VStack(spacing: 16) { ForEach(rightCards) { card($0, now: now) } }
                    }
                } else {
                    ForEach(shown) { card($0, now: now) }
                }
                NavigationLink { HomeCardsEditor(language: language) } label: {
                    Label(tr("Startkarten anpassen", "Customize home cards"), systemImage: "slider.horizontal.3")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Capsule().fill(surface))
                        .overlay(Capsule().stroke(border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .padding(.horizontal, Theme.pagePadding).padding(.vertical, 12)
            .frame(maxWidth: wide ? 1100 : .infinity)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private func card(_ item: Shown, now: Date) -> some View {
        if item.state == .firstLoad {
            infoCard(item.card, [tr("Noch nicht geladen", "Not loaded yet")]).redacted(reason: .placeholder).disabled(true)
        } else if item.state == .failed {
            infoCard(item.card, [tr("Noch nie geladen. Prüfe deine Verbindung.", "Never loaded yet. Check your connection.")])
        } else {
            switch item.card {
            case .now: nowCard(now: now, lines: item.lines)
            case .day: dayCard(now: now)
            default: infoCard(item.card, item.lines)
            }
        }
    }

    private var todaysLessons: [SchoolLesson] {
        let today = TimetableClock.dayNumber(Date())
        var seen = Set<String>()
        let own = input.lessons.filter { $0.date == today && seen.insert("\($0.id)-\($0.startTime)-\($0.subject)").inserted }
        return DisplayOptions.merge(own, enabled: mergeDouble)
    }

    @ViewBuilder private func nowCard(now: Date, lines: [String]) -> some View {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: now)
        let clock = (parts.hour ?? 0) * 100 + (parts.minute ?? 0)
        let held = todaysLessons.filter { $0.code != "cancelled" }
        let current = held.first { $0.startTime <= clock && clock < $0.endTime }
        let next = held.first { $0.startTime > clock }
        if let lesson = current ?? next {
            let isNow = current != nil
            let startMinutes = TimetableClock.minutes(lesson.startTime), endMinutes = TimetableClock.minutes(lesson.endTime)
            let nowMinutes = TimetableClock.minutes(clock)
            let progress = isNow ? min(max(Double(nowMinutes - startMinutes) / Double(max(endMinutes - startMinutes, 1)), 0), 1) : 0
            let following: SchoolLesson? = isNow ? held.first(where: { $0.startTime >= lesson.endTime }) : nil
            let liveDot = Color(red: 0x4A / 255, green: 0xDE / 255, blue: 0x80 / 255)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    ZStack {
                        if isNow {
                            Circle().fill(liveDot.opacity(0.35)).frame(width: 17, height: 17)
                        }
                        Circle().fill(isNow ? liveDot : Color.white.opacity(0.85))
                            .frame(width: 9, height: 9)
                    }.frame(width: 17, height: 17)
                    Text(isNow ? tr("JETZT", "NOW") : tr("ALS NÄCHSTES", "UP NEXT")).font(.subheadline.weight(.bold)).tracking(1.5)
                }
                Text(context.longName(lesson)).font(.system(size: 28, weight: .bold)).lineLimit(3).minimumScaleFactor(0.7)
                let details = context.details(lesson)
                if !details.isEmpty { Text(details).font(.title3).opacity(0.9) }
                Text("\(Theme.clock(lesson.startTime))–\(Theme.clock(lesson.endTime))").font(.headline.monospacedDigit()).opacity(0.88)
                if isNow {
                    CapsuleProgressBar(value: progress, trackColor: Color.white.opacity(0.28), fillColor: .white, height: 10)
                        .padding(.vertical, 6)
                }
                HStack {
                    Text(isNow ? tr("noch \(max(endMinutes - nowMinutes, 0)) min", "\(max(endMinutes - nowMinutes, 0)) min left")
                               : tr("in \(max(startMinutes - nowMinutes, 0)) min", "in \(max(startMinutes - nowMinutes, 0)) min")).font(.headline)
                    Spacer()
                    if let following {
                        Text(tr("Danach: ", "Then: ") + [following.subject, Theme.clock(following.startTime)].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.subheadline).opacity(0.88).lineLimit(1)
                    }
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(22)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.nowGradient))
            .onTapGesture { Haptics.tap(); detailLesson = lesson }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
        } else {
            infoCard(.now, lines)
        }
    }

    private func dayCard(now: Date) -> some View {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: now)
        let clock = (parts.hour ?? 0) * 100 + (parts.minute ?? 0)
        let lessons = todaysLessons
        func isCurrent(_ lesson: SchoolLesson) -> Bool {
            lesson.startTime <= clock && clock < lesson.endTime && lesson.code != "cancelled"
        }
        return VStack(alignment: .leading, spacing: 6) {
            Button { Haptics.tap(); openTab(0) } label: {
                HStack {
                    Label(tr("Heute", "Today"), systemImage: "calendar").font(.title3.weight(.bold)).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(tr("\(lessons.count) Stunden", "\(lessons.count) lessons")).font(.subheadline).foregroundStyle(Theme.textTertiary)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                }.padding(.bottom, 6).contentShape(Rectangle())
            }.buttonStyle(.plain)
            ForEach(Array(lessons.enumerated()), id: \.offset) { index, lesson in
                let current = isCurrent(lesson)
                let nextIsCurrent = index + 1 < lessons.count && isCurrent(lessons[index + 1])
                Button { Haptics.tap(); detailLesson = lesson } label: {
                    LessonRow(lesson: lesson, context: context, current: current, past: lesson.endTime <= clock, plain: true)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                if index < lessons.count - 1 && !current && !nextIsCurrent {
                    Divider().overlay(border).padding(.leading, 62)
                }
            }
        }.schulpultCard()
    }

    private func infoCard(_ card: HomeCard, _ lines: [String]) -> some View {
        let tint = Self.tileColor(for: card)
        let content = VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                IconTile(symbol: card.symbol, color: tint)
                Text(card.title(language)).font(.title3.weight(.bold)).foregroundStyle(Theme.textPrimary)
                Spacer()
                if card == .messages || Self.tab(for: card) != nil {
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    HStack(alignment: .top, spacing: 10) {
                        RoundedRectangle(cornerRadius: 2).fill(tint.opacity(index == 0 ? 0.85 : 0.45))
                            .frame(width: 3, height: 18)
                            .padding(.top, 2)
                        Text(line)
                            .font(index == 0 ? .subheadline.weight(.semibold) : .subheadline)
                            .foregroundStyle(index == 0 ? Theme.textPrimary : Theme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 7)
                    if index < lines.count - 1 {
                        Divider().overlay(border).padding(.leading, 13)
                    }
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(nested.opacity(0.65)))
        }.schulpultCard()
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
        case .eduvidual: return Theme.teal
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
