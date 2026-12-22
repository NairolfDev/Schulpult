import SwiftUI

/// „Suche & Räume“: Wochenpläne von Lehrkräften, Klassen, Räumen und Fächern sowie Freie-Räume-Suche.
struct FilterView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(SchoolData.self) private var data
    let language: String
    var embedded = false
    var wrapInStack = true
    var showClose = true

    private enum Mode: Hashable {
        case entity(EntityKind)
        case freeRooms
    }

    @State private var mode: Mode = .entity(.teacher)
    @State private var query = ""

    // Freie-Räume-Suche
    @State private var roomDate = Date()
    @State private var roomStart = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var roomEnd = Calendar.current.date(bySettingHour: 8, minute: 50, second: 0, of: Date()) ?? Date()
    @State private var roomFilter = ""
    @State private var freeRooms: [UntisEntity] = []
    @State private var scanning = false
    @State private var scanDone = 0
    @State private var scanTotal = 0
    @State private var scanRan = false
    @State private var scanError: String?
    @State private var scanWarning: String?
    @State private var scanTruncatedFrom: Int?
    @State private var scanTask: Task<Void, Never>?


    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    private var activeKind: EntityKind? {
        if case .entity(let kind) = mode { return kind }
        return nil
    }

    private var allModes: [(Mode, String, String)] {
        [
            (.entity(.teacher), EntityKind.teacher.title(language), "person"),
            (.entity(.klasse), EntityKind.klasse.title(language), "person.3"),
            (.entity(.room), EntityKind.room.title(language), "door.left.hand.open"),
            (.entity(.subject), EntityKind.subject.title(language), "book"),
            (.freeRooms, tr("Freie Räume", "Free rooms"), "checkmark.circle"),
        ]
    }

    var body: some View {
        Group {
            if wrapInStack {
                NavigationStack { bodyContent }
            } else {
                bodyContent
            }
        }
        .onDisappear { scanTask?.cancel() }
    }

    private var bodyContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                modePicker
                if case .entity(let kind) = mode {
                    entitySection(kind: kind)
                } else {
                    freeRoomsSection
                }
            }
            .padding(Theme.pageInsets)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .canvasBackground(margin: true)
        .navigationTitle(tr("Suche & Räume", "Search & rooms"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showClose && !embedded {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Schließen", "Close")) { dismiss() }
                }
            }
        }
        .task(id: mode) {
            await data.loadEntities(activeKind ?? .room)
        }
    }

    private var modePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(allModes.enumerated()), id: \.offset) { _, entry in
                    let selected = mode == entry.0
                    Button { Haptics.tap(); mode = entry.0 } label: {
                        Label(entry.1, systemImage: entry.2).choice(selected)
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder private func entitySection(kind: EntityKind) -> some View {
        let entry = data.entities(kind)
        let all = entry.value ?? []
        let filtered = MasterData.filter(all, query: query)
        let hits = Array(filtered.prefix(MasterData.limit))
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSecondary)
            TextField(tr("Name oder Kürzel suchen", "Search name or code"), text: $query)
                .autocorrectionDisabled()
                .foregroundStyle(Theme.textPrimary)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textSecondary)
                        .frame(width: 44, height: 44).contentShape(Rectangle()).padding(.vertical, -12).padding(.trailing, -12)
                }.buttonStyle(.plain).accessibilityLabel(tr("Suche löschen", "Clear search"))
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Theme.control.fill(Theme.surface))
        .overlay(Theme.control.strokeBorder(Theme.border, lineWidth: 1))

        if entry.state != .content { listNotice(entry, kind: kind) }
        if entry.state == .forbidden || entry.value == nil {
            EmptyView()
        } else if all.isEmpty {
            Text(tr("Deine Schule hat hier keine Einträge hinterlegt.", "Your school has no entries here."))
                .font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
        } else if hits.isEmpty {
            Text(tr("Keine Treffer.", "No results."))
                .font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
        } else {
            if filtered.count > MasterData.limit {
                Text(tr("Zeige die ersten \(MasterData.limit) von \(filtered.count) Einträgen. Bitte Filter verfeinern.",
                        "Showing the first \(MasterData.limit) of \(filtered.count) entries. Refine the filter for more."))
                    .font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
            }
            VStack(spacing: 0) {
                ForEach(Array(hits.enumerated()), id: \.element.id) { index, entity in
                    NavigationLink {
                        EntityPlanView(language: language, entity: entity, kind: kind)
                    } label: {
                        HStack(spacing: 12) {
                            IconTile(symbol: symbol(for: kind), color: color(for: kind))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entity.title).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
                                if !entity.longName.isEmpty {
                                    Text(entity.name).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(Theme.font(.footnote, .semibold)).foregroundStyle(Theme.textSecondary)
                        }.padding(.horizontal, 14).padding(.vertical, 11).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if index < hits.count - 1 { Divider().overlay(Theme.border).padding(.leading, 62) }
                }
            }
            .background(Theme.card.fill(Theme.surface))
            .overlay(Theme.card.strokeBorder(Theme.border, lineWidth: 1))
        }
    }

    /// Nie geladen, gesperrt oder nicht aktualisierbar; „keine Einträge“ steht nur nach einer echten leeren Antwort.
    @ViewBuilder private func listNotice(_ entry: Entry<[UntisEntity]>, kind: EntityKind) -> some View {
        if entry.state == .firstLoad { PlaceholderRows(rows: 5, language: language) }
        LoadNotice(state: entry.state, message: untisErrorText(entry.error, language: language), savedAt: entry.savedAt, language: language) {
            Task { await data.loadEntities(kind, .force) }
        }
    }

    @ViewBuilder private var freeRoomsSection: some View {
        let entry = data.entities(.room)
        let rooms = entry.state == .forbidden ? [] : entry.value ?? []
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("Zeitfenster wählen", "Choose time window")).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
            DatePicker(tr("Datum", "Date"), selection: $roomDate, displayedComponents: .date)
            DatePicker(tr("Von", "From"), selection: $roomStart, displayedComponents: .hourAndMinute)
                .onChange(of: roomStart) { _, value in
                    if roomEnd <= value {
                        roomEnd = Calendar.current.date(byAdding: .minute, value: 50, to: value) ?? value
                    }
                }
            DatePicker(tr("Bis", "Until"), selection: $roomEnd, displayedComponents: .hourAndMinute)
            HStack(spacing: 8) {
                Image(systemName: "line.3.horizontal.decrease.circle").foregroundStyle(Theme.textSecondary)
                TextField(tr("Filter (z. B. 2. Stock, E-)", "Filter (e.g. floor, prefix)"), text: $roomFilter)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(Theme.control.fill(Theme.nested))

            let validRange = clockNumber(roomStart) < clockNumber(roomEnd)
            HStack(spacing: 10) {
                Button {
                    Haptics.tap()
                    startFreeRoomScan(rooms: rooms)
                } label: {
                    HStack(spacing: 8) {
                        Text(scanning ? tr("Prüfe … \(scanDone)/\(scanTotal)", "Checking… \(scanDone)/\(scanTotal)") : tr("Freie Räume suchen", "Find free rooms"))
                            .font(Theme.font(.subheadline, .semibold))
                    }
                    .foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Theme.control.fill(Theme.accent.opacity(validRange && !rooms.isEmpty && !scanning ? 1 : 0.45)))
                }.buttonStyle(.plain).disabled(!validRange || rooms.isEmpty || scanning)
                if scanning {
                    Button { scanTask?.cancel(); scanning = false } label: {
                        Text(tr("Stopp", "Stop")).font(Theme.font(.subheadline, .semibold)).foregroundStyle(Theme.cancelled)
                            .padding(.horizontal, 14).frame(minHeight: 44)
                            .background(Theme.control.fill(Theme.nested)).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
            if !validRange {
                Text(tr("Die Endzeit muss nach der Startzeit liegen.", "End time must be after start time."))
                    .font(Theme.font(.caption)).foregroundStyle(Theme.cancelled)
            }
        }.schulpultCard()

        if entry.state != .content {
            listNotice(entry, kind: .room)
        } else if rooms.isEmpty {
            Text(tr("Deine Schule hat keine Räume hinterlegt.", "Your school has no rooms on record."))
                .font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
        }

        if let scanError {
            Text(scanError).font(Theme.font(.subheadline)).foregroundStyle(Theme.cancelled).frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
        }

        if let scanTruncatedFrom {
            Text(tr("Es wurden die ersten \(MasterData.limit) von \(scanTruncatedFrom) passenden Räumen geprüft. Filter verfeinern für gezieltere Ergebnisse.",
                    "Checked the first \(MasterData.limit) of \(scanTruncatedFrom) matching rooms. Refine the filter for more targeted results."))
                .font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity, alignment: .leading).schulpultCard(padding: 12)
        }

        if let scanWarning {
            Label(scanWarning, systemImage: "exclamationmark.triangle")
                .font(Theme.font(.caption, .semibold)).foregroundStyle(Theme.substitution)
                .frame(maxWidth: .infinity, alignment: .leading).schulpultCard(padding: 12)
        }

        if scanRan && scanError == nil {
            HStack {
                Text(tr("Ergebnis", "Results")).font(Theme.font(.title3, .bold)).foregroundStyle(Theme.textPrimary)
                Spacer()
                Text(tr("\(freeRooms.count) frei", "\(freeRooms.count) free"))
                    .font(Theme.font(.caption, .bold)).foregroundStyle(Theme.success)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Theme.control.fill(Theme.nested))
            }
            if freeRooms.isEmpty && !scanning {
                Text(tr("In diesem Zeitraum wurde kein freier Raum gefunden.", "No free room found in this time window."))
                    .font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(freeRooms.enumerated()), id: \.element.id) { index, room in
                        NavigationLink {
                            EntityPlanView(language: language, entity: room, kind: .room)
                        } label: {
                            HStack(spacing: 12) {
                                IconTile(symbol: "door.left.hand.open", color: Theme.success)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(room.title).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
                                    if !room.longName.isEmpty {
                                        Text(room.name).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(Theme.font(.footnote, .semibold)).foregroundStyle(Theme.textSecondary)
                            }.padding(.horizontal, 14).padding(.vertical, 11).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        if index < freeRooms.count - 1 { Divider().overlay(Theme.border).padding(.leading, 62) }
                    }
                }
                .background(Theme.card.fill(Theme.surface))
                .overlay(Theme.card.strokeBorder(Theme.border, lineWidth: 1))
            }
        }
    }

    private func startFreeRoomScan(rooms: [UntisEntity]) {
        scanTask?.cancel()
        let day = dayNumber(roomDate)
        let start = clockNumber(roomStart)
        let end = clockNumber(roomEnd)
        freeRooms = []
        scanDone = 0
        scanWarning = nil
        scanTruncatedFrom = nil

        guard start < end else {
            scanRan = false
            scanTotal = 0
            scanError = tr("Die Endzeit muss nach der Startzeit liegen.", "End time must be after start time.")
            return
        }

        let allMatches = MasterData.filter(rooms, query: roomFilter)
        guard !allMatches.isEmpty else {
            scanRan = false
            scanTotal = 0
            scanError = tr("Kein Raum entspricht diesem Filter.", "No room matches this filter.")
            return
        }

        let candidates = Array(allMatches.prefix(MasterData.limit))
        if allMatches.count > MasterData.limit {
            scanTruncatedFrom = allMatches.count
        }
        scanTotal = candidates.count
        scanRan = true
        scanError = nil
        scanning = true
        let data = self.data
        scanTask = Task {
            var found: [UntisEntity] = []
            var failures = 0
            var blocked = false
            let batchSize = CachePolicy.maxParallel
            for chunkStart in stride(from: 0, to: candidates.count, by: batchSize) {
                if Task.isCancelled { break }
                let slice = Array(candidates[chunkStart..<min(chunkStart + batchSize, candidates.count)])
                await withTaskGroup(of: (UntisEntity, Entry<[SchoolLesson]>).self) { group in
                    for room in slice {
                        group.addTask { (room, await data.roomDay(room, day: day)) }
                    }
                    for await (room, entry) in group {
                        if Task.isCancelled {
                            group.cancelAll()
                            break
                        }
                        scanDone += 1
                        // Ein veralteter Stand sagt nicht, ob der Raum jetzt frei ist.
                        if entry.failure == nil, let lessons = entry.value {
                            if MasterData.isRoomFree(lessons: lessons, date: day, startTime: start, endTime: end) { found.append(room) }
                        } else {
                            failures += 1
                            blocked = blocked || entry.failure == .forbidden
                        }
                    }
                }
                if Task.isCancelled { break }
                freeRooms = found.sorted { $0.name.lowercased() < $1.name.lowercased() }
            }
            // Eine abgebrochene Suche darf die Anzeige der nächsten nicht verändern.
            guard !Task.isCancelled else { return }
            if failures == candidates.count {
                scanError = blocked
                    ? tr("Raumpläne werden von deiner Schule nicht freigegeben.", "Room timetables are not shared by your school.")
                    : tr("Die Raumpläne konnten nicht geladen werden. Prüfe deine Verbindung.", "Could not load the room timetables. Check your connection.")
            } else if failures > 0 {
                scanWarning = tr("\(failures) von \(candidates.count) Räumen konnten nicht geprüft werden.",
                                 "\(failures) of \(candidates.count) rooms could not be checked.")
            }
            scanning = false
        }
    }

    private func dayNumber(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }

    private func clockNumber(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 100 + (c.minute ?? 0)
    }

    private func symbol(for kind: EntityKind) -> String {
        switch kind {
        case .teacher: return "person"
        case .klasse: return "person.3"
        case .room: return "door.left.hand.open"
        case .subject: return "book"
        }
    }

    private func color(for kind: EntityKind) -> Color {
        switch kind {
        case .teacher: return Theme.accent
        case .klasse: return Theme.homework
        case .room: return Theme.roomChange
        case .subject: return Theme.success
        }
    }
}

/// Wochenplan einer Stammdaten-Einheit (nur Anzeige) im Schulpult-Kartenstil.
private struct EntityPlanView: View {
    @Environment(SchoolData.self) private var data
    let language: String
    let entity: UntisEntity
    let kind: EntityKind
    @State private var week = SchoolData.monday(Date())
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        // Schlüssel aus Person und Woche: Nie steht der vorige Plan unter dem neuen Namen.
        let entry = data.plan(entity, week)
        let lessons = entry.state == .forbidden ? [] : entry.value ?? []
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    IconButton(symbol: "chevron.left", label: tr("Vorherige Woche", "Previous week")) { move(-1) }
                    Spacer()
                    Text(weekLabel).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    IconButton(symbol: "chevron.right", label: tr("Nächste Woche", "Next week")) { move(1) }
                }.schulpultCard(padding: 8)

                LoadNotice(state: entry.state, message: untisErrorText(entry.error, language: language), savedAt: entry.savedAt, language: language) {
                    Task { await data.loadPlan(entity, week, .force) }
                }
                if entry.state == .firstLoad { PlaceholderRows(rows: 5, language: language) }
                if lessons.isEmpty, entry.state == .content || entry.state == .contentStale {
                    Text(tr("Keine Stunden in dieser Woche.", "No lessons this week."))
                        .font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
                }
                ForEach(Array(Set(lessons.map(\.date))).sorted(), id: \.self) { date in
                    let dayLessons = lessons.filter { $0.date == date }.sorted { ($0.startTime, $0.endTime) < ($1.startTime, $1.endTime) }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(dayLabel(date)).font(Theme.font(.subheadline, .bold)).foregroundStyle(Theme.textSecondary).padding(.horizontal, 4)
                        ForEach(Array(dayLessons.enumerated()), id: \.offset) { _, lesson in
                            let cancelled = lesson.code == "cancelled"
                            let bar = cancelled ? Theme.cancelled : Theme.paint.subject(lesson.subject).fill
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(time(lesson.startTime)).font(Theme.font(.subheadline, .semibold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                                    Text(time(lesson.endTime)).font(Theme.font(.caption).monospacedDigit()).foregroundStyle(Theme.textSecondary)
                                }.frame(width: 48, alignment: .trailing)
                                RoundedRectangle(cornerRadius: 2).fill(bar).frame(width: 8, height: 38)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(lesson.subject.isEmpty ? tr("Unterricht", "Lesson") : lesson.subject)
                                        .font(Theme.font(.headline, .semibold)).strikethrough(cancelled)
                                        .foregroundStyle(cancelled ? Theme.cancelled : Theme.textPrimary)
                                    let details = [kind == .room ? "" : lesson.room, kind == .teacher ? "" : lesson.teacher].filter { !$0.isEmpty }.joined(separator: " · ")
                                    if !details.isEmpty { Text(details).font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary) }
                                    if cancelled { Text(tr("Entfallen", "Cancelled")).font(Theme.font(.caption, .semibold)).foregroundStyle(Theme.cancelled) }
                                    else if lesson.code == "irregular" { Text(tr("Geändert", "Changed")).font(Theme.font(.caption, .semibold)).foregroundStyle(Theme.substitution) }
                                }
                                Spacer(minLength: 0)
                            }.schulpultCard(padding: 12)
                        }
                    }
                }
            }
            .padding(Theme.pageInsets)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .canvasBackground(margin: true)
        .navigationTitle(entity.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: week) { await data.loadPlan(entity, week) }
        .refreshable { await data.loadPlan(entity, week, .force) }
    }

    private func move(_ amount: Int) {
        Haptics.tap()
        if let next = Calendar.current.date(byAdding: .day, value: amount * 7, to: week) { week = next }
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
}
