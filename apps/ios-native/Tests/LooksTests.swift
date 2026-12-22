import Foundation
import XCTest
#if canImport(CoreText)
import CoreText
#endif
@testable import SchulpultContract

final class LooksTests: XCTestCase {
    private let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    private var root: URL { app.deletingLastPathComponent().deletingLastPathComponent() }

    private func fixture() throws -> [String: Any] {
        let data = try Data(contentsOf: root.appendingPathComponent("spec/fixtures/looks.json"))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func look(_ look: Look) throws -> [String: Any] {
        let looks = try XCTUnwrap(fixture()["looks"] as? [String: Any])
        return try XCTUnwrap(looks[look.rawValue] as? [String: Any])
    }

    private func hex(_ value: UInt32) -> String { String(format: "#%06X", value) }

    /// Rollenname → Wert, gelesen über die Eigenschaftsnamen.
    private func roles(_ tokens: LookTokens) -> [String: String] {
        var result: [String: String] = [:]
        for child in Mirror(reflecting: tokens).children {
            guard let name = child.label else { continue }
            if let value = child.value as? UInt32 { result[name] = hex(value) }
        }
        return result
    }

    func testEveryTokenMatchesTheFixture() throws {
        XCTAssertEqual(try fixture()["order"] as? [String], Look.allCases.map(\.rawValue))
        XCTAssertEqual(try fixture()["default"] as? String, Look.of(nil).rawValue)
        for look in Look.allCases {
            let expected = try self.look(look)
            let light = try XCTUnwrap(expected["light"] as? [String: String])
            let dark = try XCTUnwrap(expected["dark"] as? [String: String])
            let amoled = try XCTUnwrap(expected["amoled"] as? [String: String])
            XCTAssertEqual(roles(Looks.tokens(look, dark: false)), light, look.rawValue)
            XCTAssertEqual(roles(Looks.tokens(look, dark: true)), dark, look.rawValue)
            XCTAssertEqual(roles(Looks.tokens(look, dark: true, amoled: true)), dark.merging(amoled) { $1 }, look.rawValue)
            XCTAssertEqual(roles(Looks.tokens(look, dark: false, amoled: true)), light, "AMOLED wirkt nur im Dunkeln")

            let radius = try XCTUnwrap(expected["radius"] as? [String: Double])
            XCTAssertEqual(Looks.radius(look), LookRadius(card: radius["card"] ?? -1, control: radius["control"] ?? -1, tile: radius["tile"] ?? -1))
            let name = try XCTUnwrap(expected["name"] as? [String: String]), claim = try XCTUnwrap(expected["claim"] as? [String: String])
            for language in ["de", "en"] {
                XCTAssertEqual(look.title(language), name[language])
                XCTAssertEqual(look.claim(language), claim[language])
            }
        }
    }

    func testSubjectPairsMatchTheFixture() throws {
        for look in Look.allCases {
            let subjects = try XCTUnwrap(self.look(look)["subjects"] as? [String: [[String]]])
            for (mode, dark) in [("light", false), ("dark", true)] {
                let expected = try XCTUnwrap(subjects[mode])
                XCTAssertEqual(Looks.palette(look, dark: dark).map { [hex($0.fill), hex($0.on)] }, expected)
                for code in ["AM", "D", "E", "GGP", "BSPK", ""] {
                    let pair = Looks.subject(look, dark: dark, subject: code)
                    XCTAssertEqual([hex(pair.fill), hex(pair.on)], expected[SubjectPalette.index(for: code)], code)
                }
            }
        }
    }

    func testUnknownLookIsLinie() {
        for key in [nil, "", "purple", "LINIE", "units"] { XCTAssertEqual(Look.of(key), .linie) }
        XCTAssertEqual(Look.of("heft"), .heft)
        XCTAssertEqual(Look.of("block"), .block)
    }

    func testCustomSubjectColors() {
        for look in Look.allCases {
            for dark in [false, true] {
                let own = Looks.subject(look, dark: dark, subject: "AM")
                for purple: Int64 in [0xFF7C3AED, 0x7C3AED, 0xFF4F46E5, 0xC026D3] {
                    XCTAssertEqual(Looks.subject(look, dark: dark, subject: "AM", custom: purple), own, "lila: eigene Palette")
                }
                XCTAssertEqual(Looks.subject(look, dark: dark, subject: "AM", custom: 0xFFFFFFFF), LookPair(fill: 0xFFFFFF, on: 0x000000))
                XCTAssertEqual(Looks.subject(look, dark: dark, subject: "AM", custom: 0xFF000000), LookPair(fill: 0x000000, on: 0xFFFFFF))
                XCTAssertEqual(Looks.subject(look, dark: dark, subject: "AM", custom: 0xFF2563EB).fill, 0x2563EB)
            }
        }
        for gray: UInt32 in stride(from: 0, through: 0xFFFFFF, by: 0x010101) {
            XCTAssertGreaterThanOrEqual(Looks.contrast(gray, Looks.readable(on: gray)), 4.5)
        }
    }

    func testNothingIsPurple() {
        XCTAssertTrue(Looks.isPurple(0x7C3AED))
        XCTAssertTrue(Looks.isPurple(0x4F46E5))
        XCTAssertFalse(Looks.isPurple(0xDB2777))
        XCTAssertFalse(Looks.isPurple(0x2563EB))
        XCTAssertFalse(Looks.isPurple(0x808080))
        for look in Look.allCases {
            for dark in [false, true] {
                for pair in Looks.palette(look, dark: dark) { XCTAssertFalse(Looks.isPurple(pair.fill), hex(pair.fill)) }
            }
        }
    }

    /// Paare, die die Bausteine zusätzlich zu `tool/check_looks.py` benutzen.
    func testTextOnBlocksStaysReadable() throws {
        for look in Look.allCases {
            for (dark, amoled) in [(false, false), (true, false), (true, true)] {
                let t = Looks.tokens(look, dark: dark, amoled: amoled)
                let name = "\(look.rawValue) \(dark) \(amoled)"
                var pairs = Looks.palette(look, dark: dark).map { ($0.on, Looks.elapsed($0)) }
                pairs += [(t.onNow, Looks.elapsed(LookPair(fill: t.now, on: t.onNow))), (t.canvas, t.text1), (t.header, t.onHeader)]
                for status in [t.cancelled, t.success, t.exam, t.homework, t.substitution, t.roomChange, t.accent, t.text2] {
                    pairs += [t.canvas, t.surface, t.nested].map { (status, $0) }
                }
                if look == .heft { pairs.append((Looks.readable(on: t.past), t.past)) }
                if look == .block { pairs.append((t.text2, t.past)) }
                if look != .linie { pairs.append((t.text2, t.header)) }
                for (text, fill) in pairs { XCTAssertGreaterThanOrEqual(Looks.contrast(text, fill), 4.5, "\(name): \(hex(text)) auf \(hex(fill))") }
            }
        }
        let red = LookPair(fill: 0xE5484D, on: 0x2A0204)
        XCTAssertGreaterThan(Looks.contrast(Looks.elapsed(red), red.on), Looks.contrast(red.fill, red.on), "heller statt dunkler")
    }

    /// Hinter der Statusleiste steht der Kopf nur, wenn die Systemschrift (dunkel: weiß) darauf lesbar bleibt.
    func testBarKeepsSystemTextReadable() {
        for look in Look.allCases {
            for dark in [false, true] {
                let t = Looks.tokens(look, dark: dark)
                for fill in [t.header, t.now] + Looks.palette(look, dark: dark).map(\.fill) {
                    XCTAssertGreaterThanOrEqual(Looks.contrast(Looks.bar(fill, canvas: t.canvas, dark: dark), dark ? 0xFFFFFF : 0x000000), 3)
                }
            }
        }
        let light = Looks.tokens(.linie, dark: false), dark = Looks.tokens(.linie, dark: true)
        XCTAssertEqual(Looks.bar(light.header, canvas: light.canvas, dark: false), light.header)
        XCTAssertEqual(Looks.bar(dark.header, canvas: dark.canvas, dark: true), dark.canvas)
    }

    /// Namen laut `tool/build_fonts.py`, Dateien in beiden Apps, Einträge in `UIAppFonts`.
    func testFontsAreBundledUnderTheirPostScriptNames() throws {
        let script = try String(contentsOf: root.appendingPathComponent("tool/build_fonts.py"), encoding: .utf8)
        let pattern = try NSRegularExpression(pattern: #"\("([a-z_]+)", "[^"]+", "([^"]+)", "([^"]+)", \d+, \{"#)
        var built: [String: String] = [:]
        for match in pattern.matches(in: script, range: NSRange(script.startIndex..., in: script)) {
            let parts = (1...3).compactMap { Range(match.range(at: $0), in: script).map { String(script[$0]) } }
            guard parts.count == 3 else { continue }
            built[parts[0]] = parts[1].replacingOccurrences(of: " ", with: "") + "-" + parts[2]
        }
        XCTAssertEqual(Looks.fonts, built)

        let faces = Look.allCases.flatMap { look in [Looks.titleFace(look)] + [400, 500, 600, 700, 800, 900].map { Looks.textFace(look, weight: $0) } }
        XCTAssertEqual(Set(faces), Set(Looks.fonts.values), "jede Datei wird benutzt, jeder Schnitt hat eine")

        let project = try String(contentsOf: app.appendingPathComponent("project.yml"), encoding: .utf8)
        XCTAssertEqual(project.components(separatedBy: "UIAppFonts:").count - 1, 2, "iPhone und Uhr")
        for (file, name) in Looks.fonts {
            XCTAssertEqual(project.components(separatedBy: "\(file).ttf").count - 1, 2, file)
            for target in ["Phone", "Watch"] {
                let url = app.appendingPathComponent("\(target)/Fonts/\(file).ttf")
                let data = try Data(contentsOf: url)
                XCTAssertEqual(data, try Data(contentsOf: root.appendingPathComponent("assets/fonts/\(file).ttf")), "\(target)/\(file)")
                #if canImport(CoreText)
                let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor]
                let descriptor = try XCTUnwrap(descriptors?.first, file)
                XCTAssertEqual(CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute) as? String, name)
                #endif
            }
        }
    }
}
