import Foundation
import XCTest
@testable import SchulpultContract

final class AbsenceStatsTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func entry(_ start: Int, _ end: Int, from: Int = 0, until: Int = 1440, status: AbsenceEntry.Status = .open, deadline: Int? = nil) -> AbsenceEntry {
        AbsenceEntry(start: start, end: end, from: from, until: until, status: status, reason: "", deadline: deadline)
    }

    func testUnitsWithoutTimegrid() {
        XCTAssertEqual(AbsenceStats.units(entry(20261214, 20261214), calendar: calendar), 11)
        XCTAssertEqual(AbsenceStats.units(entry(20261214, 20261214, from: 480, until: 530), calendar: calendar), 1)
        XCTAssertEqual(AbsenceStats.units(entry(20261219, 20261220), calendar: calendar), 0)
        XCTAssertEqual(AbsenceStats.units(entry(20261211, 20261214), calendar: calendar), 22)
        XCTAssertEqual(AbsenceStats.units(entry(20261345, 20261345), calendar: calendar), 0)
    }

    func testParsesStatusTimesAndOrder() throws {
        let json = #"{"data":{"absences":[{"startDate":20261210,"startTime":800,"endTime":850,"isExcused":true},{"startDate":20261214,"endDate":20261214,"startTime":800,"endTime":850,"isExcused":false,"reason":"Krank","deadline":20261218},{"startDate":"2026-12-01","excused":"1"},{"startDate":20261101}]}}"#
        let rows = try AbsenceStats.entries(from: Data(json.utf8))
        XCTAssertEqual(rows.map(\.start), [20261214, 20261210, 20261201, 20261101])
        XCTAssertEqual(rows[0].status, .open)
        XCTAssertEqual(rows[0].from, 480)
        XCTAssertEqual(rows[0].until, 530)
        XCTAssertEqual(rows[0].reason, "Krank")
        XCTAssertEqual(rows[0].deadline, 20261218)
        XCTAssertEqual(rows[1].status, .excused)
        XCTAssertEqual(rows[2].status, .excused)
        XCTAssertEqual(rows[3].status, .unknown)
        XCTAssertEqual(rows[3].until, 1440)
        XCTAssertThrowsError(try AbsenceStats.entries(from: Data(#"{"error":"x"}"#.utf8)))
    }

    func testSummaryCountsOnlyTheSchoolYear() {
        let rows = [entry(20261214, 20261214, from: 480, until: 530),
                    entry(20261210, 20261210, from: 480, until: 530, status: .excused),
                    entry(20261211, 20261211, from: 480, until: 530, status: .unknown),
                    entry(20260610, 20260610, from: 480, until: 530)]
        let year = AbsenceStats.schoolYear(containing: calendar.date(from: DateComponents(year: 2026, month: 12, day: 14))!, calendar: calendar)
        XCTAssertEqual(year, 20260901...20270715)
        XCTAssertEqual(AbsenceStats.summary(rows, year: year, calendar: calendar),
                       AbsenceSummary(excusedHours: 1, openHours: 1, unknownHours: 1, openEntries: 1))
        let spring = AbsenceStats.schoolYear(containing: calendar.date(from: DateComponents(year: 2027, month: 3, day: 1))!, calendar: calendar)
        XCTAssertEqual(spring, 20260901...20270715)
    }

    func testDeadlines() {
        XCTAssertEqual(AbsenceStats.deadline(entry(20261214, 20261214), defaultDays: 7, calendar: calendar), 20261221)
        XCTAssertEqual(AbsenceStats.deadline(entry(20261214, 20261214, deadline: 20261218), defaultDays: 7, calendar: calendar), 20261218)
        let rows = [entry(20261201, 20261201), entry(20261210, 20261210), entry(20261211, 20261211, status: .excused, deadline: 20261215)]
        XCTAssertEqual(AbsenceStats.nextDeadline(rows, today: 20261214, defaultDays: 7, calendar: calendar), 20261217)
        XCTAssertNil(AbsenceStats.nextDeadline(rows, today: 20270101, defaultDays: 7, calendar: calendar))
    }
}
