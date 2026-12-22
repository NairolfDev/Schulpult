import SwiftUI

/// Stunden eines Tages in den drei Bauarten: Linie mit Stationen, Zeilen mit Heftrücken, volle Farbbänder.
/// Die Seitenränder setzt der Baustein selbst, denn die Bänder laufen über die volle Breite.
struct DayLessons: View {
    let paint: LookPaint
    /// Nach Beginn sortiert.
    let lessons: [SchoolLesson]
    let context: TimetableContext
    let today: Int
    let time: Int
    /// Auch das Ende jeder Stunde zeigen (Tagesansicht im Plan).
    var detailed = false
    var insets = EdgeInsets()
    let onSelect: (SchoolLesson) -> Void

    private var marker: DayMarker? { DayMarker.of(lessons, today: today, time: time) }

    /// Ende der letzten Stunde, die stattfindet.
    private var end: Int? { lessons.filter { $0.code != "cancelled" }.map(\.endTime).max() }

    var body: some View {
        switch paint.look {
        case .linie:
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lessons.enumerated()), id: \.offset) { index, lesson in
                    if marker == .before(index) { LineHere(paint: paint, text: here, track: paint.past) }
                    button(lesson) { LineRow(row: $0, here: marker == .inside(index) ? here : nil, last: index == lessons.count - 1 && end == nil) }
                }
                if let end { LineEnd(paint: paint, text: NowText.clock(end) + " " + context.tr("Schulschluss", "School is over")) }
            }.padding(insets)
        case .heft:
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lessons.enumerated()), id: \.offset) { _, lesson in
                    button(lesson) { SpineRow(row: $0) }
                }
            }.padding(insets)
        case .block:
            VStack(spacing: 0) {
                ForEach(Array(lessons.enumerated()), id: \.offset) { _, lesson in
                    button(lesson) { BandRow(row: $0) }
                }
            }
        }
    }

    private var here: String { context.tr("Du bist hier, ", "You are here, ") + NowText.clock(time) }

    private func button<Row: View>(_ lesson: SchoolLesson, @ViewBuilder _ content: (DayRow) -> Row) -> some View {
        let current = lesson.date == today && lesson.startTime <= time && time < lesson.endTime && lesson.code != "cancelled"
        let row = DayRow(paint: paint, lesson: lesson, context: context, current: current,
                         past: context.dimPast && DisplayOptions.isPast(lesson, today: today, time: time), detailed: detailed)
        return Button { Haptics.tap(); onSelect(lesson) } label: { content(row).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityLabel(row.spoken)
    }
}

/// Eine Stunde der Tagesliste mit allem, was die drei Zeilenarten zeigen.
struct DayRow {
    let paint: LookPaint
    let lesson: SchoolLesson
    let context: TimetableContext
    let current: Bool
    let past: Bool
    let detailed: Bool

    var cancelled: Bool { lesson.code == "cancelled" }
    var name: String { context.longName(lesson) }
    var details: String {
        [lesson.room, DisplayOptions.teacher(lesson, long: context.longTeacher)].filter { !$0.isEmpty }.joined(separator: ", ")
    }
    /// Uhrzeit oder Stundenbezeichnung, je nach Einstellung der Zeitachse.
    var start: String {
        context.periods ? DisplayOptions.periodLabel(lesson, grid: context.grid) ?? NowText.clock(lesson.startTime) : NowText.clock(lesson.startTime)
    }
    var badge: LessonBadge? { context.badge(lesson) }
    /// Status immer als Wort; ohne Status heißt die laufende Stunde „jetzt“ (im Linienplan steht dort die Marke).
    var word: String? { badge?.word(context.language) ?? (current && paint.look != .linie ? context.tr("jetzt", "now") : nil) }
    var spoken: String {
        ["\(NowText.clock(lesson.startTime))–\(NowText.clock(lesson.endTime))", name, details, badge?.word(context.language) ?? "",
         current ? context.tr("jetzt", "now") : ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// Zeit in gleich breiten Ziffern; bei großer Schrift wird sie kleiner statt abgeschnitten.
    func clock(_ size: CGFloat, _ weight: Int, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(start).font(paint.text(size, weight).monospacedDigit())
            if detailed && !context.periods {
                Text(NowText.clock(lesson.endTime)).font(paint.text(13, relativeTo: .caption).monospacedDigit())
            }
        }
        .lineLimit(1).minimumScaleFactor(0.5).frame(width: width, alignment: .leading)
    }
}

// MARK: Linienplan

private enum LineMetrics {
    /// Breite der Linie und Abstand der Stationsmitte vom Rand.
    static let track: CGFloat = 14, center: CGFloat = 13
}

private struct LineRow: View {
    let row: DayRow
    let here: String?
    let last: Bool

    private var ink: Color { row.past ? row.paint.text2 : row.paint.text1 }

    var body: some View {
        let paint = row.paint
        HStack(alignment: .top, spacing: 0) {
            Station(fill: row.cancelled ? paint.mark : (row.badge == nil ? paint.canvas : paint.header), ring: paint.text1)
                .frame(width: 42, alignment: .leading)
            row.clock(17, row.current ? 800 : 600, width: 58).foregroundStyle(ink).padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(row.name).font(paint.text(row.current ? 25 : 18, 800, relativeTo: row.current ? .title2 : .headline))
                    .strikethrough(row.cancelled).foregroundStyle(ink).lineLimit(3)
                if !row.details.isEmpty { Text(row.details).font(paint.text(15, relativeTo: .subheadline)).foregroundStyle(paint.text2).lineLimit(2) }
                if let badge = row.badge { StatusLabel(badge: badge, paint: paint, language: row.context.language) }
                if let here { HereTag(paint: paint, text: here).padding(.top, 4) }
            }
            .multilineTextAlignment(.leading).padding(.top, 1)
            Spacer(minLength: 0)
        }
        .padding(.bottom, row.current ? 26 : 22)
        .frame(minHeight: 60, alignment: .top)
        .background(alignment: .topLeading) {
            if !last {
                Track(x: LineMetrics.center, top: LineMetrics.center, beyond: LineMetrics.center)
                    .stroke(color, style: Track.style(LineMetrics.track, dashed: row.cancelled))
            }
        }
    }

    private var color: Color {
        if row.cancelled { return row.paint.cancelled }
        return row.past ? row.paint.past : row.paint.subject(row.lesson.subject).fill
    }
}

/// Dunkles Schild mit der Uhrzeit.
private struct HereTag: View {
    let paint: LookPaint
    let text: String

    var body: some View {
        Text(text).font(paint.text(15, 600, relativeTo: .subheadline).monospacedDigit()).foregroundStyle(paint.canvas)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 4).fill(paint.text1))
    }
}

/// Marke in der Pause: gelber Ring auf der Linie.
private struct LineHere: View {
    let paint: LookPaint
    let text: String
    let track: Color

    var body: some View {
        HStack(spacing: 0) {
            Station(fill: paint.text1, ring: paint.header, size: 32, line: 5).offset(x: -3).frame(width: 42, alignment: .leading)
            HereTag(paint: paint, text: text)
            Spacer(minLength: 0)
        }
        .padding(.bottom, 22)
        .background(alignment: .topLeading) {
            Track(x: LineMetrics.center, top: 0, beyond: LineMetrics.center).stroke(track, style: Track.style(LineMetrics.track, dashed: false))
        }
    }
}

private struct LineEnd: View {
    let paint: LookPaint
    let text: String

    var body: some View {
        HStack(spacing: 0) {
            Station(fill: paint.text1, ring: paint.text1).frame(width: 42, alignment: .leading)
            Text(text).font(paint.text(17, 800).monospacedDigit()).foregroundStyle(paint.text1).lineLimit(2)
            Spacer(minLength: 0)
        }.accessibilityElement(children: .combine)
    }
}

// MARK: Schulheft

private struct SpineRow: View {
    let row: DayRow

    var body: some View {
        let paint = row.paint
        // Auf dem gelben Zettel trägt in jedem Modus nur dunkle Schrift.
        let ink = row.current ? paint.onNote : (row.past ? paint.text2 : paint.text1)
        let soft = row.current ? paint.onNote : paint.text2
        HStack(alignment: .center, spacing: 10) {
            row.clock(16, row.current ? 700 : 400, width: 48).foregroundStyle(ink)
            UnevenRoundedRectangle(topLeadingRadius: 1, bottomLeadingRadius: 1, bottomTrailingRadius: 3, topTrailingRadius: 3)
                .fill(row.cancelled ? Color.clear : (row.past ? paint.past : paint.subject(row.lesson.subject).fill))
                .overlay {
                    if row.cancelled { Rectangle().strokeBorder(row.current ? paint.onNote : paint.cancelled, style: StrokeStyle(lineWidth: 2, dash: [4, 3])) }
                }
                .frame(width: 14, height: 20)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) { name(ink).lineLimit(1).fixedSize(); Spacer(minLength: 4); info(soft).lineLimit(1).fixedSize() }
                VStack(alignment: .leading, spacing: 2) { name(ink).lineLimit(3); info(soft).lineLimit(2) }
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 7).padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 3).fill(row.current ? paint.note : Color.clear))
        .padding(.horizontal, -8)
    }

    private func name(_ ink: Color) -> some View {
        Text(row.name).font(row.paint.text(16, 700)).strikethrough(row.cancelled).foregroundStyle(ink)
    }

    /// Raum und Lehrkraft, dahinter der Status als Wort in seiner Farbe.
    private func info(_ soft: Color) -> Text {
        let details = Text(row.details).font(row.paint.text(14, relativeTo: .subheadline)).foregroundColor(soft)
        guard let word = row.word else { return details }
        let status = Text((row.details.isEmpty ? "" : "  ") + word).font(row.paint.text(14, 700, relativeTo: .subheadline))
            .foregroundColor(row.current ? soft : row.badge?.color(row.paint) ?? soft)
        return details + status
    }
}

// MARK: Farbblöcke

private struct BandRow: View {
    let row: DayRow

    var body: some View {
        let paint = row.paint
        let color = paint.subject(row.lesson.subject)
        let ink = row.cancelled ? paint.cancelled : (row.past ? paint.onPast : color.on)
        let fill = row.cancelled ? paint.canvas : (row.past ? paint.past : color.fill)
        HStack(alignment: .center, spacing: 12) {
            row.clock(17, row.current ? 700 : 500, width: 58)
            VStack(alignment: .leading, spacing: 4) {
                Text(row.name).font(paint.text(20, 800, relativeTo: .headline)).strikethrough(row.cancelled).lineLimit(3)
                if row.detailed, !row.details.isEmpty { Text(row.details).font(paint.text(15, 600, relativeTo: .subheadline)).lineLimit(2) }
                if let word = row.word { WordPill(text: word, ink: fill, fill: ink, paint: paint) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            if !row.detailed, !row.lesson.room.isEmpty {
                Text(row.lesson.room).font(paint.text(17, 600)).lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 20).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .background(fill)
        .overlay {
            if row.cancelled { Rectangle().strokeBorder(paint.cancelled, lineWidth: 2) } else if row.current { Rectangle().strokeBorder(ink, lineWidth: 4) }
        }
    }
}

// MARK: Status

/// Status als Symbol und Wort in seiner Farbe.
struct StatusLabel: View {
    let badge: LessonBadge
    let paint: LookPaint
    let language: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: badge.symbol).font(.system(size: 12, weight: .bold))
            Text(badge.word(language)).font(paint.text(14, 700, relativeTo: .subheadline))
        }.foregroundStyle(badge.color(paint))
    }
}

/// Umgekehrte Pille: Text in der Farbe der Fläche.
struct WordPill: View {
    let text: String
    let ink, fill: Color
    let paint: LookPaint
    var size: CGFloat = 13

    var body: some View {
        Text(text).font(paint.text(size, 700, relativeTo: .caption)).lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(ink)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 9).fill(fill))
    }
}
