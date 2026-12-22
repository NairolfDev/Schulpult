import Foundation
import XCTest
@testable import SchulpultContract

final class SafePageTests: XCTestCase {
    private let png = Data([0x89, 0x50, 0x4E, 0x47, 0, 0, 0, 0, 0, 0, 0, 0])

    func testImagesBecomeDataAndEverythingElseLoadsNothing() {
        let html = #"<p onclick="x()">Hallo</p><script>böse()</script><img class="a" src="https://www.eduvidual.at/pluginfile.php/1/a.png?x=1&amp;y=2" srcset="b 2x" alt="A"><img src='https://fremd.example/b.png' alt="B &lt;"><iframe src="https://fremd.example"></iframe><img src="/theme/image.php/x" alt="Flagge">"#
        let sources = SafePage.imageSources(html)
        XCTAssertEqual(sources.first, "https://www.eduvidual.at/pluginfile.php/1/a.png?x=1&y=2")
        let clean = SafePage.clean(html, images: [sources[0]: "data:image/png;base64,AAAA"])
        XCTAssertTrue(clean.contains(#"<img src="data:image/png;base64,AAAA" class="a" alt="A">"#), clean)
        XCTAssertNil(clean.range(of: "src=[\"']?http", options: .regularExpression), clean)
        for word in ["script", "iframe", "onclick", "srcset", "fremd.example", "Flagge"] { XCTAssertFalse(clean.contains(word), word) }
        XCTAssertTrue(clean.contains("<em>[B"))
        XCTAssertTrue(clean.contains("Hallo"))
    }

    func testNoTokenSurvives() {
        let html = #"<a href="https://www.eduvidual.at/x?wstoken=geheim1&a=1">A</a><img src="https://www.eduvidual.at/webservice/pluginfile.php/1/a.png?token=geheim2"><a href="https://www.eduvidual.at/tokenpluginfile.php/geheim3/1/a">B</a>"#
        XCTAssertFalse(SafePage.imageSources(html).joined().contains("geheim"))
        let page = SafePage.document(SafePage.clean(html, images: [:]), css: "", language: "de")
        XCTAssertFalse(page.contains("geheim"), page)
        XCTAssertTrue(page.contains("a=1"))
    }

    func testAnswersAreNeverChanged() {
        let html = #"<input name="q" value="x onto=3 token=abc href=y"><textarea name="t">once = 1 token=abc</textarea><p>once = 1 token=abc</p>"#
        XCTAssertEqual(SafePage.clean(html), html)
    }

    func testPolicyBlocksScriptsUnlessTheyCarryTheNonce() {
        let page = SafePage.document("x", css: "", language: "de")
        XCTAssertTrue(page.contains("default-src 'none'; img-src data:; style-src 'unsafe-inline'; script-src 'none'"))
        let quiz = SafePage.quiz([QuizQuestion(slot: 1, number: "1", type: "essay", html: "<script>a</script><textarea name='q1:1_answer'></textarea>", status: "", blocked: false),
                                  QuizQuestion(slot: 2, number: "2", type: "ddwtos", html: "<p>Ziehen</p>", status: "", blocked: false)],
                                 images: [:], script: "/*form.js*/", nonce: "N1", css: "", language: "de")
        XCTAssertTrue(quiz.contains("script-src 'nonce-N1'"))
        XCTAssertEqual(quiz.components(separatedBy: "<script").count - 1, 2, "nur die eigenen")
        XCTAssertEqual(quiz.components(separatedBy: "<script nonce=\"N1\">").count - 1, 2)
        XCTAssertTrue(quiz.contains(#"data-q="app"><textarea"#))
        XCTAssertTrue(quiz.contains(#"data-q="browser""#))
    }

    func testOnlyImagesUpToTheLimitAreEmbedded() {
        XCTAssertEqual(SafePage.dataURI(png)?.hasPrefix("data:image/png;base64,"), true)
        XCTAssertNil(SafePage.dataURI(Data("<html>".utf8)))
        XCTAssertNil(SafePage.dataURI(Data()))
        XCTAssertNil(SafePage.dataURI(png + Data(count: SafePage.maxImageBytes)))
    }

    func testStylesComeFromTheLookWithoutPurple() throws {
        for look in Look.allCases {
            let css = SafePage.css(look: look, amoled: false, dark: nil)
            XCTAssertTrue(css.contains(String(format: "--bg:#%06X", Looks.tokens(look, dark: false).canvas)))
            XCTAssertTrue(css.contains(String(format: "--bg:#%06X", Looks.tokens(look, dark: true).canvas)))
            let regex = try NSRegularExpression(pattern: "#([0-9A-F]{6})")
            for match in regex.matches(in: css, range: NSRange(css.startIndex..., in: css)) {
                let color = try XCTUnwrap(UInt32(css[XCTUnwrap(Range(match.range(at: 1), in: css))], radix: 16))
                XCTAssertFalse(Looks.isPurple(color), String(format: "%06X", color))
            }
        }
    }

    func testJSONLiteralCannotEndTheScript() {
        XCTAssertFalse(SafePage.json("</script>").contains("</"))
        XCTAssertEqual(SafePage.json([QuizField(name: "a", value: "b\"")]).contains(#"b\""#), true)
    }
}
