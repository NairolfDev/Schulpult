import SwiftUI

/// Markierung oben rechts auf einer Stunden-Kachel.
enum LessonBadge {
    case cancelled, substitution, exam, homework

    var symbol: String {
        switch self {
        case .cancelled: return "nosign"
        case .substitution: return "arrow.left.arrow.right"
        case .exam: return "star.fill"
        case .homework: return "pencil.and.list.clipboard"
        }
    }

    func color(_ paint: LookPaint) -> Color {
        switch self {
        case .cancelled: return paint.cancelled
        case .substitution: return paint.substitution
        case .exam: return paint.exam
        case .homework: return paint.homework
        }
    }

    func word(_ language: String) -> String {
        let en = language == "en"
        switch self {
        case .cancelled: return en ? "cancelled" : "entfällt"
        case .substitution: return en ? "changed" : "geändert"
        case .exam: return en ? "exam" : "Prüfung"
        case .homework: return en ? "homework due" : "Hausübung"
        }
    }

    /// Für die schmalen Kacheln des Wochenrasters, mit Trennstelle.
    func shortWord(_ language: String) -> String {
        let en = language == "en"
        switch self {
        case .cancelled: return en ? "off" : "ent\u{00AD}fällt"
        case .substitution: return en ? "Subst." : "Suppl."
        case .exam: return en ? "Exam" : "Test"
        case .homework: return en ? "HW" : "HÜ"
        }
    }

    static func badge(for lesson: SchoolLesson, exam: Bool, homework: Bool) -> LessonBadge? {
        if lesson.code == "cancelled" { return .cancelled }
        if exam { return .exam }
        if lesson.code == "irregular" { return .substitution }
        if homework { return .homework }
        return nil
    }
}

struct BadgeDot: View {
    let badge: LessonBadge
    var size: CGFloat = 20
    var body: some View {
        Image(systemName: badge.symbol).font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(Theme.canvas)
            .frame(width: size, height: size).background(Circle().fill(badge.color(Theme.paint)))
    }
}

/// Gemeinsame Daten der Wochen- und Tagesansicht.
struct TimetableContext {
    var language: String
    var longTeacher: Bool
    var dimPast: Bool
    var periods: Bool
    var grid: [TimegridSlot]
    var names: [String: String]
    var badge: (SchoolLesson) -> LessonBadge?
    var hasExam: (SchoolLesson) -> Bool = { _ in false }
    var hasHomework: (SchoolLesson) -> Bool = { _ in false }

    func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    func longName(_ lesson: SchoolLesson) -> String {
        if let name = names[lesson.subject], !name.isEmpty { return name }
        return lesson.subject.isEmpty ? tr("Unterricht", "Lesson") : lesson.subject
    }
}

enum TimetableClock {
    static func now() -> (day: Int, time: Int) {
        let now = Date()
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: now)
        return ((c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0), (c.hour ?? 0) * 100 + (c.minute ?? 0))
    }

    static func minutes(_ time: Int) -> Int { DisplayOptions.minutes(time) }

    static func dayNumber(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }

    /// 0 = Montag … 6 = Sonntag.
    static func isoWeekdayIndex(_ date: Date) -> Int {
        let weekday = Calendar.current.component(.weekday, from: date)
        return (weekday + 5) % 7
    }
}

/// Wochenraster: Zeitspalte, Tageskopf (heute gefüllt), Kacheln, Jetzt-Linie.
struct WeekGridView: View {
    let lessons: [SchoolLesson]
    let week: Date
    let context: TimetableContext
    let onSelect: (SchoolLesson) -> Void
    private static let timeWidth: CGFloat = 46
    private let perMinute: CGFloat = 1.25
    private var timeWidth: CGFloat { Self.timeWidth }

    private var days: [Date] { Self.days(lessons, week: week) }

    /// Montag bis Freitag, das Wochenende nur mit Unterricht.
    private static func days(_ lessons: [SchoolLesson], week: Date) -> [Date] {
        let calendar = Calendar.current
        let all = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: week) }
        let used = Set(lessons.map(\.date))
        return all.enumerated().filter { $0.offset < 5 || used.contains(TimetableClock.dayNumber($0.element)) }.map(\.element)
    }

    private static func columnWidth(_ width: CGFloat, days: Int) -> CGFloat {
        max((width - timeWidth - 8) / CGFloat(max(days, 1)), 20)
    }

    /// Ob gleichzeitige Stunden nebeneinander lesbar bleiben; sonst zeigt der Plan den Tag.
    static func fits(_ lessons: [SchoolLesson], week: Date, width: CGFloat, lane: CGFloat) -> Bool {
        (columnWidth(width, days: days(lessons, week: week).count) - 4) / CGFloat(WeekLanes.most(lessons)) >= lane
    }

    private var range: (start: Int, end: Int) {
        let start = lessons.map { TimetableClock.minutes($0.startTime) }.min() ?? 480
        let end = lessons.map { TimetableClock.minutes($0.endTime) }.max() ?? 900
        return (start / 30 * 30, max(end, start + 60))
    }

    var body: some View {
        GeometryReader { geo in
            let colWidth = Self.columnWidth(geo.size.width, days: days.count)
            VStack(spacing: 0) {
                header(colWidth: colWidth)
                if Theme.paint.look == .linie { Rectangle().fill(Theme.border).frame(height: 1) }
                ScrollView { grid(colWidth: colWidth).padding(.top, 8).padding(.bottom, 24) }
            }
        }
    }

    // MARK: Tageskopf

    private func header(colWidth: CGFloat) -> some View {
        let today = TimetableClock.dayNumber(Date())
        return HStack(spacing: 0) {
            Color.clear.frame(width: timeWidth, height: 1)
            ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                dayHead(day, isToday: TimetableClock.dayNumber(day) == today).frame(width: colWidth)
            }
        }.padding(.vertical, 8)
    }

    private func dayHead(_ day: Date, isToday: Bool) -> some View {
        let paint = Theme.paint
        let locale = Locale(identifier: context.language == "en" ? "en" : "de")
        let short = context.language == "en" ? ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"] : ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
        let fill = !isToday ? Color.clear : (paint.look == .heft ? paint.note : paint.text1)
        let ink = !isToday ? paint.text1 : (paint.look == .heft ? paint.onNote : paint.canvas)
        let number = Calendar.current.component(.day, from: day)
        return HStack(spacing: 3) {
            Text(short[TimetableClock.isoWeekdayIndex(day)]).font(paint.text(15, 800, relativeTo: .subheadline))
            Text("\(number).").font(paint.text(15, relativeTo: .subheadline))
        }
        .lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(ink)
        .padding(.horizontal, 5).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: paint.look == .block ? 10 : 4).fill(fill))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale)) + (isToday ? context.tr(", heute", ", today") : ""))
    }

    // MARK: Raster

    private func grid(colWidth: CGFloat) -> some View {
        let (start, end) = range
        let height = CGFloat(end - start) * perMinute
        let gridWidth = colWidth * CGFloat(days.count)
        let (today, time) = TimetableClock.now()
        let nowY: CGFloat? = (start...end).contains(TimetableClock.minutes(time)) ? CGFloat(TimetableClock.minutes(time) - start) * perMinute : nil
        return ZStack(alignment: .topLeading) {
            Color.clear.frame(width: timeWidth + gridWidth + 8, height: height + 8)
            hourLines(start: start, end: end, width: gridWidth)
            times(start: start)
            ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                column(TimetableClock.dayNumber(day), x: timeWidth + colWidth * CGFloat(index) + inset, width: colWidth - 2 * inset, start: start, today: today, time: time)
            }
            // Aktuelle Uhrzeit in der heutigen Spalte
            if let nowY, let column = days.firstIndex(where: { TimetableClock.dayNumber($0) == today }) {
                ZStack(alignment: .leading) {
                    Rectangle().fill(Theme.cancelled).frame(width: colWidth, height: 2)
                    Circle().fill(Theme.cancelled).frame(width: 8, height: 8).offset(x: -4)
                }
                .offset(x: timeWidth + colWidth * CGFloat(column), y: nowY - 4).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }

    /// Das Karo im Schulheft braucht keine eigenen Stundenlinien.
    @ViewBuilder private func hourLines(start: Int, end: Int, width: CGFloat) -> some View {
        if Theme.paint.look != .heft {
            ForEach(Array(stride(from: ((start + 59) / 60) * 60, through: end, by: 60)), id: \.self) { minute in
                Rectangle().fill(Theme.nested).frame(width: width, height: 1)
                    .offset(x: timeWidth, y: CGFloat(minute - start) * perMinute).allowsHitTesting(false)
            }
        }
    }

    private func times(start: Int) -> some View {
        let starts = Array(Set(lessons.map(\.startTime))).sorted()
        return ForEach(Array(timeLabels(starts: starts, start: start).enumerated()), id: \.offset) { _, entry in
            Text(entry.text).font(Theme.font(.caption).monospacedDigit()).foregroundStyle(Theme.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.5)
                .frame(width: timeWidth - 6, alignment: .trailing).offset(x: 0, y: entry.y)
        }
    }

    /// Kacheln eines Tages; gleichzeitige Stunden teilen sich die Breite.
    private func column(_ day: Int, x: CGFloat, width: CGFloat, start: Int, today: Int, time: Int) -> some View {
        ForEach(Array(WeekLanes.layout(lessons.filter { $0.date == day }).enumerated()), id: \.offset) { _, item in
            let lesson = item.lesson
            let from = TimetableClock.minutes(lesson.startTime)
            let height = max(CGFloat(TimetableClock.minutes(lesson.endTime) - from) * perMinute - gap, 18)
            let lane = width / CGFloat(item.lanes)
            LessonTile(paint: Theme.paint, lesson: lesson, context: context,
                       current: day == today && lesson.startTime <= time && time < lesson.endTime && lesson.code != "cancelled",
                       past: context.dimPast && DisplayOptions.isPast(lesson, today: today, time: time), narrow: lane < 46)
                .frame(width: max(lane - (item.lanes > 1 ? 2 : 0), 12), height: height)
                .offset(x: x + lane * CGFloat(item.lane), y: CGFloat(from - start) * perMinute)
                .onTapGesture { Haptics.tap(); onSelect(lesson) }
        }
    }

    /// Die Linie läuft durch, Hefte liegen mit Abstand, Farbflächen stoßen aneinander.
    private var gap: CGFloat { Theme.paint.look == .heft ? 4 : 0 }
    private var inset: CGFloat { Theme.paint.look == .block ? 0 : 2 }

    private func timeLabels(starts: [Int], start: Int) -> [(text: String, y: CGFloat)] {
        var result: [(text: String, y: CGFloat)] = []
        var last: CGFloat = -100
        for time in starts {
            let y = CGFloat(TimetableClock.minutes(time) - start) * perMinute
            guard y - last >= 17 else { continue }
            last = y
            var text = Theme.clock(time)
            if context.periods, let lesson = lessons.first(where: { $0.startTime == time }), let period = DisplayOptions.periodLabel(lesson, grid: context.grid) {
                text = period
            }
            result.append((text: text, y: y + 2))
        }
        return result
    }
}

/// Legende: Status, Aktuelle Stunde, Jetzt-Linie und Fächer der Woche.
struct LegendPanel: View {
    let language: String
    let subjects: [(String, String)]
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(tr("Legende", "Legend"), systemImage: "paintpalette").font(Theme.font(.title3, .bold)).foregroundStyle(Theme.textPrimary)
            section(tr("Status", "Status"))
            entry(.cancelled, tr("Entfall", "Cancelled"))
            entry(.substitution, tr("Vertretung, Raumänderung", "Substitution, room change"))
            entry(.exam, tr("Prüfung", "Exam"))
            entry(.homework, tr("Hausübung fällig", "Homework due"))
            current
            HStack(spacing: 10) {
                Rectangle().fill(Theme.cancelled).frame(width: 30, height: 2)
                Text(tr("Aktuelle Uhrzeit", "Current time")).foregroundStyle(Theme.textPrimary)
            }
            if !subjects.isEmpty {
                section(tr("Fächer diese Woche", "Subjects this week")).padding(.top, 4)
                ForEach(subjects, id: \.0) { code, name in subject(code, name) }
            }
        }
        .font(Theme.font(.subheadline))
        .frame(maxWidth: .infinity, alignment: .leading)
        .schulpultCard()
    }

    private func section(_ text: String) -> some View {
        Text(text).font(Theme.font(.subheadline, .semibold)).foregroundStyle(Theme.textSecondary)
    }

    /// Kennzeichen der laufenden Stunde, wie es die Kachel im Look trägt.
    private var current: some View {
        let paint = Theme.paint
        return HStack(spacing: 10) {
            Group {
                switch paint.look {
                case .linie: Station(fill: paint.header, ring: paint.text1, size: 18, line: 3)
                case .heft: RoundedRectangle(cornerRadius: 5).strokeBorder(paint.ruler, lineWidth: 3)
                case .block: Rectangle().strokeBorder(paint.text1, lineWidth: 4)
                }
            }.frame(width: 30, height: 18)
            Text(tr("Aktuelle Stunde", "Current lesson")).foregroundStyle(Theme.textPrimary)
        }
    }

    private func subject(_ code: String, _ name: String) -> some View {
        let color = Theme.paint.subject(code)
        return HStack(spacing: 8) {
            Text(code).font(Theme.font(.subheadline, .bold)).foregroundStyle(color.on).lineLimit(1).minimumScaleFactor(0.6)
                .padding(.horizontal, 8).padding(.vertical, 4).frame(minWidth: 52)
                .background(RoundedRectangle(cornerRadius: Theme.paint.tile).fill(color.fill))
            Text(name).font(Theme.font(.subheadline)).foregroundStyle(Theme.textPrimary).lineLimit(2)
        }
    }

    private func entry(_ badge: LessonBadge, _ text: String) -> some View {
        HStack(spacing: 10) {
            BadgeDot(badge: badge).frame(width: 30)
            Text(text).foregroundStyle(Theme.textPrimary)
        }
    }
}

/// Aufklappbare Legende für schmale Bildschirme.
struct LegendBar: View {
    let language: String
    let subjects: [(String, String)]
    @State private var open = false

    var body: some View {
        VStack(spacing: 0) {
            Button { withAnimation(.easeInOut(duration: 0.2)) { open.toggle() } } label: {
                HStack(spacing: 8) {
                    ForEach([LessonBadge.cancelled, .substitution, .exam, .homework], id: \.self) { BadgeDot(badge: $0, size: 18) }
                    Text(language == "en" ? "Legend" : "Legende").font(Theme.font(.headline)).foregroundStyle(Theme.textPrimary).padding(.leading, 6)
                    Spacer()
                    Image(systemName: open ? "chevron.down" : "chevron.up").foregroundStyle(Theme.textSecondary)
                }.padding(.horizontal, 20).frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if open {
                ScrollView { LegendPanel(language: language, subjects: subjects).padding(.horizontal, 16).padding(.bottom, 12) }.frame(maxHeight: 320)
            }
        }
        .background(Theme.surface)
        .overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) }
    }
}

/// Stunden-Details als Bottom-Sheet bzw. Dialog.
struct LessonDetailSheet<Notes: View>: View {
    @Environment(\.dismiss) private var dismiss
    let lesson: SchoolLesson
    let context: TimetableContext
    @ViewBuilder let notes: () -> Notes
    @State private var showNotes = false

    private var dateText: String {
        var parts = DateComponents(); parts.year = lesson.date / 10000; parts.month = lesson.date / 100 % 100; parts.day = lesson.date % 100
        guard let date = Calendar.current.date(from: parts) else { return "" }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: context.language == "en" ? "en" : "de")
        formatter.dateFormat = "EEEE, d. MMMM"
        return formatter.string(from: date)
    }

    private var durationMinutes: Int {
        max(TimetableClock.minutes(lesson.endTime) - TimetableClock.minutes(lesson.startTime), 0)
    }

    var body: some View {
        let cancelled = lesson.code == "cancelled"
        let showExam = context.hasExam(lesson) || context.badge(lesson) == .exam
        let showHomework = context.hasHomework(lesson) || context.badge(lesson) == .homework
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                cover
                VStack(alignment: .leading, spacing: 14) {
                    let durationLabel = durationMinutes >= 85
                        ? "\(durationMinutes) min · " + context.tr("Doppelstunde", "Double lesson")
                        : "\(durationMinutes) min"
                    let timeSubtitle = durationMinutes > 0 ? "\(dateText) · \(durationLabel)" : dateText
                    row("clock", "\(Theme.clock(lesson.startTime))–\(Theme.clock(lesson.endTime))", timeSubtitle)
                    if !lesson.room.isEmpty { row("mappin.and.ellipse", lesson.room, context.tr("Raum", "Room")) }
                    if !lesson.teacher.isEmpty { row("person", DisplayOptions.teacher(lesson, long: true), context.tr("Lehrkraft", "Teacher")) }
                    if cancelled { row("nosign", context.tr("Entfall", "Cancelled"), nil, Theme.cancelled) }
                    else if lesson.code == "irregular" { row("arrow.left.arrow.right", context.tr("Vertretung oder Änderung", "Substitution or change"), nil, Theme.substitution) }
                    if showExam { row("star.fill", context.tr("Prüfung", "Exam"), nil, Theme.exam) }
                    if showHomework { row("pencil.and.list.clipboard", context.tr("Hausübung fällig", "Homework due"), nil, Theme.homework) }
                }.schulpultCard()
                LessonExtraView(lesson: lesson, language: context.language)
                Button { showNotes = true } label: {
                    Label(context.tr("Notizen zur Stunde", "Lesson notes"), systemImage: "square.and.pencil").mainButton()
                }.buttonStyle(.plain)
            }.padding(20)
        }
        .canvasBackground()
        .sheet(isPresented: $showNotes) { notes() }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// Kopf in Fachfarbe: Einband im Schulheft, sonst eine Fläche.
    private var cover: some View {
        let paint = Theme.paint, color = paint.subject(lesson.subject)
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(lesson.subject.isEmpty ? "–" : lesson.subject).font(paint.title(32, relativeTo: .largeTitle))
                    .strikethrough(lesson.code == "cancelled").lineLimit(2).minimumScaleFactor(0.6)
                Text(context.longName(lesson)).font(paint.text(19, 700, relativeTo: .title3)).lineLimit(4)
            }
            Spacer(minLength: 0)
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(context.tr("Schließen", "Close"))
        }
        .foregroundStyle(color.on)
        .padding(.leading, paint.look == .heft ? 36 : 18).padding(.trailing, 8).padding(.vertical, 14)
        .background {
            if paint.look == .heft { NotebookCover(color: color) } else { Theme.card.fill(color.fill) }
        }
        .padding(.trailing, paint.look == .heft ? 5 : 0)
    }

    private func row(_ symbol: String, _ title: String, _ subtitle: String?, _ color: Color? = nil) -> some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, color: color)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(Theme.font(.headline)).foregroundStyle(Theme.textPrimary)
                if let subtitle, !subtitle.isEmpty { Text(subtitle).font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary) }
            }
            Spacer(minLength: 0)
        }
    }
}

/// Der Stundenplan-Bildschirm: Titel mit KW, Pfeile, Woche/Tag, Raster oder Liste, Legende (Handy unten, breit rechts).
struct TimetableScreen<Notes: View>: View {
    /// Schmaler ist eine Stunde im Raster nicht mehr lesbar; wächst mit der Schrift.
    @ScaledMetric private var laneWidth: CGFloat = 30
    let lessons: [SchoolLesson]
    let week: Date
    let context: TimetableContext
    let wide: Bool
    let showLegend: Bool
    let state: LoadState
    let message: String
    let savedAt: Date?
    let onMove: (Int) -> Void
    let onToday: () -> Void
    let onSearch: () -> Void
    let onFilter: () -> Void
    let onRefresh: () -> Void
    @ViewBuilder let notes: (SchoolLesson) -> Notes
    @State private var dayMode = false
    @State private var selectedDay = 0
    @State private var detail: SchoolLesson?

    private var calendar: Calendar { var c = Calendar(identifier: .iso8601); c.firstWeekday = 2; return c }
    private var weekDays: [Date] { (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: week) } }
    /// Montag bis Freitag; Samstag und Sonntag nur mit Unterricht oder wenn gerade gewählt.
    private var shownDays: [Date] {
        weekDays.enumerated().filter { index, day in
            let number = TimetableClock.dayNumber(day)
            return index < 5 || number == activeDay || lessons.contains { $0.date == number }
        }.map(\.element)
    }
    private var title: String {
        let kw = calendar.component(.weekOfYear, from: week)
        let end = calendar.date(byAdding: .day, value: 4, to: week) ?? week
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: context.language == "en" ? "en" : "de")
        formatter.dateFormat = "d. MMM"
        let sameMonth = calendar.component(.month, from: week) == calendar.component(.month, from: end)
        let rangeText = sameMonth
            ? "\(calendar.component(.day, from: week)).–\(formatter.string(from: end))"
            : "\(formatter.string(from: week)) – \(formatter.string(from: end))"
        let label = "\(context.tr("KW", "Wk")) \(kw) · \(rangeText)"
        guard state == .content, let savedAt else { return label }
        return label + " · " + context.tr("Stand", "Updated") + " " + standText(savedAt)
    }
    private var subjects: [(String, String)] {
        let codes = Array(Set(lessons.map(\.subject).filter { !$0.isEmpty })).sorted()
        return codes.map { ($0, context.names[$0] ?? "") }
    }
    private var activeDay: Int {
        if selectedDay != 0, weekDays.contains(where: { TimetableClock.dayNumber($0) == selectedDay }) { return selectedDay }
        let today = TimetableClock.dayNumber(Date())
        return weekDays.contains(where: { TimetableClock.dayNumber($0) == today }) ? today : TimetableClock.dayNumber(week)
    }

    var body: some View {
        let main = VStack(spacing: 0) {
            header
            if state != .firstLoad, state != .content {
                LoadNotice(state: state, message: message, savedAt: savedAt, language: context.language, retry: onRefresh)
                    .padding(Theme.insets(vertical: 6))
            }
            content
        }
        Group {
            if wide {
                HStack(alignment: .top, spacing: 16) {
                    main
                    ScrollView { if showLegend { LegendPanel(language: context.language, subjects: subjects) } }
                        .frame(width: 300).padding(.trailing, 16).padding(.top, 8)
                }
            } else {
                VStack(spacing: 0) {
                    main
                    if showLegend && !lessons.isEmpty { LegendBar(language: context.language, subjects: subjects) }
                }
            }
        }
        .canvasBackground()
        .sheet(item: $detail) { lesson in
            LessonDetailSheet(lesson: lesson, context: context) { notes(lesson) }
        }
    }

    @ViewBuilder private var content: some View {
        if state == .firstLoad {
            ScrollView { PlaceholderRows(rows: 5, language: context.language).padding(Theme.pageInsets) }
        } else if state == .failed || state == .forbidden {
            Spacer(minLength: 0)
        } else if lessons.isEmpty {
            NoLessons(text: context.tr("Für diese Woche sind keine Stunden vorhanden.", "There are no lessons for this week."), context: context)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            GeometryReader { geo in
                if dayMode {
                    dayView
                } else if WeekGridView.fits(lessons, week: week, width: geo.size.width, lane: laneWidth) {
                    WeekGridView(lessons: lessons, week: week, context: context) { detail = $0 }
                } else {
                    VStack(spacing: 0) {
                        Text(context.tr("Für gleichzeitige Stunden nebeneinander ist hier zu wenig Platz, deshalb siehst du den Tag.",
                                        "There is not enough room here for lessons side by side, so you see the day."))
                            .font(Theme.font(.footnote)).foregroundStyle(Theme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(Theme.insets(vertical: 8))
                        dayView
                    }
                }
            }
        }
    }

    private var dayView: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            let (today, time) = TimetableClock.now()
            let shown = lessons.filter { $0.date == activeDay }.sorted { ($0.startTime, $0.endTime, $0.subject) < ($1.startTime, $1.endTime, $1.subject) }
            ScrollView {
                VStack(spacing: 16) {
                    dayPicker
                    if shown.isEmpty {
                        NoLessons(text: "", context: context).padding(.vertical, 48)
                    } else {
                        DayLessons(paint: Theme.paint, lessons: shown, context: context, today: today, time: time, detailed: true,
                                   insets: Theme.insets()) { detail = $0 }
                    }
                }.padding(.vertical, 12)
            }
        }
    }

    private var dayPicker: some View {
        let locale = Locale(identifier: context.language == "en" ? "en" : "de")
        return HStack(spacing: 4) {
            ForEach(Array(shownDays.enumerated()), id: \.offset) { _, day in
                let number = TimetableClock.dayNumber(day)
                Button { Haptics.tap(); selectedDay = number } label: {
                    VStack(spacing: 0) {
                        Text(day.formatted(.dateTime.weekday(.abbreviated).locale(locale))).font(Theme.font(.caption, .bold))
                        Text("\(calendar.component(.day, from: day))").font(Theme.font(.headline, .bold))
                    }
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundStyle(number == activeDay ? Theme.onAccent : Theme.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Theme.control.fill(number == activeDay ? Theme.accent : Color.clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale)))
                .accessibilityAddTraits(number == activeDay ? .isSelected : [])
            }
        }.padding(Theme.insets())
    }

    private var header: some View {
        let ink = Theme.onHeader
        return ScreenHeader(title: context.tr("Stundenplan", "Timetable"), subtitle: title) {
            HStack(spacing: 0) {
                IconButton(symbol: "chevron.left", label: context.tr("Vorherige Woche", "Previous week"), color: ink) { onMove(-1) }
                IconButton(symbol: "chevron.right", label: context.tr("Nächste Woche", "Next week"), color: ink) { onMove(1) }
                IconButton(symbol: dayMode ? "rectangle.split.3x1" : "list.bullet",
                           label: dayMode ? context.tr("Wochenansicht", "Week view") : context.tr("Tagesansicht", "Day view"), color: ink) { dayMode.toggle() }
                Menu {
                    Button(context.tr("Heute", "Today"), systemImage: "calendar", action: onToday)
                    Button(context.tr("Aktualisieren", "Refresh"), systemImage: "arrow.clockwise", action: onRefresh)
                    Button(context.tr("Suche", "Search"), systemImage: "magnifyingglass", action: onSearch)
                    Button(context.tr("Suche & Räume", "Search & rooms"), systemImage: "person.2.crop.square.stack", action: onFilter)
                } label: {
                    Image(systemName: "ellipsis").rotationEffect(.degrees(90)).font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(ink).frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel(context.tr("Mehr", "More"))
            }
        }
    }
}

/// Leerer Tag oder leere Woche.
private struct NoLessons: View {
    let text: String
    let context: TimetableContext

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "calendar").font(.largeTitle).foregroundStyle(Theme.textSecondary).accessibilityHidden(true)
            Text(context.tr("Keine Stunden", "No lessons")).font(Theme.font(.title3, .bold)).foregroundStyle(Theme.textPrimary)
            if !text.isEmpty { Text(text).font(Theme.font(.body)).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center) }
        }.frame(maxWidth: .infinity).padding(.horizontal, 24)
    }
}
