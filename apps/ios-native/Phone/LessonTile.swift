import SwiftUI

/// Eine Kachel im Wochenraster in den drei Bauarten: Linie mit Station, Heft mit Rücken und Zettel, volle Farbfläche.
struct LessonTile: View {
    let paint: LookPaint
    let lesson: SchoolLesson
    let context: TimetableContext
    let current: Bool
    let past: Bool
    /// Neben einer gleichzeitigen Stunde ist weniger Platz.
    var narrow = false

    private var cancelled: Bool { lesson.code == "cancelled" }
    private var badge: LessonBadge? { context.badge(lesson) }
    private var word: String? { badge?.shortWord(context.language) ?? (current ? context.tr("jetzt", "now") : nil) }
    private var code: String { lesson.subject.isEmpty ? "–" : lesson.subject }
    private var color: SubjectPaint { paint.subject(lesson.subject) }

    var body: some View {
        Group {
            switch paint.look {
            case .linie: line
            case .heft: notebook
            case .block: block
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
    }

    private var spoken: String {
        [code, "\(Theme.clock(lesson.startTime))–\(Theme.clock(lesson.endTime))", lesson.room, badge?.word(context.language) ?? "",
         current ? context.tr("jetzt", "now") : ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    // MARK: Linienplan

    private var line: some View {
        let track: CGFloat = narrow ? 8 : 12, station: CGFloat = narrow ? 12 : (word == nil ? 14 : 18)
        let ink = past && !current ? paint.text2 : paint.text1
        let stroke = cancelled ? paint.cancelled : (past && !current ? paint.past : color.fill)
        return HStack(alignment: .top, spacing: narrow ? 2 : 4) {
            Station(fill: cancelled ? paint.mark : (word == nil ? paint.canvas : paint.header), ring: paint.text1, size: station, line: 3)
                .frame(width: narrow ? 12 : 18)
            content(ink: ink, soft: past && !current ? paint.text2 : paint.text1) { word in
                Text(word).font(paint.text(13, 700, relativeTo: .caption)).lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundStyle(badge?.color(paint) ?? ink)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(alignment: .topLeading) {
            Track(x: narrow ? 6 : 9, top: station / 2).stroke(stroke, style: Track.style(track, dashed: cancelled))
        }
    }

    // MARK: Schulheft

    private var notebook: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 2, bottomLeadingRadius: 2, bottomTrailingRadius: paint.tile, topTrailingRadius: paint.tile)
        let ink = cancelled ? paint.cancelled : (past ? paint.onPast : color.on)
        return content(ink: ink, soft: ink) { word in
            Text(word).font(paint.text(13, 700, relativeTo: .caption)).lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(cancelled ? paint.cancelled : paint.onNote)
                .padding(.horizontal, cancelled ? 0 : 4).padding(.vertical, 1)
                .background(cancelled ? Color.clear : paint.note)
        }
        .padding(.leading, narrow ? 6 : 8).padding(.trailing, 2).padding(.vertical, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(shape.fill(cancelled ? paint.canvas : (past ? paint.past : color.fill)))
        .overlay(alignment: .leading) {
            if !cancelled { Rectangle().fill(past ? paint.onPast.opacity(0.25) : color.spine).frame(width: 4) }
        }
        .clipShape(shape)
        .overlay {
            if cancelled {
                shape.strokeBorder(paint.cancelled, style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
            } else if current {
                shape.strokeBorder(paint.ruler, lineWidth: 3)
            }
        }
    }

    // MARK: Farbblöcke

    private var block: some View {
        let ink = cancelled ? paint.cancelled : (past ? paint.onPast : color.on)
        let fill = cancelled ? paint.canvas : (past ? paint.past : color.fill)
        return content(ink: ink, soft: ink) { word in
            if cancelled {
                Text(word).font(paint.text(13, 600, relativeTo: .caption)).lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(ink)
            } else {
                WordPill(text: word, ink: fill, fill: ink, paint: paint)
            }
        }
        .padding(narrow ? 4 : 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(fill)
        .overlay {
            if cancelled { Rectangle().strokeBorder(paint.cancelled, lineWidth: 2) } else if current { Rectangle().strokeBorder(ink, lineWidth: 4) }
        }
    }

    // MARK: Inhalt

    /// Was in die Höhe passt: erst fällt die Lehrkraft weg, dann der Raum. Status und Kürzel bleiben.
    @ViewBuilder private func content<Word: View>(ink: Color, soft: Color, @ViewBuilder word: (String) -> Word) -> some View {
        let teacher = DisplayOptions.teacher(lesson, long: false)
        let status = self.word.map { word($0) }
        ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: 1) { title(ink); small(lesson.room, soft); small(teacher, soft); status }
            VStack(alignment: .leading, spacing: 1) { title(ink); small(lesson.room, soft); status }
            VStack(alignment: .leading, spacing: 0) { title(ink); status }
            HStack(spacing: 2) {
                if let badge { Image(systemName: badge.symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(ink) }
                title(ink)
            }
        }
    }

    private func title(_ ink: Color) -> some View {
        let font = paint.look == .heft ? paint.title(15, relativeTo: .subheadline) : paint.text(narrow ? 13 : (paint.look == .block ? 17 : 15), 800, relativeTo: .subheadline)
        return Text(code).font(font).strikethrough(cancelled).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
    }

    @ViewBuilder private func small(_ text: String, _ ink: Color) -> some View {
        if !text.isEmpty { Text(text).font(paint.text(13, relativeTo: .caption)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7) }
    }
}
