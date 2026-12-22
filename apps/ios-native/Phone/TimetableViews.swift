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

    var color: Color {
        switch self {
        case .cancelled: return Theme.cancelled
        case .substitution: return Theme.substitution
        case .exam: return Theme.exam
        case .homework: return Theme.homework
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
        Image(systemName: badge.symbol).font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(.white)
            .frame(width: size, height: size).background(Circle().fill(badge.color))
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
    func details(_ lesson: SchoolLesson) -> String {
        [lesson.room, DisplayOptions.teacher(lesson, long: longTeacher)].filter { !$0.isEmpty }.joined(separator: " · ")
    }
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

    static func minutes(_ time: Int) -> Int { time / 100 * 60 + time % 100 }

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

/// Wochenraster: Zeitspalte, Tageskopf (heute als blaue Pille), Kacheln mit Fachbalken, Jetzt-Linie.
struct WeekGridView: View {
    let lessons: [SchoolLesson]
    let week: Date
    let context: TimetableContext
    let onSelect: (SchoolLesson) -> Void
    private let timeWidth: CGFloat = 46
    private let perMinute: CGFloat = 1.25

    private var days: [Date] {
        let calendar = Calendar.current
        let all = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: week) }
        let used = Set(lessons.map(\.date))
        return all.enumerated().filter { $0.offset < 5 || used.contains(TimetableClock.dayNumber($0.element)) }.map(\.element)
    }

    private var range: (start: Int, end: Int) {
        let start = lessons.map { TimetableClock.minutes($0.startTime) }.min() ?? 480
        let end = lessons.map { TimetableClock.minutes($0.endTime) }.max() ?? 900
        return (start / 30 * 30, max(end, start + 60))
    }

    var body: some View {
        GeometryReader { geo in
            let columns = CGFloat(max(days.count, 1))
            let colWidth = max((geo.size.width - timeWidth - 8) / columns, 20)
            VStack(spacing: 0) {
                header(colWidth: colWidth)
                Divider().overlay(Theme.border)
                ScrollView { grid(colWidth: colWidth).padding(.bottom, 24) }
            }
        }
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance

    private func header(colWidth: CGFloat) -> some View {
        let today = TimetableClock.dayNumber(Date())
        let accent = Theme.accent(key: appearance.accentKey, dark: colorScheme == .dark)
        let weekdays = context.language == "en" ? ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"] : ["MO", "DI", "MI", "DO", "FR", "SA", "SO"]
        let fullLocale = Locale(identifier: context.language == "en" ? "en" : "de")
        return HStack(spacing: 0) {
            Color.clear.frame(width: timeWidth, height: 1)
            ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                let isToday = TimetableClock.dayNumber(day) == today
                let weekday = weekdays[TimetableClock.isoWeekdayIndex(day)]
                let spoken = day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(fullLocale))
                    + (isToday ? (context.language == "en" ? ", today" : ", heute") : "")
                VStack(spacing: 4) {
                    Text(weekday).font(.caption.weight(.bold)).foregroundStyle(isToday ? accent : Theme.textTertiary)
                    PillLabel(text: Self.short(day), selected: isToday).scaleEffect(colWidth < 62 ? 0.85 : 1)
                }
                .frame(width: colWidth)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
            }
        }.padding(.vertical, 8)
    }

    private static func short(_ day: Date) -> String {
        let c = Calendar.current.dateComponents([.day, .month], from: day)
        return "\(c.day ?? 0).\(c.month ?? 0)."
    }

    private func grid(colWidth: CGFloat) -> some View {
        let (start, end) = range
        let height = CGFloat(end - start) * perMinute
        let gridWidth = colWidth * CGFloat(days.count)
        let (today, time) = TimetableClock.now()
        let starts = Dictionary(grouping: lessons, by: \.startTime).keys.sorted()
        let slots = emptySlotRanges
        let nested = Theme.nested(dark: colorScheme == .dark, amoled: appearance.amoled)
        let border = Theme.border(dark: colorScheme == .dark, amoled: appearance.amoled)
        let hourMarks = Array(stride(from: ((start + 59) / 60) * 60, through: end, by: 60))
        return ZStack(alignment: .topLeading) {
            Color.clear.frame(width: timeWidth + gridWidth + 8, height: height + 8)
            // Dezente Stundenlinien für bessere Orientierung im Raster
            ForEach(hourMarks, id: \.self) { minute in
                let y = CGFloat(minute - start) * perMinute
                Rectangle().fill(border.opacity(0.55)).frame(width: gridWidth, height: 1)
                    .offset(x: timeWidth, y: y).allowsHitTesting(false)
            }
            // Dezente Platzhalter für freie Stunden (wie in de-2-timetable.png)
            ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                let number = TimetableClock.dayNumber(day)
                let dayLessons = lessons.filter { $0.date == number }
                ForEach(Array(slots.enumerated()), id: \.offset) { _, slot in
                    let occupied = dayLessons.contains {
                        TimetableClock.minutes($0.startTime) < slot.end && TimetableClock.minutes($0.endTime) > slot.start
                    }
                    if !occupied {
                        let y = CGFloat(slot.start - start) * perMinute
                        let h = CGFloat(slot.end - slot.start) * perMinute
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(nested.opacity(colorScheme == .dark ? 0.36 : 0.55))
                            .frame(width: colWidth - 4, height: max(h - 2, 16))
                            .offset(x: timeWidth + colWidth * CGFloat(index) + 2, y: y + 1)
                            .allowsHitTesting(false)
                    }
                }
            }
            // Dezente Zeitlinie hinter den Kacheln, damit Text gut lesbar bleibt
            if days.contains(where: { TimetableClock.dayNumber($0) == today }),
               TimetableClock.minutes(time) >= start, TimetableClock.minutes(time) <= end {
                let y = CGFloat(TimetableClock.minutes(time) - start) * perMinute
                Rectangle().fill(Theme.cancelled.opacity(0.22)).frame(width: gridWidth, height: 1)
                    .offset(x: timeWidth, y: y).allowsHitTesting(false)
            }
            // Zeitspalte
            ForEach(Array(timeLabels(starts: starts, start: start).enumerated()), id: \.offset) { _, entry in
                Text(entry.text).font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundStyle(Theme.textTertiary)
                    .frame(width: timeWidth - 6, alignment: .trailing).offset(x: 0, y: entry.y)
            }
            // Kacheln (mit Spaltenaufteilung bei zeitgleichen Stunden)
            ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                let number = TimetableClock.dayNumber(day)
                let placed = Self.layoutLanes(lessons.filter { $0.date == number })
                ForEach(Array(placed.enumerated()), id: \.offset) { _, item in
                    let lesson = item.lesson
                    let y = CGFloat(TimetableClock.minutes(lesson.startTime) - start) * perMinute
                    let h = CGFloat(TimetableClock.minutes(lesson.endTime) - TimetableClock.minutes(lesson.startTime)) * perMinute
                    let isCurrent = number == today && lesson.startTime <= time && time < lesson.endTime && lesson.code != "cancelled"
                    let laneWidth = (colWidth - 4) / CGFloat(item.lanes)
                    let x = timeWidth + colWidth * CGFloat(index) + 2 + laneWidth * CGFloat(item.lane)
                    LessonTile(lesson: lesson, context: context, height: max(h - 2, 18), current: isCurrent,
                               past: context.dimPast && DisplayOptions.isPast(lesson, today: today, time: time))
                        .frame(width: max(laneWidth - (item.lanes > 1 ? 1.5 : 0), 12), height: max(h - 2, 18))
                        .offset(x: x, y: y + 1)
                        .onTapGesture { Haptics.tap(); onSelect(lesson) }
                }
            }
            // Aktuelle Uhrzeit in der heutigen Spalte (schmal & dezent für beste Lesbarkeit)
            if let column = days.firstIndex(where: { TimetableClock.dayNumber($0) == today }),
               TimetableClock.minutes(time) >= start, TimetableClock.minutes(time) <= end {
                let y = CGFloat(TimetableClock.minutes(time) - start) * perMinute
                ZStack(alignment: .leading) {
                    Rectangle().fill(Theme.cancelled.opacity(0.88)).frame(width: colWidth, height: 1.5)
                    Circle().fill(Theme.cancelled).frame(width: 8, height: 8).offset(x: -4)
                }
                .offset(x: timeWidth + colWidth * CGFloat(column), y: y - 4).allowsHitTesting(false)
            }
        }
    }

    private var emptySlotRanges: [(start: Int, end: Int)] {
        if !context.grid.isEmpty {
            let (start, end) = range
            return context.grid.filter { $0.end > start && $0.start < end }.map { ($0.start, $0.end) }
        }
        var seen = Set<String>()
        var result: [(start: Int, end: Int)] = []
        for lesson in lessons {
            let s = TimetableClock.minutes(lesson.startTime)
            let e = TimetableClock.minutes(lesson.endTime)
            guard e > s, e - s <= 65, seen.insert("\(s)-\(e)").inserted else { continue }
            result.append((s, e))
        }
        return result.sorted { $0.start < $1.start }
    }

    private static func layoutLanes(_ dayLessons: [SchoolLesson]) -> [(lesson: SchoolLesson, lane: Int, lanes: Int)] {
        let sorted = dayLessons.sorted { ($0.startTime, $0.endTime, $0.subject) < ($1.startTime, $1.endTime, $1.subject) }
        var clusters: [[SchoolLesson]] = []
        var clusterEnd = -1
        for lesson in sorted {
            let s = TimetableClock.minutes(lesson.startTime)
            let e = TimetableClock.minutes(lesson.endTime)
            if clusters.isEmpty || s >= clusterEnd {
                clusters.append([lesson])
                clusterEnd = e
            } else {
                clusters[clusters.count - 1].append(lesson)
                clusterEnd = max(clusterEnd, e)
            }
        }
        var result: [(lesson: SchoolLesson, lane: Int, lanes: Int)] = []
        for cluster in clusters {
            var laneEnds: [Int] = []
            var assigned: [(SchoolLesson, Int)] = []
            for lesson in cluster {
                let s = TimetableClock.minutes(lesson.startTime)
                let e = TimetableClock.minutes(lesson.endTime)
                if let reuse = laneEnds.firstIndex(where: { $0 <= s }) {
                    laneEnds[reuse] = e
                    assigned.append((lesson, reuse))
                } else {
                    laneEnds.append(e)
                    assigned.append((lesson, laneEnds.count - 1))
                }
            }
            let total = max(laneEnds.count, 1)
            for (lesson, lane) in assigned { result.append((lesson, lane, total)) }
        }
        return result
    }

    private func timeLabels(starts: [Int], start: Int) -> [(text: String, y: CGFloat)] {
        var result: [(text: String, y: CGFloat)] = []
        var last: CGFloat = -100
        for time in starts {
            let y = CGFloat(TimetableClock.minutes(time) - start) * perMinute
            guard y - last >= 15 else { continue }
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

/// Eine Kachel im Raster: Fachkürzel fett, Raum, Lehrer, linker Fachbalken, heller Fachton.
struct LessonTile: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
    let lesson: SchoolLesson
    let context: TimetableContext
    let height: CGFloat
    let current: Bool
    let past: Bool

    var body: some View {
        let tint = SubjectTint(lesson.subject)
        let cancelled = lesson.code == "cancelled"
        let stripe = cancelled ? Theme.cancelled : (Theme.status(lesson.code) ?? tint.stripe)
        let badge = context.badge(lesson)
        let accent = Theme.accent(key: appearance.accentKey, dark: colorScheme == .dark)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(cancelled ? Theme.cancelled.opacity(0.10) : tint.surface)
            HStack(spacing: 0) {
                Rectangle().fill(stripe).frame(width: 3)
                VStack(alignment: .leading, spacing: 0) {
                    Text(lesson.subject.isEmpty ? "–" : lesson.subject).font(.system(size: 13, weight: .bold))
                        .strikethrough(cancelled).foregroundStyle(cancelled ? Theme.cancelled : tint.text)
                        .lineLimit(1).minimumScaleFactor(0.72)
                        .padding(.trailing, badge != nil ? 19 : 0)
                    if height >= 34, !lesson.room.isEmpty {
                        Text(lesson.room).font(.system(size: 11)).foregroundStyle(lesson.code == "irregular" ? Theme.substitution : Theme.textSecondary).lineLimit(1)
                    }
                    if height >= 50 {
                        Text(DisplayOptions.teacher(lesson, long: false)).font(.system(size: 11)).foregroundStyle(Theme.textTertiary).lineLimit(1)
                    }
                }.padding(.horizontal, 5).padding(.vertical, 3)
                Spacer(minLength: 0)
            }.clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            if let badge {
                BadgeDot(badge: badge, size: 17).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(3)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
            .stroke(current ? accent : (cancelled ? Theme.cancelled.opacity(0.7) : Color.clear), lineWidth: current ? 2 : 1))
        .opacity(past && !current ? 0.5 : 1)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(lesson.subject) \(Theme.clock(lesson.startTime))–\(Theme.clock(lesson.endTime)) \(lesson.room)")
        .accessibilityAddTraits(.isButton)
    }
}

/// Tagesansicht als Liste.
struct DayListView: View {
    let lessons: [SchoolLesson]
    let context: TimetableContext
    let onSelect: (SchoolLesson) -> Void

    var body: some View {
        let (today, time) = TimetableClock.now()
        if lessons.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "calendar").font(.largeTitle).foregroundStyle(Theme.textTertiary)
                Text(context.tr("Keine Stunden", "No lessons")).font(.headline).foregroundStyle(Theme.textPrimary)
            }.frame(maxWidth: .infinity).padding(.vertical, 48).schulpultCard()
        } else {
            VStack(spacing: 10) {
                ForEach(Array(lessons.enumerated()), id: \.offset) { _, lesson in
                    let current = lesson.date == today && lesson.startTime <= time && time < lesson.endTime && lesson.code != "cancelled"
                    Button { Haptics.tap(); onSelect(lesson) } label: {
                        LessonRow(lesson: lesson, context: context, current: current,
                                  past: context.dimPast && DisplayOptions.isPast(lesson, today: today, time: time))
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}

/// Zeile mit Zeit, Fachbalken, Langname und Raum · Lehrkraft (Start und Tagesliste).
struct LessonRow: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
    let lesson: SchoolLesson
    let context: TimetableContext
    var current = false
    var past = false
    var plain = false

    var body: some View {
        let tint = SubjectTint(lesson.subject)
        let cancelled = lesson.code == "cancelled"
        let dark = colorScheme == .dark
        let accent = Theme.accent(key: appearance.accentKey, dark: dark)
        let surface = Theme.surface(dark: dark, amoled: appearance.amoled)
        let border = Theme.border(dark: dark, amoled: appearance.amoled)
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .trailing, spacing: 2) {
                if context.periods, let period = DisplayOptions.periodLabel(lesson, grid: context.grid) {
                    Text(period).font(.subheadline.weight(.semibold))
                } else {
                    Text(Theme.clock(lesson.startTime)).font(.subheadline.weight(.semibold).monospacedDigit())
                    Text(Theme.clock(lesson.endTime)).font(.caption.monospacedDigit()).foregroundStyle(Theme.textTertiary)
                }
            }.foregroundStyle(Theme.textSecondary).frame(width: 48, alignment: .trailing)
            RoundedRectangle(cornerRadius: 2).fill(cancelled ? Theme.cancelled : (Theme.status(lesson.code) ?? tint.stripe)).frame(width: 4, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(context.longName(lesson)).font(.headline).strikethrough(cancelled)
                    .foregroundStyle(cancelled ? Theme.cancelled : Theme.textPrimary).lineLimit(2)
                let details = context.details(lesson)
                if !details.isEmpty {
                    Text(details).font(.subheadline).foregroundStyle(lesson.code == "irregular" ? Theme.substitution : Theme.textSecondary).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if let badge = context.badge(lesson) { BadgeDot(badge: badge, size: 22) }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(tint.surface.opacity(cancelled || plain ? 0 : 1)))
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(plain ? Color.clear : surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(current ? accent : (cancelled ? Theme.cancelled.opacity(0.7) : (plain ? Color.clear : border)), lineWidth: current ? 2 : 1))
        .opacity(past && !current ? 0.55 : 1)
    }
}

/// Legende: Status, Aktuelle Stunde, Jetzt-Linie und Fächer der Woche.
struct LegendPanel: View {
    let language: String
    let subjects: [(String, String)]
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(tr("Legende", "Legend"), systemImage: "paintpalette").font(.headline).foregroundStyle(Theme.textPrimary)
            Text(tr("Status", "Status")).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            entry(.cancelled, tr("Entfall", "Cancelled"))
            entry(.substitution, tr("Vertretung", "Substitution"))
            dotEntry(Theme.roomChange, tr("Raumänderung", "Room change"))
            entry(.exam, tr("Prüfung", "Exam"))
            dotEntry(Theme.special, tr("Zusatzstunde", "Extra lesson"))
            entry(.homework, tr("Hausübung fällig", "Homework due"))
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 5).stroke(Theme.accent(key: appearance.accentKey, dark: colorScheme == .dark), lineWidth: 2).frame(width: 30, height: 18)
                Text(tr("Aktuelle Stunde", "Current lesson")).foregroundStyle(Theme.textPrimary)
            }
            HStack(spacing: 10) {
                Capsule().fill(Theme.cancelled).frame(width: 30, height: 2)
                Text(tr("Aktuelle Uhrzeit", "Current time")).foregroundStyle(Theme.textPrimary)
            }
            if !subjects.isEmpty {
                Text(tr("Fächer diese Woche", "Subjects this week")).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSecondary).padding(.top, 4)
                ForEach(subjects, id: \.0) { code, name in
                    let tint = SubjectTint(code)
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 2).fill(tint.stripe).frame(width: 4, height: 18)
                        Text(code).font(.subheadline.weight(.bold)).foregroundStyle(tint.text)
                        Text(name).font(.subheadline).foregroundStyle(Theme.textSecondary).lineLimit(1)
                    }
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint.surface))
                }
            }
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .schulpultCard()
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance

    private func entry(_ badge: LessonBadge, _ text: String) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(badge.color).frame(width: 4, height: 18)
            BadgeDot(badge: badge, size: 18)
            Text(text).foregroundStyle(Theme.textPrimary)
        }
    }

    private func dotEntry(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 4, height: 18)
            Circle().fill(color).frame(width: 12, height: 12).frame(width: 18, height: 18)
            Text(text).foregroundStyle(Theme.textPrimary)
        }
    }
}

/// Aufklappbare Legende für schmale Bildschirme.
struct LegendBar: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
    let language: String
    let subjects: [(String, String)]
    @State private var open = false

    var body: some View {
        let dark = colorScheme == .dark
        VStack(spacing: 0) {
            Button { withAnimation(.easeInOut(duration: 0.2)) { open.toggle() } } label: {
                HStack(spacing: 8) {
                    ForEach([Theme.cancelled, Theme.substitution, Theme.roomChange, Theme.exam, Theme.special, Theme.homework], id: \.self) {
                        Circle().fill($0).frame(width: 10, height: 10)
                    }
                    Text(language == "en" ? "Legend" : "Legende").font(.headline).foregroundStyle(Theme.textPrimary).padding(.leading, 6)
                    Spacer()
                    Image(systemName: open ? "chevron.down" : "chevron.up").foregroundStyle(Theme.textSecondary)
                }.padding(.horizontal, 20).padding(.vertical, 12).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if open {
                ScrollView { LegendPanel(language: language, subjects: subjects).padding(.horizontal, 16).padding(.bottom, 12) }.frame(maxHeight: 320)
            }
        }
        .background(Theme.surface(dark: dark, amoled: appearance.amoled))
        .overlay(alignment: .top) { Rectangle().fill(Theme.border(dark: dark, amoled: appearance.amoled)).frame(height: 1) }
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
        let tint = SubjectTint(lesson.subject)
        let cancelled = lesson.code == "cancelled"
        let showExam = context.hasExam(lesson) || context.badge(lesson) == .exam
        let showHomework = context.hasHomework(lesson) || context.badge(lesson) == .homework
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 12) {
                    RoundedRectangle(cornerRadius: 3).fill(cancelled ? Theme.cancelled : tint.stripe).frame(width: 5, height: 56)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(lesson.subject.isEmpty ? "–" : lesson.subject).font(.system(size: 32, weight: .bold)).strikethrough(cancelled)
                            .foregroundStyle(cancelled ? Theme.cancelled : tint.text)
                        Text(context.longName(lesson)).font(.title3.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                    }
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(Theme.textTertiary) }
                        .accessibilityLabel(context.tr("Schließen", "Close"))
                }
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
                Button { showNotes = true } label: {
                    let dark = colorScheme == .dark
                    Label(context.tr("Notizen zur Stunde", "Lesson notes"), systemImage: "square.and.pencil").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 14)
                        .foregroundStyle(Theme.onAccent(dark: dark, amoled: appearance.amoled))
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.accent(key: appearance.accentKey, dark: dark)))
                }.buttonStyle(.plain)
            }.padding(20)
        }
        .canvasBackground()
        .sheet(isPresented: $showNotes) { notes() }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance

    private func row(_ symbol: String, _ title: String, _ subtitle: String?, _ color: Color? = nil) -> some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, color: color)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline).foregroundStyle(Theme.textPrimary)
                if let subtitle, !subtitle.isEmpty { Text(subtitle).font(.subheadline).foregroundStyle(Theme.textSecondary) }
            }
            Spacer(minLength: 0)
        }
    }
}

/// Der Stundenplan-Bildschirm: Titel mit KW, Pfeile, Woche/Tag, Raster oder Liste, Legende (Handy unten, breit rechts).
struct TimetableScreen<Notes: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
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

    private var dark: Bool { colorScheme == .dark }
    private var accent: Color { Theme.accent(key: appearance.accentKey, dark: dark) }
    private var surface: Color { Theme.surface(dark: dark, amoled: appearance.amoled) }
    private var border: Color { Theme.border(dark: dark, amoled: appearance.amoled) }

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
        return "\(context.tr("KW", "Wk")) \(kw) · \(rangeText)"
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
            header.padding(.horizontal, Theme.pagePadding).padding(.top, 8)
            if let savedAt, state == .content {
                Text(context.tr("Stand", "Updated") + " " + standText(savedAt)).font(.footnote).foregroundStyle(Theme.textSecondary).padding(.top, 4)
            }
            if state != .firstLoad, state != .content {
                LoadNotice(state: state, message: message, savedAt: savedAt, language: context.language, retry: onRefresh)
                    .padding(.horizontal, Theme.pagePadding).padding(.top, 4)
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
            ScrollView { PlaceholderRows(rows: 5, language: context.language).padding(Theme.pagePadding) }
        } else if state == .failed || state == .forbidden {
            Spacer(minLength: 0)
        } else if lessons.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "calendar").font(.largeTitle).foregroundStyle(Theme.textTertiary)
                Text(context.tr("Keine Stunden", "No lessons")).font(.headline).foregroundStyle(Theme.textPrimary)
                Text(context.tr("Für diese Woche sind keine Stunden vorhanden.", "There are no lessons for this week.")).foregroundStyle(Theme.textSecondary)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if dayMode {
            ScrollView {
                VStack(spacing: 14) {
                    HStack(spacing: 4) {
                        ForEach(Array(shownDays.enumerated()), id: \.offset) { _, day in
                            let number = TimetableClock.dayNumber(day)
                            Button { Haptics.tap(); selectedDay = number } label: {
                                VStack(spacing: 2) {
                                    Text(day.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: context.language == "en" ? "en" : "de")))).font(.caption.weight(.bold))
                                        .foregroundStyle(Theme.textSecondary)
                                    PillLabel(text: "\(calendar.component(.day, from: day))", selected: number == activeDay)
                                }.frame(maxWidth: .infinity)
                            }.buttonStyle(.plain)
                        }
                    }
                    DayListView(lessons: lessons.filter { $0.date == activeDay }, context: context) { detail = $0 }
                }.padding(Theme.pagePadding)
            }
        } else {
            if wide {
                WeekGridView(lessons: lessons, week: week, context: context) { detail = $0 }
                    .background(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).fill(surface))
                    .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).stroke(border, lineWidth: 1))
                    .padding(.leading, Theme.pagePadding).padding(.vertical, 12)
            } else {
                WeekGridView(lessons: lessons, week: week, context: context) { detail = $0 }
            }
        }
    }

    private var header: some View {
        ScreenHeader(title: context.tr("Stundenplan", "Timetable"), subtitle: title) {
            HStack(spacing: 0) {
                IconButton(symbol: "chevron.left", label: context.tr("Vorherige Woche", "Previous week")) { onMove(-1) }
                IconButton(symbol: "chevron.right", label: context.tr("Nächste Woche", "Next week")) { onMove(1) }
                if wide {
                    HStack(spacing: 0) {
                        modeButton(context.tr("Woche", "Week"), "rectangle.split.3x1", dayMode: false)
                        modeButton(context.tr("Tag", "Day"), "list.bullet", dayMode: true)
                    }.background(Capsule().fill(surface)).overlay(Capsule().stroke(border, lineWidth: 1))
                } else {
                    IconButton(symbol: dayMode ? "rectangle.split.3x1" : "list.bullet", label: dayMode ? context.tr("Wochenansicht", "Week view") : context.tr("Tagesansicht", "Day view")) { dayMode.toggle() }
                }
                Menu {
                    Button(context.tr("Heute", "Today"), systemImage: "calendar", action: onToday)
                    Button(context.tr("Aktualisieren", "Refresh"), systemImage: "arrow.clockwise", action: onRefresh)
                    Button(context.tr("Suche", "Search"), systemImage: "magnifyingglass", action: onSearch)
                    Button(context.tr("Suche & Räume", "Search & rooms"), systemImage: "person.2.crop.square.stack", action: onFilter)
                } label: {
                    Image(systemName: "ellipsis").rotationEffect(.degrees(90)).font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary).frame(width: 40, height: 40)
                }
            }
        }
    }

    private func modeButton(_ text: String, _ symbol: String, dayMode value: Bool) -> some View {
        Button { Haptics.tap(); dayMode = value } label: {
            Label(text, systemImage: symbol).font(.subheadline.weight(.semibold)).padding(.horizontal, 12).padding(.vertical, 8)
                .foregroundStyle(dayMode == value ? accent : Theme.textSecondary)
                .background(Capsule().fill(dayMode == value ? accent.opacity(0.14) : Color.clear))
        }.buttonStyle(.plain)
    }
}
