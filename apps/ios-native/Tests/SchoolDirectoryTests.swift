import XCTest
@testable import SchulpultContract

final class SchoolDirectoryTests: XCTestCase {
    func testParsesSchools() throws {
        let json = #"{"result":{"schools":[{"displayName":"HTL Wien","address":"Wien","server":"htl.webuntis.com","loginName":"htl"},{"displayName":"Leer","server":"","loginName":"x"}]}}"#
        let hits = try SchoolDirectory.parse(Data(json.utf8))
        XCTAssertEqual(hits, [SchoolHit(name: "HTL Wien", address: "Wien", server: "htl.webuntis.com", loginName: "htl")])
    }

    func testTooManyResults() {
        let json = #"{"error":{"code":-6003,"message":"too many"}}"#
        XCTAssertThrowsError(try SchoolDirectory.parse(Data(json.utf8))) { XCTAssertEqual($0 as? SchoolDirectory.SearchError, .tooMany) }
    }

    func testShortQueryHasNoRequest() {
        XCTAssertNil(SchoolDirectory.request("ab"))
        XCTAssertNotNil(SchoolDirectory.request("abc"))
    }

    func testSubjectColorIsStableAndNeverEmptyCrash() {
        XCTAssertEqual(SubjectPalette.index(for: ""), 7)
        XCTAssertEqual(SubjectPalette.index(for: " ggp "), SubjectPalette.index(for: "GGP"))
        XCTAssertTrue(SubjectPalette.hues.indices.contains(SubjectPalette.index(for: "Mathematik")))
    }
}
