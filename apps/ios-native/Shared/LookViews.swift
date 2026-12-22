import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

/// Eine Fachfarbe mit allem, was die Bausteine daraus ableiten.
struct SubjectPaint {
    let fill, on: Color
    /// Vergangener Anteil der Farbfläche.
    let elapsed: Color
    /// Heftrücken und versetzte Kante.
    let spine, edge: Color
    /// Streifen unter der Statusleiste, wenn die Fläche ganz oben steht.
    let bar: Color
}

/// Farben, Schriften und Formen eines Looks für SwiftUI. Auf dem iPhone wechseln die Farben selbst zwischen Hell und Dunkel,
/// auf der Uhr sind sie immer dunkel; das entscheidet `make` (Wert hell, Wert dunkel).
struct LookPaint {
    let look: Look
    let amoled: Bool
    let canvas, surface, nested, border, text1, text2: Color
    let accent, onAccent, header, onHeader, nav, onNav, navActive, onNavActive, past, onPast: Color
    /// Status- und Navigationsleiste: der Kopf, solange die Schrift des Systems darauf lesbar bleibt, sonst der Grund.
    let bar, onBar: Color
    let cancelled, substitution, roomChange, exam, homework, success: Color
    let gridLine, margin, note, onNote, ruler, rulerPast, onRuler: Color
    /// Jetzt ohne Fach.
    let now: SubjectPaint
    /// Rote Marke auf dem Lineal, rote Station bei Entfall.
    let mark: Color
    let card, control, tile: CGFloat
    private let grounds: (light: UInt32, dark: UInt32)
    private let make: (UInt32, UInt32) -> Color

    init(look: Look, amoled: Bool, make: @escaping (UInt32, UInt32) -> Color) {
        let light = Looks.tokens(look, dark: false), dark = Looks.tokens(look, dark: true, amoled: amoled)
        func role(_ path: KeyPath<LookTokens, UInt32>) -> Color { make(light[keyPath: path], dark[keyPath: path]) }
        /// Rolle, die nur das Schulheft hat.
        func extra(_ path: KeyPath<LookTokens, UInt32?>, _ other: KeyPath<LookTokens, UInt32>) -> Color {
            make(light[keyPath: path] ?? light[keyPath: other], dark[keyPath: path] ?? dark[keyPath: other])
        }
        self.look = look
        self.amoled = amoled
        self.make = make
        grounds = (light.canvas, dark.canvas)
        canvas = role(\.canvas); surface = role(\.surface); nested = role(\.nested); border = role(\.border)
        text1 = role(\.text1); text2 = role(\.text2); accent = role(\.accent); onAccent = role(\.onAccent)
        header = role(\.header); onHeader = role(\.onHeader)
        let bars = (light: Looks.bar(light.header, canvas: light.canvas, dark: false), dark: Looks.bar(dark.header, canvas: dark.canvas, dark: true))
        bar = make(bars.light, bars.dark)
        onBar = make(bars.light == light.header ? light.onHeader : light.text1, bars.dark == dark.header ? dark.onHeader : dark.text1)
        nav = role(\.nav); onNav = role(\.onNav); navActive = role(\.navActive); onNavActive = role(\.onNavActive)
        past = role(\.past)
        // Auf dem dunkleren Heft trägt nur Schwarz oder Weiß, sonst reicht der Nebentext.
        onPast = look == .heft ? make(Looks.readable(on: light.past), Looks.readable(on: dark.past)) : role(\.text2)
        cancelled = role(\.cancelled); substitution = role(\.substitution); roomChange = role(\.roomChange)
        exam = role(\.exam); homework = role(\.homework); success = role(\.success)
        gridLine = extra(\.gridLine, \.border); margin = extra(\.margin, \.border)
        note = extra(\.note, \.nested); onNote = extra(\.onNote, \.text1)
        ruler = extra(\.ruler, \.nested); rulerPast = extra(\.rulerPast, \.past); onRuler = extra(\.onRuler, \.text1)
        now = Self.derive(LookPair(fill: light.now, on: light.onNow), LookPair(fill: dark.now, on: dark.onNow), (light.canvas, dark.canvas), make)
        mark = make(Looks.palette(look, dark: false)[0].fill, Looks.palette(look, dark: true)[0].fill)
        let radius = Looks.radius(look)
        card = CGFloat(radius.card); control = CGFloat(radius.control); tile = CGFloat(radius.tile)
    }

    private static func derive(_ light: LookPair, _ dark: LookPair, _ grounds: (light: UInt32, dark: UInt32),
                               _ make: (UInt32, UInt32) -> Color) -> SubjectPaint {
        SubjectPaint(fill: make(light.fill, dark.fill), on: make(light.on, dark.on),
                     elapsed: make(Looks.elapsed(light), Looks.elapsed(dark)),
                     spine: make(Looks.mix(light.fill, 0.22), Looks.mix(dark.fill, 0.22)),
                     edge: make(Looks.mix(light.fill, 0.38), Looks.mix(dark.fill, 0.38)),
                     bar: make(Looks.bar(light.fill, canvas: grounds.light, dark: false), Looks.bar(dark.fill, canvas: grounds.dark, dark: true)))
    }

    func subject(_ code: String, custom: Int64? = nil) -> SubjectPaint {
        if code.isEmpty, custom == nil { return now }
        return Self.derive(Looks.subject(look, dark: false, subject: code, custom: custom),
                           Looks.subject(look, dark: true, subject: code, custom: custom), grounds, make)
    }

    /// Nebentext im Kopf: Auf Gelb trägt nur der Haupttext.
    var onHeaderSoft: Color { look == .linie ? onHeader : text2 }

    // Schriften wachsen mit der Systemgröße. Der Schnitt wird über den Namen gewählt, nie über `.weight()`.
    func title(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        .custom(Looks.titleFace(look), size: size, relativeTo: style)
    }

    func text(_ size: CGFloat, _ weight: Int = 400, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(Looks.textFace(look, weight: weight), size: size, relativeTo: style)
    }

    /// Zwischentitel: im Heft geschrieben, sonst kräftiger Text.
    func section(_ size: CGFloat, relativeTo style: Font.TextStyle = .title3) -> Font {
        look == .heft ? title(size, relativeTo: style) : text(size, 800, relativeTo: style)
    }
}

/// Lineal des Schulhefts: 0 bis Stundenlänge, vergangener Teil dunkler, rote Marke bei jetzt.
struct RulerView: View {
    let total: Int
    /// Vergangene Minuten; `nil` zeigt das Lineal ohne Marke.
    let elapsed: Int?
    let paint: LookPaint
    var height: CGFloat = 46

    var body: some View {
        Canvas { context, size in draw(in: context, size: size) }
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .accessibilityHidden(true)
    }

    private func draw(in context: GraphicsContext, size: CGSize) {
        let length = max(total, 1)
        let step = max(size.width - 10, 1) / CGFloat(length)
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(paint.ruler))
        if let elapsed {
            let x = 5 + CGFloat(min(max(elapsed, 0), length)) * step
            context.fill(Path(CGRect(x: 0, y: 0, width: x, height: size.height)), with: .color(paint.rulerPast))
        }
        // Lange Stunden bekommen weniger Striche und Zahlen.
        let labelEvery = [10, 20, 30, 60].first { CGFloat($0) * step >= 28 } ?? 120
        for minute in stride(from: 0, through: length, by: step >= 4 ? 1 : 5) {
            let x = 5 + CGFloat(minute) * step
            let share: CGFloat = minute % 10 == 0 ? 0.39 : (minute % 5 == 0 ? 0.28 : 0.17)
            context.fill(Path(CGRect(x: x - 0.5, y: 0, width: 1, height: size.height * share)), with: .color(paint.onRuler))
            if minute % labelEvery == 0 {
                let label = Text("\(minute)").font(.custom(Looks.textFace(.heft, weight: 400), fixedSize: 13)).foregroundColor(paint.onRuler)
                context.draw(label, at: CGPoint(x: min(max(x, 9), size.width - 12), y: size.height * 0.72))
            }
        }
        if let elapsed {
            let x = 5 + CGFloat(min(max(elapsed, 0), length)) * step
            context.fill(Path(CGRect(x: x - 1.5, y: 0, width: 3, height: size.height)), with: .color(paint.mark))
        }
    }
}

/// Heft in Fachfarbe: dunklerer Rücken links, versetzte Kante unten rechts.
struct NotebookCover: View {
    let color: SubjectPaint
    var spine: CGFloat = 20
    var edge: CGFloat = 5

    var body: some View {
        let cover = UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 3, bottomTrailingRadius: 12, topTrailingRadius: 12)
        ZStack(alignment: .leading) {
            cover.fill(color.edge).offset(x: edge, y: edge)
            cover.fill(color.fill)
            UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 3).fill(color.spine).frame(width: spine)
        }
    }
}

/// Senkrechter Abschnitt des Linienplans von `top` bis `beyond` Punkte unter die Zeile (bis zur nächsten Station).
struct Track: Shape {
    var x: CGFloat
    var top: CGFloat
    var beyond: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + x, y: rect.minY + top))
        path.addLine(to: CGPoint(x: rect.minX + x, y: rect.maxY + beyond))
        return path
    }

    static func style(_ width: CGFloat, dashed: Bool) -> StrokeStyle {
        dashed ? StrokeStyle(lineWidth: width / 2, dash: [3, 7]) : StrokeStyle(lineWidth: width)
    }
}

/// Station: Kreis mit dunklem Ring.
struct Station: View {
    let fill, ring: Color
    var size: CGFloat = 26
    var line: CGFloat = 4

    var body: some View {
        Circle().fill(fill).overlay(Circle().strokeBorder(ring, lineWidth: line)).frame(width: size, height: size)
    }
}
