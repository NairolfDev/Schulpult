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

    func testEduvidualOnlineTextWriteForms() throws {
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: fixture("eduvidual_write")) as? [String: Any])
        let submission = try XCTUnwrap(root["submission"] as? [String: Any])
        let expectedSave = try XCTUnwrap(submission["saveFormSubset"] as? [String: String])
        let expectedSubmit = try XCTUnwrap(submission["submitFormSubset"] as? [String: String])
        let html = EduvidualOnlineTextStatus.encode("Meine <Lösung>\nZeile 2")
        let save = EduvidualOnlineTextStatus.saveFields(assignmentID: 41, html: html)
        let submit = EduvidualOnlineTextStatus.submitFields(assignmentID: 41, acceptStatement: true)
        XCTAssertEqual(save["assignmentid"], expectedSave["assignmentid"])
        XCTAssertEqual(save["plugindata[onlinetext_editor][text]"], expectedSave["plugindata[onlinetext_editor][text]"])
        XCTAssertEqual(save["plugindata[onlinetext_editor][format]"], "1")
        XCTAssertNil(save["plugindata[files_filemanager]"])
        XCTAssertEqual(submit["acceptsubmissionstatement"], expectedSubmit["acceptsubmissionstatement"])
        XCTAssertNoThrow(try EduvidualOnlineTextStatus.validateWrite(Data("[]".utf8)))
        XCTAssertThrowsError(try EduvidualOnlineTextStatus.validateWrite(Data(#"[{"warningcode":"couldnotsavesubmission"}]"#.utf8)))
    }

    func testEduvidualOnlineTextUsesCurrentCapabilitiesAndConfirmsSameAttempt() throws {
        let assignmentsJSON = #"{"courses":[{"id":7,"assignments":[{"id":41,"submissiondrafts":1,"requiresubmissionstatement":1,"submissionstatement":"<p>Statement from school</p>","configs":[{"subtype":"assignsubmission","plugin":"onlinetext","name":"enabled","value":"1"}]}]}]}"#
        let offers: Set<String> = [EduvidualOnlineTextStatus.saveFunction, EduvidualOnlineTextStatus.submitFunction]
        func read(_ state: String, attempt: Int = 0, functions: Set<String>, hasStatement: Bool = true) throws -> EduvidualOnlineTextStatus {
            let assignments = Data((hasStatement ? assignmentsJSON : assignmentsJSON.replacingOccurrences(of: #""submissionstatement":"<p>Statement from school</p>","#, with: "")).utf8)
            let status = Data(#"{"lastattempt":{"canedit":true,"cansubmit":true,"submission":{"id":19,"attemptnumber":\#(attempt),"status":"\#(state)","plugins":[{"type":"onlinetext","editorfields":[{"name":"onlinetext","text":"a &lt; b<br />c"}]}]}}}"#.utf8)
            return try EduvidualOnlineTextStatus.parse(assignmentData: assignments, statusData: status, courseID: 7, assignmentID: 41, functions: functions)
        }
        let draft = try read("draft", functions: offers)
        XCTAssertTrue(draft.canEdit)
        XCTAssertTrue(draft.canSubmit)
        XCTAssertTrue(draft.statementRequired)
        XCTAssertEqual(draft.statementHTML, "<p>Statement from school</p>")
        XCTAssertEqual(draft.statementText, "Statement from school")
        XCTAssertFalse(try read("draft", functions: offers, hasStatement: false).canSubmit)
        XCTAssertEqual(draft.editableText, "a < b\nc")
        XCTAssertFalse(try read("draft", functions: []).canEdit)
        XCTAssertFalse(try read("draft", functions: []).canSubmit)
        XCTAssertFalse(draft.confirmsSubmission(of: draft))
        let submitted = try read("submitted", functions: offers)
        XCTAssertTrue(submitted.confirmsSubmission(of: draft))
        XCTAssertFalse(submitted.canSubmit)
        XCTAssertFalse(try read("submitted", attempt: 1, functions: offers).confirmsSubmission(of: draft))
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

    func testEduvidualForumWriteFixtureAndCapabilities() throws {
        let writes = try XCTUnwrap(JSONSerialization.jsonObject(with: fixture("eduvidual_write")) as? [String: Any])
        let data = try XCTUnwrap(JSONSerialization.jsonObject(with: fixture("eduvidual_details")) as? [String: Any])
        let posts = try XCTUnwrap((data["posts"] as? [String: Any])?["response"])
        let postData = try JSONSerialization.data(withJSONObject: posts)
        XCTAssertEqual(try EduvidualForumWrite.reply.targets(in: postData), [900, 902])
        let forumData = Data(#"[{"id":7,"cancreatediscussions":false},{"id":8,"cancreatediscussions":true},{"id":9,"cancreatediscussions":1}]"#.utf8)
        XCTAssertEqual(try EduvidualForumWrite.topic.targets(in: forumData), [8])

        for (action, key, target, text, id) in [(EduvidualForumWrite.reply, "reply", 900, "a < b", 950),
                                                (.topic, "discussion", 8, "Wie?", 91)] {
            let example = try XCTUnwrap(writes[key] as? [String: Any])
            let expected = try XCTUnwrap(example["formSubset"] as? [String: String])
            let subject = try XCTUnwrap(expected["subject"])
            XCTAssertEqual(action.function, example["function"] as? String)
            XCTAssertEqual(try action.fields(targetID: target, subject: subject, text: text), expected)
            let result = try JSONSerialization.data(withJSONObject: XCTUnwrap(example["response"]))
            XCTAssertEqual(try action.confirmedID(in: result), id)
            XCTAssertThrowsError(try action.fields(targetID: target, subject: subject, text: " "))
            XCTAssertThrowsError(try action.confirmedID(in: Data(#"{"postid":1,"discussionid":1,"warnings":[{}]}"#.utf8)))
            XCTAssertThrowsError(try action.confirmedID(in: Data(#"{"postid":true,"discussionid":true,"warnings":[]}"#.utf8)))
        }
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
