import XCTest
@testable import SchulpultContract

final class UntisQRTests: XCTestCase {
    private let secret = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
    func testQRParsing() throws {
        let login = try UntisQR.parse("Code: UNTIS://setschool?URL=https%3A%2F%2Funtis.example%2FWebUntis&schoolname=Demo%20School&username=demo&secret=\(secret)")
        XCTAssertEqual(login.server, "untis.example")
        XCTAssertEqual(login.school, "Demo School")
        XCTAssertEqual(login.username, "demo")
        XCTAssertEqual(login.secret, secret)
        XCTAssertThrowsError(try UntisQR.parse("untis://setschool?url=user%40untis.example&school=s&user=u&key=\(secret)"))
        XCTAssertThrowsError(try UntisQR.parse("untis://setschool?url=untis.example&school=s&user=u&key=BAD!"))
        XCTAssertThrowsError(try UntisQR.parse("untis://setschool?url=untis.example&school=s&key=\(secret)"))
    }
    func testRFC6238SixDigitVectors() throws {
        XCTAssertEqual(try UntisQR.totp(secret, seconds: 59), 287082)
        XCTAssertEqual(try UntisQR.totp(secret, seconds: 1111111109), 81804)
        XCTAssertEqual(try UntisQR.totp(secret, seconds: 1234567890), 5924)
    }
    func testLegacyCredentialsDecode() throws {
        let json = #"{"server":"example.com","school":"s","username":"u","password":"p"}"#
        let login = try JSONDecoder().decode(SchoolLogin.self, from: Data(json.utf8))
        XCTAssertNil(login.secret)
        XCTAssertEqual(login.password, "p")
    }
}
