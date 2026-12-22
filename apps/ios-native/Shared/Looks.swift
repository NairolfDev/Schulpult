import Foundation

/// Die drei Looks. Werte aus `spec/fixtures/looks.json` (LooksTests vergleicht jeden), Regeln in docs/native/DESIGN.md.
/// Ohne UIKit und SwiftUI: gilt für iPhone, Uhr und Swift-Paket. Nur hier stehen feste Farbwerte.
enum Look: String, CaseIterable, Codable, Sendable {
    case linie, heft, block

    /// Unbekanntes und Fehlendes ergibt `linie`.
    static func of(_ key: String?) -> Look { key.flatMap(Look.init(rawValue:)) ?? .linie }

    func title(_ language: String) -> String {
        let en = language == "en"
        switch self {
        case .linie: return en ? "Transit line" : "Linienplan"
        case .heft: return en ? "Exercise book" : "Schulheft"
        case .block: return en ? "Colour blocks" : "Farbblöcke"
        }
    }

    func claim(_ language: String) -> String {
        let en = language == "en"
        switch self {
        case .linie: return en ? "Your day as a line with stops" : "Dein Tag als Linie mit Stationen"
        case .heft: return en ? "Squared paper and coloured covers" : "Kariertes Papier und bunte Hefteinbände"
        case .block: return en ? "The current lesson fills the screen" : "Die aktuelle Stunde füllt den Bildschirm"
        }
    }
}

/// Farbrollen eines Looks in einem Modus (RGB-Hexwerte).
struct LookTokens: Equatable, Sendable {
    var canvas: UInt32
    var surface: UInt32
    var nested: UInt32
    var border: UInt32
    var text1: UInt32
    var text2: UInt32
    var accent: UInt32
    var onAccent: UInt32
    var header: UInt32
    var onHeader: UInt32
    var nav: UInt32
    var onNav: UInt32
    var navActive: UInt32
    var onNavActive: UInt32
    var now: UInt32
    var onNow: UInt32
    var past: UInt32
    var cancelled: UInt32
    var substitution: UInt32
    var roomChange: UInt32
    var exam: UInt32
    var homework: UInt32
    var success: UInt32
    // Nur Schulheft: Karo, Rand, Zettel, Lineal.
    var gridLine: UInt32? = nil
    var margin: UInt32? = nil
    var note: UInt32? = nil
    var onNote: UInt32? = nil
    var ruler: UInt32? = nil
    var rulerPast: UInt32? = nil
    var onRuler: UInt32? = nil
}

/// Füllung und Text darauf.
struct LookPair: Equatable, Sendable {
    let fill: UInt32
    let on: UInt32
}

struct LookRadius: Equatable, Sendable {
    let card, control, tile: Double
}

enum Looks {
    private static let linieLight = LookTokens(
        canvas: 0xFFFFFF, surface: 0xF3F5F7, nested: 0xE6EAEE, border: 0xD3D9DF, text1: 0x0F1419, text2: 0x46515C, accent: 0x0A4FD6,
        onAccent: 0xFFFFFF, header: 0xFFD000, onHeader: 0x0F1419, nav: 0x0F1419, onNav: 0xD4DAE0, navActive: 0xFFD000,
        onNavActive: 0x0F1419, now: 0xFFD000, onNow: 0x0F1419, past: 0xAAB3BC, cancelled: 0xB3140D, substitution: 0xA84300,
        roomChange: 0x8A5A00, exam: 0xB3155F, homework: 0x0369A1, success: 0x0B7A36)
    private static let linieDark = LookTokens(
        canvas: 0x12171C, surface: 0x1C232A, nested: 0x28313A, border: 0x38434E, text1: 0xF4F6F8, text2: 0xB3BEC8, accent: 0x7FB2FF,
        onAccent: 0x0B1420, header: 0xFFD000, onHeader: 0x0F1419, nav: 0x1C232A, onNav: 0xC3CCD4, navActive: 0xFFD000,
        onNavActive: 0x0F1419, now: 0xFFD000, onNow: 0x0F1419, past: 0x56626D, cancelled: 0xFF8A80, substitution: 0xFFA45C,
        roomChange: 0xFFD166, exam: 0xFF8FB8, homework: 0x6CC7F5, success: 0x6FD98F)
    private static let heftLight = LookTokens(
        canvas: 0xFCFDFD, surface: 0xFFFFFF, nested: 0xE8F0F7, border: 0x9FB7CC, text1: 0x14233A, text2: 0x41526B, accent: 0x1F66AD,
        onAccent: 0xFFFFFF, header: 0xFCFDFD, onHeader: 0x14233A, nav: 0x24456E, onNav: 0xDBE7F3, navActive: 0xFCFDFD,
        onNavActive: 0x14233A, now: 0x1F66AD, onNow: 0xFFFFFF, past: 0x5F7084, cancelled: 0xA3201A, substitution: 0xA34100,
        roomChange: 0x805300, exam: 0xA81C5A, homework: 0x0B5F8F, success: 0x2F6B1A, gridLine: 0xD3E4F0, margin: 0xE4888A,
        note: 0xFFE98A, onNote: 0x14233A, ruler: 0xF6CF5A, rulerPast: 0xE3AB1C, onRuler: 0x3B2A05)
    private static let heftDark = LookTokens(
        canvas: 0x16243A, surface: 0x1E3050, nested: 0x294064, border: 0x45608A, text1: 0xF3F6FA, text2: 0xB9C8DC, accent: 0x8FC1F2,
        onAccent: 0x0E1B2E, header: 0x16243A, onHeader: 0xF3F6FA, nav: 0x0E1B2E, onNav: 0xB9C8DC, navActive: 0xF3F6FA,
        onNavActive: 0x14233A, now: 0x2A74BF, onNow: 0xFFFFFF, past: 0x52647F, cancelled: 0xFF9A92, substitution: 0xFFAE73,
        roomChange: 0xFFD37A, exam: 0xFF9DC0, homework: 0x8FD0F5, success: 0x9BD982, gridLine: 0x22344F, margin: 0x8C4650,
        note: 0xF2D869, onNote: 0x14233A, ruler: 0xF0C74C, rulerPast: 0xD49C16, onRuler: 0x3B2A05)
    private static let blockLight = LookTokens(
        canvas: 0xFFFFFF, surface: 0xF1F3F2, nested: 0xE2E6E4, border: 0xCDD3D0, text1: 0x101312, text2: 0x4A524F, accent: 0x1A55E3,
        onAccent: 0xFFFFFF, header: 0xFFFFFF, onHeader: 0x101312, nav: 0x101312, onNav: 0xC3CAC7, navActive: 0xFFFFFF,
        onNavActive: 0x101312, now: 0xFF6B3D, onNow: 0x2A0C02, past: 0xD5DAD8, cancelled: 0xB3190F, substitution: 0xA84300,
        roomChange: 0x855600, exam: 0xB3155F, homework: 0x05659A, success: 0x17743A)
    private static let blockDark = LookTokens(
        canvas: 0x101312, surface: 0x1B1F1E, nested: 0x2A302E, border: 0x3C4441, text1: 0xFFFFFF, text2: 0xC3CAC7, accent: 0x8AB0FF,
        onAccent: 0x0B1430, header: 0x101312, onHeader: 0xFFFFFF, nav: 0x101312, onNav: 0xC3CAC7, navActive: 0xFFFFFF,
        onNavActive: 0x101312, now: 0xFF6B3D, onNow: 0x2A0C02, past: 0x2A302E, cancelled: 0xFF9A8A, substitution: 0xFFAE73,
        roomChange: 0xFFD23F, exam: 0xFF8FAE, homework: 0x5CC8FF, success: 0x7FDD9A)

    /// AMOLED ist `dark` mit eigenen Werten für die Flächen.
    static func tokens(_ look: Look, dark: Bool, amoled: Bool = false) -> LookTokens {
        var tokens: LookTokens
        switch look {
        case .linie: tokens = dark ? linieDark : linieLight
        case .heft: tokens = dark ? heftDark : heftLight
        case .block: tokens = dark ? blockDark : blockLight
        }
        guard dark, amoled else { return tokens }
        switch look {
        case .linie:
            tokens.canvas = 0x000000
            tokens.surface = 0x0E1216
            tokens.nested = 0x1A2026
            tokens.border = 0x2B343D
            tokens.nav = 0x0E1216
        case .heft:
            tokens.canvas = 0x000000
            tokens.gridLine = 0x101A29
            tokens.margin = 0x5A2C33
            tokens.surface = 0x0D1624
            tokens.nested = 0x182539
            tokens.border = 0x30435F
            tokens.header = 0x000000
            tokens.nav = 0x070D17
        case .block:
            tokens.canvas = 0x000000
            tokens.surface = 0x101312
            tokens.nested = 0x1D2220
            tokens.border = 0x303735
            tokens.header = 0x000000
            tokens.nav = 0x000000
        }
        return tokens
    }

    static func radius(_ look: Look) -> LookRadius {
        switch look {
        case .linie: return LookRadius(card: 6, control: 6, tile: 0)
        case .heft: return LookRadius(card: 6, control: 8, tile: 6)
        case .block: return LookRadius(card: 0, control: 14, tile: 0)
        }
    }

    // MARK: Fachfarben

    private static func pairs(_ values: [(UInt32, UInt32)]) -> [LookPair] { values.map { LookPair(fill: $0.0, on: $0.1) } }
    private static let linieSubjectsLight = pairs([
        (0xE2231A, 0xFFFFFF), (0x0A4FD6, 0xFFFFFF), (0x00803F, 0xFFFFFF), (0xEE6A00, 0x0F1419),
        (0x0A74B3, 0xFFFFFF), (0xCF2468, 0xFFFFFF), (0x007F6C, 0xFFFFFF), (0x8A5A2B, 0xFFFFFF),
        (0x5B6670, 0xFFFFFF),
    ])
    private static let linieSubjectsDark = pairs([
        (0xFF6B62, 0x0F1419), (0x6FA3FF, 0x0F1419), (0x4CCB85, 0x0F1419), (0xFF9A45, 0x0F1419),
        (0x58BDF2, 0x0F1419), (0xFF7FAE, 0x0F1419), (0x3FD0BB, 0x0F1419), (0xD3A06C, 0x0F1419),
        (0xA9B5C0, 0x0F1419),
    ])
    private static let heftSubjectsLight = pairs([
        (0xC8322B, 0xFFFFFF), (0x24456E, 0xFFFFFF), (0xF2B90F, 0x14233A), (0x0B7F74, 0xFFFFFF),
        (0x7A4A21, 0xFFFFFF), (0x3C7D22, 0xFFFFFF), (0x1F66AD, 0xFFFFFF), (0xB54C06, 0xFFFFFF),
        (0xA3264F, 0xFFFFFF),
    ])
    private static let heftSubjectsDark = pairs([
        (0xC8322B, 0xFFFFFF), (0x3A639A, 0xFFFFFF), (0xF2B90F, 0x14233A), (0x0B7F74, 0xFFFFFF),
        (0x8A5629, 0xFFFFFF), (0x3C7D22, 0xFFFFFF), (0x2A74BF, 0xFFFFFF), (0xB54C06, 0xFFFFFF),
        (0xB02F59, 0xFFFFFF),
    ])
    private static let blockSubjectsLight = pairs([
        (0xFF6B3D, 0x2A0C02), (0x19C2A5, 0x06231E), (0xFFD23F, 0x2A2000), (0x1F5CF0, 0xFFFFFF),
        (0xFF8FAE, 0x33050F), (0x5CC8FF, 0x04202E), (0xB7E34A, 0x1C2603), (0xD8D1C0, 0x1F1C14),
        (0xE5484D, 0x2A0204),
    ])
    private static let blockSubjectsDark = pairs([
        (0xFF6B3D, 0x2A0C02), (0x19C2A5, 0x06231E), (0xFFD23F, 0x2A2000), (0x1F5CF0, 0xFFFFFF),
        (0xFF8FAE, 0x33050F), (0x5CC8FF, 0x04202E), (0xB7E34A, 0x1C2603), (0xE9E4D8, 0x1F1C14),
        (0xE5484D, 0x2A0204),
    ])

    static func palette(_ look: Look, dark: Bool) -> [LookPair] {
        switch look {
        case .linie: return dark ? linieSubjectsDark : linieSubjectsLight
        case .heft: return dark ? heftSubjectsDark : heftSubjectsLight
        case .block: return dark ? blockSubjectsDark : blockSubjectsLight
        }
    }

    /// Fachfarbe: eine eigene oder von WebUntis gelieferte Farbe (`custom`, ARGB oder RGB) hat Vorrang, außer sie ist lila.
    static func subject(_ look: Look, dark: Bool, subject: String, custom: Int64? = nil) -> LookPair {
        if let custom {
            let fill = UInt32(truncatingIfNeeded: custom) & 0xFFFFFF
            if !isPurple(fill) { return LookPair(fill: fill, on: readable(on: fill)) }
        }
        return palette(look, dark: dark)[SubjectPalette.index(for: subject)]
    }

    // MARK: Farbrechnung

    private static func channels(_ color: UInt32) -> [Double] {
        [color >> 16 & 255, color >> 8 & 255, color & 255].map { Double($0) / 255 }
    }

    private static func luminance(_ color: UInt32) -> Double {
        let linear = channels(color).map { $0 <= 0.03928 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    /// Kontrast nach WCAG, 1 bis 21.
    static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    /// Schwarz oder Weiß, je nachdem, was auf der Fläche mehr Kontrast hat.
    static func readable(on fill: UInt32) -> UInt32 {
        contrast(fill, 0x000000) >= contrast(fill, 0xFFFFFF) ? 0x000000 : 0xFFFFFF
    }

    /// Farbton 240° bis 325°. Grau hat keinen Farbton.
    static func isPurple(_ color: UInt32) -> Bool {
        let rgb = channels(color)
        let (r, g, b) = (rgb[0], rgb[1], rgb[2])
        let top = max(r, g, b), spread = top - min(r, g, b)
        guard spread > 0 else { return false }
        var hue: Double
        if top == r { hue = (g - b) / spread } else if top == g { hue = (b - r) / spread + 2 } else { hue = (r - g) / spread + 4 }
        hue = hue < 0 ? hue * 60 + 360 : hue * 60
        return (240...325).contains(hue)
    }

    /// Mischt zu Schwarz (`toWhite` false) oder Weiß; `amount` 0 bis 1.
    static func mix(_ color: UInt32, toWhite: Bool = false, _ amount: Double) -> UInt32 {
        let target = toWhite ? 1.0 : 0.0
        var result: UInt32 = 0
        for channel in channels(color) {
            let mixed = channel * (1 - amount) + target * amount
            result = result << 8 | UInt32((mixed * 255).rounded())
        }
        return result
    }

    /// Vergangener Anteil der Farbfläche: leicht dunkler. Wäre der Text darauf zu schwach, stattdessen heller.
    static func elapsed(_ pair: LookPair) -> UInt32 {
        let darker = mix(pair.fill, 0.10)
        return contrast(darker, pair.on) >= 4.5 ? darker : mix(pair.fill, toWhite: true, 0.14)
    }

    /// Farbe hinter Statusleiste und Navigationsleiste. iOS schreibt dort im Dunkeln weiß, im Hellen schwarz:
    /// Trägt `fill` das nicht (3:1, große Schrift), bleibt es beim Grund.
    static func bar(_ fill: UInt32, canvas: UInt32, dark: Bool) -> UInt32 {
        contrast(fill, dark ? 0xFFFFFF : 0x000000) >= 3 ? fill : canvas
    }

    // MARK: Schriften

    /// Schriftdateien (ohne Endung) und ihre PostScript-Namen, gebaut mit `tool/build_fonts.py`.
    static let fonts: [String: String] = [
        "overpass_regular": "Overpass-Regular", "overpass_semibold": "Overpass-SemiBold",
        "overpass_extrabold": "Overpass-ExtraBold", "overpass_black": "Overpass-Black",
        "playpen_bold": "PlaypenSans-Bold",
        "atkinson_regular": "AtkinsonHyperlegible-Regular", "atkinson_bold": "AtkinsonHyperlegible-Bold",
        "archivo_regular": "Archivo-Regular", "archivo_semibold": "Archivo-SemiBold",
        "archivo_extrabold": "Archivo-ExtraBold", "archivo_wide_black": "ArchivoExpanded-Black",
    ]

    /// Schnitt für Überschriften.
    static func titleFace(_ look: Look) -> String {
        switch look {
        case .linie: return "Overpass-Black"
        case .heft: return "PlaypenSans-Bold"
        case .block: return "ArchivoExpanded-Black"
        }
    }

    /// Schnitt für Text; `weight` 400 bis 900 wie in CSS.
    static func textFace(_ look: Look, weight: Int) -> String {
        switch look {
        case .linie: return weight < 600 ? "Overpass-Regular" : weight < 700 ? "Overpass-SemiBold" : weight < 900 ? "Overpass-ExtraBold" : "Overpass-Black"
        case .heft: return weight < 600 ? "AtkinsonHyperlegible-Regular" : "AtkinsonHyperlegible-Bold"
        case .block: return weight < 600 ? "Archivo-Regular" : weight < 700 ? "Archivo-SemiBold" : "Archivo-ExtraBold"
        }
    }
}
