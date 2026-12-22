import CryptoKit
import Foundation
import XCTest
@testable import SchulpultContract

final class EduvidualExtrasTests: XCTestCase {
    private func link(_ passport: String, site: String, token: String) -> String {
        let hash = Insecure.MD5.hash(data: Data((site + passport).utf8)).map { String(format: "%02x", $0) }.joined()
        return "moodlemobile://token=" + Data("\(hash):::\(token):::privat".utf8).base64EncodedString()
    }

    func testSsoLinkNeedsTheOwnPassport() throws {
        let block = Superschul.block("ssoLink")
        let site = try XCTUnwrap(block["site"] as? String), passport = try XCTUnwrap(block["passport"] as? String), token = try XCTUnwrap(block["token"] as? String)
        XCTAssertEqual(EduvidualSSO.scheme, block["scheme"] as? String)
        XCTAssertEqual(EduvidualSite.address, site)
        let good = link(passport, site: site, token: token)
        XCTAssertEqual(EduvidualSSO.token(from: good, passport: passport), token)
        XCTAssertEqual(EduvidualSSO.token(from: link(passport, site: "https://eduvidual.at", token: token), passport: passport), token)
        XCTAssertEqual(EduvidualSSO.token(from: good.replacingOccurrences(of: "=", with: "").replacingOccurrences(of: "token", with: "token="), passport: passport), token, "ohne Auffüllzeichen")
        XCTAssertNil(EduvidualSSO.token(from: link("fremd", site: site, token: token), passport: passport))
        XCTAssertNil(EduvidualSSO.token(from: link("", site: site, token: token), passport: ""))
        XCTAssertNil(EduvidualSSO.token(from: link(passport, site: "https://fremd.example", token: token), passport: passport))
        XCTAssertNil(EduvidualSSO.token(from: "moodlemobile://token=%%%", passport: passport))
        XCTAssertNil(EduvidualSSO.token(from: link(passport, site: site, token: ""), passport: passport))
    }

    func testSsoLaunchURL() throws {
        let passport = EduvidualSSO.passport()
        XCTAssertNotNil(passport.range(of: "^[0-9a-f]{32}$", options: .regularExpression))
        XCTAssertNotEqual(passport, EduvidualSSO.passport())
        let url = try XCTUnwrap(EduvidualSSO.launchURL(passport: passport))
        XCTAssertEqual(url.absoluteString, "https://www.eduvidual.at/admin/tool/mobile/launch.php?service=moodle_mobile_app&passport=\(passport)&urlscheme=moodlemobile")
    }

    func testEventsGradesAndConversations() throws {
        let events = Data(#"{"events":[{"id":2,"name":"B","timestart":200,"course":{"fullname":"D"},"location":"Aula"},{"id":1,"name":"A","timesort":100},{"id":3,"name":"ohne Zeit"}]}"#.utf8)
        XCTAssertEqual(try EduvidualEvent.parse(events).map(\.id), [1, 2])
        XCTAssertEqual(try EduvidualEvent.parse(events).last?.place, "Aula")
        let grades = Data(#"{"grades":[{"courseid":7,"grade":"1,50"},{"courseid":8,"grade":"-"}]}"#.utf8)
        XCTAssertEqual(try EduvidualCourseGrade.parse(grades), [EduvidualCourseGrade(id: 7, grade: "1,50")])
        let talks = Data(#"{"conversations":[{"id":4,"name":"Gruppe","unreadcount":null,"messages":[]},{"id":5,"name":"","unreadcount":2,"members":[{"id":1,"fullname":"Ich"},{"id":9,"fullname":"Lehrerin"}],"messages":[{"text":"<p>Hallo</p>","timecreated":10}]}]}"#.utf8)
        let list = try EduvidualConversation.parse(talks, me: 1)
        XCTAssertEqual(list.map(\.id), [5, 4])
        XCTAssertEqual(list[0].name, "Lehrerin")
        XCTAssertEqual(list[0].unread, 2)
        XCTAssertEqual(list[0].last, "Hallo")
        XCTAssertThrowsError(try EduvidualConversation.parse(Data(#"{"exception":"x"}"#.utf8), me: 1))
    }

    func testDirectMessages() throws {
        let data = Data(#"{"members":[{"id":9,"fullname":"Lehrerin"}],"messages":[{"id":2,"useridfrom":1,"text":"b &lt; c","timecreated":20},{"id":1,"useridfrom":9,"text":"a","timecreated":10}]}"#.utf8)
        let list = try EduvidualDirectMessage.parse(data, me: 1)
        XCTAssertEqual(list.map(\.mine), [false, true])
        XCTAssertEqual(list.map(\.sender), ["Lehrerin", ""])
        XCTAssertTrue(EduvidualDirectMessage.contains(list, text: "b < c\n", since: Date(timeIntervalSince1970: 15)))
        XCTAssertFalse(EduvidualDirectMessage.contains(list, text: "a", since: Date(timeIntervalSince1970: 0)), "nur eigene")
        XCTAssertFalse(EduvidualDirectMessage.contains(list, text: "b < c", since: Date(timeIntervalSince1970: 25)))
        XCTAssertEqual(EduvidualDirectMessage.sendFields(conversation: 5, text: "<b>")["messages[0][text]"], "&lt;b&gt;")
        XCTAssertEqual(try EduvidualDirectMessage.confirmed(Data(#"[{"id":7}]"#.utf8)), 7)
        XCTAssertThrowsError(try EduvidualDirectMessage.confirmed(Data(#"{"exception":"x"}"#.utf8)))
    }
}
