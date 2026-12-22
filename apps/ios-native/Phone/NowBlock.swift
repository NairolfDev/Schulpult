import SwiftUI

/// Alles, was der Jetzt-Baustein braucht. In der Vorschau der Look-Auswahl stehen hier Beispieldaten.
struct NowInput {
    let state: NowState
    let context: TimetableContext
    let today: Int

    var text: NowText { NowText(language: context.language) }
    var target: String { text.target(state, today: today) { context.longName($0) } }
    func teacher(_ lesson: SchoolLesson) -> String { DisplayOptions.teacher(lesson, long: context.longTeacher) }

    /// Kürzester Satz für VoiceOver, in jedem Look derselbe.
    var spoken: String {
        guard case .running(let lesson, let left, _, _, _) = state else {
            return [state.minutes.map(text.duration) ?? text.free, target].filter { !$0.isEmpty }.joined(separator: ", ")
        }
        return ["\(text.now): \(context.longName(lesson))", text.place(room: lesson.room, teacher: teacher(lesson)), text.left(left), target]
            .filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// „Jetzt“ in den drei Bauarten: Zahl im gelben Kopf, Heft mit Lineal oder volle Fläche in Fachfarbe.
/// Als `header` bildet er mit der Grußzeile eine Fläche über die volle Breite, sonst steht er als Karte im Inhalt.
struct NowBlock<Top: View>: View {
    let paint: LookPaint
    let input: NowInput
    var header = false
    /// Der Linienplan nennt die laufende Stunde selbst, wenn keine Tagesliste daneben steht.
    var alone = false
    /// Niedrigere Farbfläche für die Vorschau in der Look-Auswahl.
    var small = false
    var onOpen: ((SchoolLesson) -> Void)? = nil
    /// Grußzeile; bekommt Farbe für Haupt- und Nebentext.
    @ViewBuilder let top: (Color, Color) -> Top

    var body: some View {
        switch paint.look {
        case .linie:
            VStack(alignment: .leading, spacing: 10) {
                top(paint.onHeader, paint.onHeader)
                tappable { LineNow(paint: paint, input: input, alone: alone) }
            }
            .padding(.horizontal, 20).padding(.top, header ? 12 : 18).padding(.bottom, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(surface(paint.header))
        case .heft:
            VStack(alignment: .leading, spacing: 18) {
                top(paint.text1, paint.text2).padding(.leading, header ? 42 : 0).padding(.trailing, header ? 8 : 0)
                tappable { NotebookNow(paint: paint, input: input) }
                    .padding(.leading, header ? 16 : 0).padding(.trailing, header ? 21 : 5)
            }
            .padding(.top, header ? 12 : 0).padding(.bottom, 5)
        case .block:
            let color = input.color(paint)
            VStack(alignment: .leading, spacing: 0) {
                top(color.on, color.on)
                tappable { BlockNow(paint: paint, input: input, tall: header && !small) }
            }
            .padding(.horizontal, 20).padding(.top, header ? 12 : 18).padding(.bottom, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .leading) {
                GeometryReader { geo in color.elapsed.frame(width: geo.size.width * input.state.progress) }
            }
            .background(surface(color.fill))
        }
    }

    private func surface(_ fill: Color) -> some View {
        RoundedRectangle(cornerRadius: header ? 0 : paint.card, style: .continuous).fill(fill)
    }

    @ViewBuilder private func tappable<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if let lesson = input.state.lesson, let onOpen {
            Button { Haptics.tap(); onOpen(lesson) } label: { content().contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityLabel(input.spoken)
        } else {
            content().accessibilityElement(children: .ignore).accessibilityLabel(input.spoken)
        }
    }
}

extension NowBlock where Top == EmptyView {
    init(paint: LookPaint, input: NowInput, alone: Bool = false, onOpen: ((SchoolLesson) -> Void)? = nil) {
        self.init(paint: paint, input: input, header: false, alone: alone, onOpen: onOpen) { _, _ in EmptyView() }
    }
}

extension NowInput {
    /// Fachfarbe der laufenden Stunde, sonst die Rolle `now`.
    func color(_ paint: LookPaint) -> SubjectPaint {
        state.running.map { paint.subject($0.subject) } ?? paint.now
    }
}

/// Linienplan: riesige Zahl, darunter das Ziel.
private struct LineNow: View {
    let paint: LookPaint
    let input: NowInput
    let alone: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(input.state.minutes.map(input.text.duration) ?? input.text.free)
                .font(paint.title(56, relativeTo: .largeTitle)).tracking(-1)
                .lineLimit(1).minimumScaleFactor(0.5)
            if !input.target.isEmpty {
                Text(input.target).font(paint.text(17, 600)).lineLimit(3).multilineTextAlignment(.leading)
            }
            if alone, let lesson = input.state.running {
                Text("\(input.text.now): " + [input.context.longName(lesson), input.text.place(room: lesson.room, teacher: "")].filter { !$0.isEmpty }.joined(separator: ", "))
                    .font(paint.text(17, 600)).lineLimit(2).multilineTextAlignment(.leading)
            }
        }
        .foregroundStyle(paint.onHeader)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Schulheft: Einband in Fachfarbe mit Etikett, Restzeit und Lineal.
private struct NotebookNow: View {
    let paint: LookPaint
    let input: NowInput

    private var title: String {
        guard let lesson = input.state.running else { return input.text.free }
        return input.context.longName(lesson)
    }

    private var rows: [(String, String)] {
        let en = input.context.language == "en"
        let lesson: SchoolLesson
        var result: [(String, String)] = []
        switch input.state {
        case .running(let current, _, _, _, _): lesson = current
        case .upcoming(let next, _), .free(let next?):
            lesson = next
            result = [(en ? "Subject" : "Fach", input.context.longName(next)), (en ? "Starts" : "Beginn", input.text.when(next, today: input.today))]
        case .free(nil): return []
        }
        if !lesson.room.isEmpty { result.append((en ? "Room" : "Raum", lesson.room)) }
        if result.count < 3, !input.teacher(lesson).isEmpty { result.append((en ? "With" : "Bei", input.teacher(lesson))) }
        return result
    }

    var body: some View {
        let color = input.color(paint)
        VStack(alignment: .leading, spacing: 16) {
            label
            if let minutes = input.state.minutes {
                Text(input.text.left(minutes)).font(paint.title(27, relativeTo: .title)).foregroundStyle(color.on)
                    .lineLimit(2).minimumScaleFactor(0.6).multilineTextAlignment(.leading)
            }
            if case .running(_, _, let elapsed, let total, _) = input.state {
                RulerView(total: total, elapsed: elapsed, paint: paint)
            }
        }
        .padding(.top, 22).padding(.bottom, 20).padding(.leading, 36).padding(.trailing, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NotebookCover(color: color))
    }

    /// Weißes Etikett in jedem Modus, deshalb mit den Rollen der hellen Papierfläche.
    private var label: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(paint.title(24, relativeTo: .title2)).lineLimit(3).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
            ForEach(rows, id: \.0) { name, value in
                Rectangle().fill(paint.onNavActive.opacity(0.35)).frame(height: 1)
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(name).font(paint.text(16)).frame(minWidth: 54, alignment: .leading)
                    Text(value).font(paint.text(16, 700)).lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
            }
        }
        .foregroundStyle(paint.onNavActive)
        .padding(.horizontal, 16).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 6).fill(paint.navActive))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(paint.onNavActive, lineWidth: 2))
    }
}

/// Farbblöcke: Kürzel riesig, darunter Name, Raum, Lehrkraft und Restzeit. Den dunkleren Anteil zeichnet die Fläche dahinter.
private struct BlockNow: View {
    let paint: LookPaint
    let input: NowInput
    let tall: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(code).font(paint.title(tall ? 126 : 84, relativeTo: .largeTitle)).tracking(-2)
                .lineLimit(1).minimumScaleFactor(0.2)
            if let lesson = input.state.running {
                headline(input.context.longName(lesson))
                let place = input.text.place(room: lesson.room, teacher: input.teacher(lesson))
                if !place.isEmpty { Text(place).font(paint.text(18, 600)).lineLimit(2) }
            } else if !input.target.isEmpty {
                headline(input.target)
            }
            Spacer(minLength: 20)
            if let minutes = input.state.minutes, let lesson = input.state.lesson { foot(minutes, lesson) }
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(input.color(paint).on)
        .frame(maxWidth: .infinity, minHeight: tall ? 340 : 0, alignment: .topLeading)
    }

    private var code: String {
        guard let lesson = input.state.running else { return input.text.free }
        return lesson.subject.isEmpty ? input.text.now : lesson.subject
    }

    private func headline(_ text: String) -> some View {
        Text(text).font(paint.text(27, 800, relativeTo: .title)).lineLimit(3).minimumScaleFactor(0.6)
    }

    private func foot(_ minutes: Int, _ lesson: SchoolLesson) -> some View {
        let until = (input.context.language == "en" ? "until " : "bis ") + NowText.clock(input.state.running == nil ? lesson.startTime : lesson.endTime)
        let left = Text(input.text.left(minutes, short: true)).font(paint.title(30, relativeTo: .title)).lineLimit(1).minimumScaleFactor(0.5)
        let end = Text(until).font(paint.text(17, 600).monospacedDigit()).lineLimit(1)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) { left.fixedSize(); Spacer(minLength: 8); end.fixedSize() }
            VStack(alignment: .leading, spacing: 4) { left; end }
        }
    }
}
