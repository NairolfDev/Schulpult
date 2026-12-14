import Foundation
import XCTest
@testable import SchulpultContract

final class MoodleQuizLinkTests: XCTestCase {
    func testQuizRowsLinkToTheBrowserStartPage() throws {
        let json = #"{"quizzes":[{"id":4,"name":"Test 1","coursemodule":77},{"id":5,"name":"Test 2"}]}"#
        let quizzes = try MoodleModels.items(Data(json.utf8), key: "quizzes", kind: "quiz")
        XCTAssertEqual(quizzes[0].link, "https://www.eduvidual.at/mod/quiz/view.php?id=77")
        XCTAssertNil(quizzes[1].link)
        let attempts = try MoodleModels.items(Data(#"{"attempts":[{"id":9,"state":"finished","coursemodule":3}]}"#.utf8), key: "attempts", kind: "attempt", titleKey: "state")
        XCTAssertNil(attempts[0].link)
    }

    func testCachedItemsWithoutLinkStillDecode() throws {
        let old = #"{"id":1,"title":"A","detail":"","kind":"quiz"}"#
        XCTAssertNil(try JSONDecoder().decode(MoodleItem.self, from: Data(old.utf8)).link)
    }
}
