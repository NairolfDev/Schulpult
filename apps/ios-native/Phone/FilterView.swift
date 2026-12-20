import SwiftUI

/// „Suche & Räume“: Wochenpläne von Lehrkräften, Klassen, Räumen und Fächern sowie Freie-Räume-Suche.
struct FilterView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
    let client: SchoolClient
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
    @State private var lists: [Int: [UntisEntity]] = [:]
    @State private var loading = false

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

    private var dark: Bool { colorScheme == .dark }
    private var accent: Color { Theme.accent(key: appearance.accentKey, dark: dark) }
    private var onAccent: Color { Theme.onAccent(dark: dark, amoled: appearance.amoled) }
    private var surface: Color { Theme.surface(dark: dark, amoled: appearance.amoled) }
    private var nested: Color { Theme.nested(dark: dark, amoled: appearance.amoled) }
    private var border: Color { Theme.border(dark: dark, amoled: appearance.amoled) }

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
            .padding(Theme.pagePadding)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .canvasBackground()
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
            let targetKind = activeKind ?? .room
            guard lists[targetKind.rawValue] == nil else { return }
            loading = true
            let list = await client.untisEntities(targetKind)
            loading = false
            // Leere Antwort nicht merken, damit ein erneutes Öffnen es noch einmal versucht.
            if !list.isEmpty { lists[targetKind.rawValue] = list }
        }
    }

    private var modePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(allModes.enumerated()), id: \.offset) { _, entry in
                    let selected = mode == entry.0
                    Button { Haptics.tap(); mode = entry.0 } label: {
                        Label(entry.1, systemImage: entry.2)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(selected ? onAccent : Theme.textPrimary)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .background(Capsule().fill(selected ? accent : surface))
                            .overlay(Capsule().stroke(selected ? Color.clear : border, lineWidth: 1))
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder private func entitySection(kind: EntityKind) -> some View {
        let all = lists[kind.rawValue] ?? []
        let filtered = MasterData.filter(all, query: query)
        let hits = Array(filtered.prefix(MasterData.limit))
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.textTertiary)
            TextField(tr("Name oder Kürzel suchen", "Search name or code"), text: $query)
                .autocorrectionDisabled()
                .foregroundStyle(Theme.textPrimary)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textTertiary)
                }.buttonStyle(.plain).accessibilityLabel(tr("Suche löschen", "Clear search"))
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(border, lineWidth: 1))

        if loading && all.isEmpty {
            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 28)
        } else if all.isEmpty {
            Text(tr("Keine Stammdaten verfügbar. Die Schule gibt sie evtl. nicht frei oder du bist offline.", "No master data available. Your school may not share it, or you are offline."))
                .font(.subheadline).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
        } else if hits.isEmpty {
            Text(tr("Keine Treffer.", "No results."))
                .font(.subheadline).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
        } else {
            if filtered.count > MasterData.limit {
                Text(tr("Zeige die ersten \(MasterData.limit) von \(filtered.count) Einträgen. Bitte Filter verfeinern.",
                        "Showing the first \(MasterData.limit) of \(filtered.count) entries. Refine the filter for more."))
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
            VStack(spacing: 0) {
                ForEach(Array(hits.enumerated()), id: \.element.id) { index, entity in
                    NavigationLink {
                        EntityPlanView(client: client, language: language, entity: entity, kind: kind)
                    } label: {
                        HStack(spacing: 12) {
                            IconTile(symbol: symbol(for: kind), color: color(for: kind))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entity.title).font(.headline).foregroundStyle(Theme.textPrimary)
                                if !entity.longName.isEmpty {
                                    Text(entity.name).font(.caption).foregroundStyle(Theme.textSecondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                        }.padding(.horizontal, 14).padding(.vertical, 11).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if index < hits.count - 1 { Divider().overlay(border).padding(.leading, 62) }
                }
            }
            .background(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).fill(surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).stroke(border, lineWidth: 1))
        }
    }

    @ViewBuilder private var freeRoomsSection: some View {
        let rooms = lists[EntityKind.room.rawValue] ?? []
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("Zeitfenster wählen", "Choose time window")).font(.headline).foregroundStyle(Theme.textPrimary)
            DatePicker(tr("Datum", "Date"), selection: $roomDate, displayedComponents: .date)
            DatePicker(tr("Von", "From"), selection: $roomStart, displayedComponents: .hourAndMinute)
                .onChange(of: roomStart) { _, value in
                    if roomEnd <= value {
                        roomEnd = Calendar.current.date(byAdding: .minute, value: 50, to: value) ?? value
                    }
                }
            DatePicker(tr("Bis", "Until"), selection: $roomEnd, displayedComponents: .hourAndMinute)
            HStack(spacing: 8) {
                Image(systemName: "line.3.horizontal.decrease.circle").foregroundStyle(Theme.textTertiary)
                TextField(tr("Filter (z. B. 2. Stock, E-)", "Filter (e.g. floor, prefix)"), text: $roomFilter)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(nested))

            let validRange = clockNumber(roomStart) < clockNumber(roomEnd)
            HStack(spacing: 10) {
                Button {
                    Haptics.tap()
                    startFreeRoomScan(rooms: rooms)
                } label: {
                    HStack(spacing: 8) {
                        if scanning { ProgressView().tint(onAccent) }
                        Text(scanning ? tr("Prüfe … \(scanDone)/\(scanTotal)", "Checking… \(scanDone)/\(scanTotal)") : tr("Freie Räume suchen", "Find free rooms"))
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(onAccent)
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(Capsule().fill(accent.opacity(validRange && !rooms.isEmpty && !scanning ? 1 : 0.45)))
                }.buttonStyle(.plain).disabled(!validRange || rooms.isEmpty || scanning)
                if scanning {
                    Button(tr("Stopp", "Stop")) { scanTask?.cancel(); scanning = false }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.cancelled)
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .background(Capsule().fill(Theme.cancelled.opacity(0.14)))
                        .buttonStyle(.plain)
                }
            }
            if !validRange {
                Text(tr("Die Endzeit muss nach der Startzeit liegen.", "End time must be after start time."))
                    .font(.caption).foregroundStyle(Theme.cancelled)
            }
        }.schulpultCard()

        if loading && rooms.isEmpty {
            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 20)
        } else if rooms.isEmpty {
            Text(tr("Keine Räume verfügbar. Deine Schule gibt die Raumliste eventuell nicht frei.", "No rooms available. Your school may not share the room list."))
                .font(.subheadline).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
        }

        if let scanError {
            Text(scanError).font(.subheadline).foregroundStyle(Theme.cancelled).frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
        }

        if let scanTruncatedFrom {
            Text(tr("Es wurden die ersten \(MasterData.limit) von \(scanTruncatedFrom) passenden Räumen geprüft. Filter verfeinern für gezieltere Ergebnisse.",
                    "Checked the first \(MasterData.limit) of \(scanTruncatedFrom) matching rooms. Refine the filter for more targeted results."))
                .font(.caption).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity, alignment: .leading).schulpultCard(padding: 12)
        }

        if let scanWarning {
            Label(scanWarning, systemImage: "exclamationmark.triangle")
                .font(.caption.weight(.semibold)).foregroundStyle(Theme.substitution)
                .frame(maxWidth: .infinity, alignment: .leading).schulpultCard(padding: 12)
        }

        if scanRan && scanError == nil {
            HStack {
                Text(tr("Ergebnis", "Results")).font(.title3.weight(.bold)).foregroundStyle(Theme.textPrimary)
                Spacer()
                Text(tr("\(freeRooms.count) frei", "\(freeRooms.count) free"))
                    .font(.caption.weight(.bold)).foregroundStyle(Theme.success)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Capsule().fill(Theme.success.opacity(0.14)))
            }
            if freeRooms.isEmpty && !scanning {
                Text(tr("In diesem Zeitraum wurde kein freier Raum gefunden.", "No free room found in this time window."))
                    .font(.subheadline).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(freeRooms.enumerated()), id: \.element.id) { index, room in
                        NavigationLink {
                            EntityPlanView(client: client, language: language, entity: room, kind: .room)
                        } label: {
                            HStack(spacing: 12) {
                                IconTile(symbol: "door.left.hand.open", color: Theme.success)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(room.title).font(.headline).foregroundStyle(Theme.textPrimary)
                                    if !room.longName.isEmpty {
                                        Text(room.name).font(.caption).foregroundStyle(Theme.textSecondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                            }.padding(.horizontal, 14).padding(.vertical, 11).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        if index < freeRooms.count - 1 { Divider().overlay(border).padding(.leading, 62) }
                    }
                }
                .background(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).fill(surface))
                .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).stroke(border, lineWidth: 1))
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
        let schoolClient = client
        scanTask = Task {
            var found: [UntisEntity] = []
            var failures = 0
            let batchSize = 6
            for chunkStart in stride(from: 0, to: candidates.count, by: batchSize) {
                if Task.isCancelled { break }
                let slice = Array(candidates[chunkStart..<min(chunkStart + batchSize, candidates.count)])
                await withTaskGroup(of: (UntisEntity, Bool?).self) { group in
                    for room in slice {
                        group.addTask {
                            do {
                                let lessons = try await schoolClient.timetable(from: day, through: day, element: room)
                                return (room, MasterData.isRoomFree(lessons: lessons, date: day, startTime: start, endTime: end))
                            } catch {
                                return (room, nil)
                            }
                        }
                    }
                    for await (room, isFree) in group {
                        if Task.isCancelled {
                            group.cancelAll()
                            break
                        }
                        scanDone += 1
                        if let isFree {
                            if isFree { found.append(room) }
                        } else {
                            failures += 1
                        }
                    }
                }
                freeRooms = found.sorted { $0.name.lowercased() < $1.name.lowercased() }
            }
            if !Task.isCancelled {
                if failures == candidates.count {
                    scanError = candidates.count <= 2
                        ? tr("Der Raumplan konnte nicht geladen werden.", "Could not load the room timetable.")
                        : tr("Raumpläne werden von deiner Schule nicht freigegeben.", "Room timetables are not shared by your school.")
                } else if failures > 0 {
                    scanWarning = tr("\(failures) von \(candidates.count) Räumen konnten nicht geprüft werden.",
                                     "\(failures) of \(candidates.count) rooms could not be checked.")
                }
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
        case .teacher: return accent
        case .klasse: return Theme.homework
        case .room: return Theme.teal
        case .subject: return Theme.success
        }
    }
}

/// Wochenplan einer Stammdaten-Einheit (nur Anzeige) im Schulpult-Kartenstil.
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
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    IconButton(symbol: "chevron.left", label: tr("Vorherige Woche", "Previous week")) { move(-1) }
                    Spacer()
                    Text(weekLabel).font(.headline).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    IconButton(symbol: "chevron.right", label: tr("Nächste Woche", "Next week")) { move(1) }
                }.disabled(loading).schulpultCard(padding: 8)

                if loading { ProgressView().frame(maxWidth: .infinity).padding(.vertical, 24) }
                if let failure {
                    Text(failure).font(.subheadline).foregroundStyle(Theme.cancelled).frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
                }
                if !loading && failure == nil && lessons.isEmpty {
                    Text(tr("Keine Stunden in dieser Woche.", "No lessons this week."))
                        .font(.subheadline).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
                }
                ForEach(Array(Set(lessons.map(\.date))).sorted(), id: \.self) { date in
                    let dayLessons = lessons.filter { $0.date == date }.sorted { ($0.startTime, $0.endTime) < ($1.startTime, $1.endTime) }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(dayLabel(date)).font(.subheadline.weight(.bold)).foregroundStyle(Theme.textSecondary).padding(.horizontal, 4)
                        ForEach(Array(dayLessons.enumerated()), id: \.offset) { _, lesson in
                            let cancelled = lesson.code == "cancelled"
                            let tint = SubjectTint(lesson.subject)
                            let bar = cancelled ? Theme.cancelled : (Theme.status(lesson.code) ?? tint.stripe)
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(time(lesson.startTime)).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                                    Text(time(lesson.endTime)).font(.caption.monospacedDigit()).foregroundStyle(Theme.textTertiary)
                                }.frame(width: 48, alignment: .trailing)
                                RoundedRectangle(cornerRadius: 2).fill(bar).frame(width: 4, height: 38)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(lesson.subject.isEmpty ? tr("Unterricht", "Lesson") : lesson.subject)
                                        .font(.headline).strikethrough(cancelled)
                                        .foregroundStyle(cancelled ? Theme.cancelled : Theme.textPrimary)
                                    let details = [kind == .room ? "" : lesson.room, kind == .teacher ? "" : lesson.teacher].filter { !$0.isEmpty }.joined(separator: " · ")
                                    if !details.isEmpty { Text(details).font(.subheadline).foregroundStyle(Theme.textSecondary) }
                                    if cancelled { Text(tr("Entfallen", "Cancelled")).font(.caption.weight(.semibold)).foregroundStyle(Theme.cancelled) }
                                    else if lesson.code == "irregular" { Text(tr("Geändert", "Changed")).font(.caption.weight(.semibold)).foregroundStyle(Theme.substitution) }
                                }
                                Spacer(minLength: 0)
                            }.schulpultCard(padding: 12)
                        }
                    }
                }
            }
            .padding(Theme.pagePadding)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .canvasBackground()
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
        Haptics.tap()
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
    private static func number(_ date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return (parts.year ?? 0) * 10000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
    }
    private static func monday(_ date: Date) -> Date {
        var calendar = Calendar.current; calendar.firstWeekday = 2; calendar.minimumDaysInFirstWeek = 4
        return calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }
}
