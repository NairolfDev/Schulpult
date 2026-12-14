import XCTest
@testable import SchulpultContract

final class AbsenceReportTests: XCTestCase {
    func testWholeDayBodyMatchesFlutter() throws {
        let report = AbsenceReport(start: 20261215, end: 20261216, reason: .doctor, note: " Zahnarzt ")
        let json = try JSONSerialization.jsonObject(with: report.body(studentID: 42)) as? [String: Any]
        XCTAssertEqual(json?["studentId"] as? Int, 42)
        XCTAssertEqual(json?["startDate"] as? String, "20261215")
        XCTAssertEqual(json?["endDate"] as? String, "20261216")
        XCTAssertEqual(json?["startTime"] as? Int, 0)
        XCTAssertEqual(json?["endTime"] as? Int, 2359)
        XCTAssertEqual(json?["reason"] as? String, "Arzttermin")
        XCTAssertEqual(json?["text"] as? String, "Zahnarzt")
    }

    func testTimedBodyAndValidation() throws {
        var report = AbsenceReport(start: 20261215, end: 20261215, wholeDay: false, from: 930, until: 1115, reason: .illness)
        let json = try JSONSerialization.jsonObject(with: report.body(studentID: 1)) as? [String: Any]
        XCTAssertEqual(json?["startTime"] as? Int, 930)
        XCTAssertEqual(json?["endTime"] as? Int, 1115)
        XCTAssertEqual(json?["reason"] as? String, "Krankheit")
        XCTAssertTrue(report.isValid)
        report.until = 930
        XCTAssertFalse(report.isValid)
        report.wholeDay = true
        XCTAssertTrue(report.isValid)
        report.end = 20261214
        XCTAssertFalse(report.isValid)
        XCTAssertFalse(AbsenceReport(start: 20261301, end: 20261301).isValid)
    }
}
