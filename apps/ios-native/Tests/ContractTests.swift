import Foundation
import XCTest
@testable import SchulpultContract

final class ContractTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        return try Data(contentsOf: root.appendingPathComponent("spec/fixtures/\(name).json"))
    }

    func testWebUntisTimetable() throws {
        let lessons = try SchoolModels.lessons(from: fixture("webuntis"))
        XCTAssertEqual(lessons.count, 1)
        let lesson = try XCTUnwrap(lessons.first)
        XCTAssertEqual(lesson.id, 101)
        XCTAssertEqual(lesson.date, 20261125)
        XCTAssertEqual(lesson.startTime, 800)
        XCTAssertEqual(lesson.endTime, 850)
        XCTAssertEqual(lesson.subject, "DBI")
        XCTAssertEqual(lesson.room, "R1")
    }

    func testEduvidualCoursePage() throws {
        let courses = try SchoolModels.courses(from: fixture("eduvidual"))
        XCTAssertEqual(courses.map(\.id), [701])
        XCTAssertEqual(courses.map(\.title), ["SJ 26/27 5B DBI"])
    }

    func testEduvidualCourseContents() throws {
        let data = Data(#"[{"id":1,"name":"Einführung","modules":[{"id":42,"name":"Aufgabe"}]},{"id":2,"name":"Leer","modules":[]}]"#.utf8)
        let sections = try SchoolModels.courseContents(from: data)
        XCTAssertEqual(sections.map(\.name), ["Einführung", "Leer"])
        XCTAssertEqual(sections[0].activities.map(\.name), ["Aufgabe"])
        XCTAssertTrue(sections[1].activities.isEmpty)
        XCTAssertThrowsError(try SchoolModels.courseContents(from: Data(#"{"exception":"invalid_token"}"#.utf8)))
        XCTAssertThrowsError(try SchoolModels.courseContents(from: Data(#"[{"id":1,"name":"Broken","modules":[{}]}]"#.utf8)))
    }

    func testMoodleAssignmentsAndSubmission() throws {
        let assignments = try MoodleModels.assignments(fixture("eduvidual"))
        XCTAssertEqual(assignments.map(\.id), [301, 302])
        XCTAssertEqual(assignments.map(\.title), ["Übung", "Ohne Frist"])
        XCTAssertTrue(assignments[1].detail.isEmpty)
        let status = try MoodleModels.submission(Data(#"{"lastattempt":{"submission":{"status":"submitted"}},"feedback":{"gradefordisplay":"8 / 10"}}"#.utf8))
        XCTAssertEqual(status.state, "submitted")
        XCTAssertEqual(status.grade, "8 / 10")
        XCTAssertThrowsError(try MoodleModels.assignments(Data(#"{"errorcode":"invalidtoken"}"#.utf8)))
    }
    func testMoodleGradesAndNotifications() throws {
        XCTAssertEqual(try MoodleModels.siteUserID(fixture("eduvidual")), 1)
        XCTAssertThrowsError(try MoodleModels.siteUserID(Data(#"{"userid":0}"#.utf8)))
        let grades = try MoodleModels.grades(Data(#"{"usergrades":[{"gradeitems":[{"itemname":"Übung","gradeformatted":"8,00","rangeformatted":"0–10","percentageformatted":"80 %","feedback":"Gut"}]}]}"#.utf8))
        XCTAssertEqual(grades.first?.grade, "8,00")
        XCTAssertEqual(grades.first?.feedback, "Gut")
        XCTAssertThrowsError(try MoodleModels.grades(Data(#"{"errorcode":"invalidtoken"}"#.utf8)))
        let notifications = try MoodleModels.notifications(fixture("eduvidual_details"))
        XCTAssertEqual(notifications.map(\.id), [4, 3])
        XCTAssertEqual(notifications.map(\.text), ["Aufgabe bewertet", "x"])
        XCTAssertEqual(notifications.map(\.read), [false, true])
        try MoodleModels.validateMarkedRead(Data(#"{"notificationid":4,"warnings":[]}"#.utf8), id: 4)
        XCTAssertThrowsError(try MoodleModels.validateMarkedRead(Data(#"{"notificationid":3,"warnings":[]}"#.utf8), id: 4))
        XCTAssertThrowsError(try MoodleModels.validateMarkedRead(Data(#"{"exception":"invalidtoken"}"#.utf8), id: 4))
    }

    func testWatchCurrentAndNextWithCancelledLessons() throws {
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: fixture("watch_payload")) as? [String: Any])
        let payload = try XCTUnwrap(root["payload"])
        let data = try JSONSerialization.data(withJSONObject: payload)
        let decoded = try XCTUnwrap(WatchPayload.decode(String(decoding: data, as: UTF8.self)))
        let cases = try XCTUnwrap(root["cases"] as? [[String: Any]])
        for sample in cases {
            let timestamp = try XCTUnwrap(sample["at"] as? String)
            let instant = try XCTUnwrap(WatchDate.parse(timestamp))
            let state = decoded.state(at: instant)
            XCTAssertEqual(state.current?.sub, sample["current"] as? String, timestamp)
            XCTAssertEqual(state.next?.sub, sample["next"] as? String, timestamp)
        }
    }

    func testWatchAcceptsAValidNewerEmptySnapshot() throws {
        let text = #"{"v":1,"at":"2026-11-25T10:53:55.123Z","lang":"de","days":[]}"#
        let payload = try XCTUnwrap(WatchPayload.decode(text))
        XCTAssertTrue(payload.days.isEmpty)
        XCTAssertNil(WatchPayload.decode(text.replacingOccurrences(of: "\"v\":1", with: "\"v\":2")))
        XCTAssertNil(WatchDate.parse("2026-11-31T08:00"))
    }
}
