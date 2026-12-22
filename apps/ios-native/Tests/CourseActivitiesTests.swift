import Foundation
import XCTest
@testable import SchulpultContract

final class CourseActivitiesTests: XCTestCase {
    private func sections(_ json: String) throws -> [SchoolCourseSection] { try SchoolModels.courseContents(from: Data(json.utf8)) }
    private func activity(_ fields: String) throws -> SchoolCourseActivity {
        try XCTUnwrap(sections(#"[{"id":1,"name":"A","modules":[{"id":9,"name":"X",\#(fields)}]}]"#).first?.activities.first)
    }

    func testCourseContentsFixture() throws {
        let block = Superschul.block("courseContents")
        let list = try SchoolModels.courseContents(from: Superschul.data(block["response"]))
        XCTAssertEqual(list.first?.summary, "<p>Einstieg</p>")
        let got = list.flatMap(\.activities).map { item -> [String: Any] in
            var row: [String: Any] = ["id": item.id, "opens": item.opens.rawValue, "tick": item.tick.rawValue]
            if let done = item.done { row["done"] = done }
            if let hint = item.hint { row["hint"] = hint }
            return row
        }
        XCTAssertEqual(got as NSArray, block["expected"] as? NSArray)
        XCTAssertEqual(list[0].activities[4].text, "<p>Bitte lesen</p>")
    }

    /// Review Focus 4: leerer Kurs, gesperrter Abschnitt, unbekannte Art.
    func testEmptyLockedAndUnknown() throws {
        XCTAssertEqual(try sections("[]").count, 0)
        XCTAssertEqual(try sections(#"[{"id":1,"name":"Leer","modules":[]}]"#).first?.activities.count, 0)
        XCTAssertEqual(try sections(#"[{"id":1,"name":"Zu","modules":[],"uservisible":false,"availabilityinfo":"<b>Ab Montag</b>"}]"#).first?.hint, "Ab Montag")
        XCTAssertEqual(try sections(#"[{"id":1,"name":"Zu","modules":[],"uservisible":false}]"#).first?.hint, "")
        XCTAssertNil(try sections(#"[{"id":1,"name":"Offen","modules":[]}]"#).first?.hint)
        XCTAssertEqual(try activity(#""modname":"kaltura","instance":3"#).opens, .web)
        for module in ["h5pactivity", "hvp", "lesson", "scorm", "bigbluebuttonbn", "workshop", "data"] {
            XCTAssertEqual(try activity(#""modname":"\#(module)","instance":3"#).opens, .web, module)
        }
        XCTAssertEqual(try activity(#""instance":3"#).opens, .web)
        XCTAssertEqual(try activity(#""modname":"resource""#).opens, .files)
        XCTAssertEqual(try activity(#""modname":"url""#).opens, .link)
        XCTAssertEqual(try activity(#""modname":"page""#).opens, .web, "ältere Zwischenspeicher ohne Nummer")
        XCTAssertThrowsError(try sections(#"{"exception":"x"}"#))
    }

    func testOldCacheStillDecodes() throws {
        let old = Data(#"[{"id":1,"name":"A","activities":[{"id":9,"name":"X","module":"assign","tracking":1,"state":1}]}]"#.utf8)
        let item = try XCTUnwrap(JSONDecoder().decode([SchoolCourseSection].self, from: old).first?.activities.first)
        XCTAssertEqual(item.done, true)
        XCTAssertEqual(item.opens, .web)
    }

    func testOnlyOfferedFunctionsOpenInTheApp() throws {
        let page = try activity(#""modname":"page","instance":3"#)
        XCTAssertEqual(page.opens(offered: []), .web)
        XCTAssertEqual(page.opens(offered: ["mod_page_get_pages_by_courses"]), .page)
        XCTAssertEqual(try activity(#""modname":"forum","instance":3"#).opens(offered: []), .forum, "bestehende Ansichten bleiben")
    }

    func testBrowserAddressIsAlwaysEduvidual() throws {
        XCTAssertEqual(try activity(#""modname":"hvp","url":"https://fremd.example/x""#).browserURL.absoluteString, "https://www.eduvidual.at/mod/hvp/view.php?id=9")
        XCTAssertEqual(EduvidualSite.activity("../x", id: 9).host, "www.eduvidual.at")
        XCTAssertFalse(EduvidualSite.activity("a?b=c", id: 9).absoluteString.contains("b=c"))
        for (address, own) in [("https://www.eduvidual.at/x", true), ("https://eduvidual.at/", true), ("http://www.eduvidual.at/", false), ("https://eduvidual.at.fremd.example/", false),
                               ("https://user@www.eduvidual.at/", false), ("https://www.eduvidual.at:8443/", false), ("about:blank", false)] {
            XCTAssertEqual(EduvidualSite.isOwn(URL(string: address)), own, address)
        }
    }

    func testTickingIsVisibleAtOnceAndCanBeTakenBack() throws {
        let before = try sections(#"[{"id":1,"name":"A","modules":[{"id":9,"name":"X","modname":"page","instance":1,"completion":1,"completiondata":{"state":0}},{"id":8,"name":"Y","completion":1,"completiondata":{"state":1}}]}]"#)
        let after = before.ticking(9, done: true)
        XCTAssertEqual(after[0].activities.map(\.done), [true, true])
        XCTAssertEqual(after.ticking(9, done: false)[0].activities.map(\.done), [false, true])
        XCTAssertNoThrow(try CourseModels.validateTick(Data(#"{"status":true,"warnings":[]}"#.utf8)))
        XCTAssertThrowsError(try CourseModels.validateTick(Data(#"{"status":false}"#.utf8)))
    }

    func testBookChaptersFollowTheContentsTable() throws {
        let toc = #"[{\"title\":\"Eins\",\"href\":\"12/index.html\",\"subitems\":[{\"title\":\"Eins A\",\"href\":\"15/index.html\"}]},{\"title\":\"Zwei\",\"href\":\"11/index.html\"}]"#
        let file = { (id: Int, name: String) in #"{"type":"file","filename":"\#(name)","filepath":"/\#(id)/","fileurl":"https://www.eduvidual.at/webservice/pluginfile.php/1/mod_book/chapter/\#(id)/\#(name)"}"# }
        let book = try activity(#""modname":"book","contents":[{"type":"content","filename":"structure","content":"\#(toc)"},\#(file(11, "index.html")),\#(file(12, "index.html")),\#(file(12, "bild.png")),\#(file(15, "index.html"))]"#)
        XCTAssertEqual(book.opens, .book)
        XCTAssertEqual(book.chapters?.map(\.title), ["Eins", "Eins A", "Zwei"])
        XCTAssertEqual(book.chapters?.first?.file.path, "/12/")
    }

    func testPageGlossaryAndWiki() throws {
        let page = Data(#"{"pages":[{"id":50,"name":"Andere","content":"x"},{"id":51,"name":"Merkblatt","content":"<p>Hallo</p>"}]}"#.utf8)
        XCTAssertEqual(try CourseModels.page(page, instance: 51), CourseText(id: 51, title: "Merkblatt", html: "<p>Hallo</p>"))
        XCTAssertThrowsError(try CourseModels.page(page, instance: 1))
        let glossary = try CourseModels.glossary(Data(#"{"count":3,"entries":[{"id":1,"concept":"Ode","definition":"<p>Gedicht</p>"}]}"#.utf8))
        XCTAssertEqual(glossary.total, 3)
        XCTAssertEqual(glossary.entries.first?.title, "Ode")
        XCTAssertEqual(try CourseModels.wiki(Data(#"{"pages":[{"id":1,"title":"Start","cachedcontent":"<p>A</p>"}]}"#.utf8)).first?.html, "<p>A</p>")
    }

    func testChoiceFixture() throws {
        let block = Superschul.block("choice")
        let options = try CourseModels.choiceOptions(Superschul.data(block["response"]))
        XCTAssertEqual(options.map { [$0.id, $0.text, $0.selectable] as [Any] } as NSArray, block["expected"] as? NSArray)
    }

    func testChoiceRules() throws {
        func option(_ id: Int, _ selectable: Bool, _ checked: Bool = false) -> ChoiceOption { ChoiceOption(id: id, text: "", selectable: selectable, checked: checked, count: 0) }
        var detail = ChoiceDetail(options: [option(1, true), option(2, false), option(3, true)])
        try CourseModels.choiceRules(Data(#"{"choices":[{"id":4,"intro":"<p>Wann?</p>","allowmultiple":false,"allowupdate":false}]}"#.utf8), instance: 4, into: &detail)
        XCTAssertEqual(detail.intro, "Wann?")
        XCTAssertTrue(detail.isValid([1]))
        XCTAssertFalse(detail.isValid([]))
        XCTAssertFalse(detail.isValid([2]), "voll")
        XCTAssertFalse(detail.isValid([1, 3]), "nur eine Antwort")
        detail.multiple = true
        XCTAssertTrue(detail.isValid([1, 3]))
        detail.options[0] = option(1, true, true)
        XCTAssertFalse(detail.isValid([3]), "schon beantwortet")
        detail.canUpdate = true
        XCTAssertTrue(detail.isValid([3]))
        XCTAssertEqual(ChoiceDetail.fields(choice: 4, selection: [3, 1]), ["choiceid": "4", "responses[0]": "1", "responses[1]": "3"])
        XCTAssertEqual(try CourseModels.choiceResults(Data(#"{"options":[{"id":0,"text":"offen"},{"id":1,"text":"Mo","numberofuser":3}]}"#.utf8)), [ChoiceResult(text: "Mo", count: 3)])
    }

    func testFeedback() throws {
        let access = try CourseModels.feedbackAccess(Data(#"{"isopen":true,"cansubmit":true,"isalreadysubmitted":false,"isanonymous":true}"#.utf8))
        XCTAssertTrue(access.open && access.canSubmit && access.anonymous && !access.submitted)
        let page = try CourseModels.feedbackPage(Data(#"{"items":[{"typ":"label","presentation":"<p>Hallo</p>"},{"typ":"multichoice","name":"Gut?","presentation":"r>>>>>Ja|Nein<<<<<1"},{"typ":"textarea","name":"Text","presentation":"30|5"},{"typ":"pagebreak","name":""}],"hasnextpage":true}"#.utf8))
        XCTAssertTrue(page.more)
        XCTAssertEqual(page.questions, [FeedbackQuestion(title: "Hallo", options: []), FeedbackQuestion(title: "Gut?", options: ["Ja", "Nein"]), FeedbackQuestion(title: "Text", options: [])])
    }

    func testOlderDiscussionsAppearOnce() {
        func item(_ id: Int) -> MoodleItem { MoodleItem(id: id, title: "", detail: "", kind: "discussion") }
        XCTAssertEqual(CourseModels.append([item(2), item(3)], to: [item(1), item(2)]).map(\.id), [1, 2, 3])
    }
}
