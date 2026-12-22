import Foundation
import XCTest
@testable import SchulpultContract

final class UntisExtrasTests: XCTestCase {
    func testOfficeHoursFixture() throws {
        let block = Superschul.block("officeHours")
        XCTAssertEqual(try OfficeHour.classes(Superschul.data(block["classes"])), [UntisClass(id: 7, name: "5A")])
        let got = try OfficeHour.parse(Superschul.data(block["hours"])).map { hour -> [String: String] in
            var row = ["teacher": hour.teacher, "when": hour.when, "start": hour.start, "end": hour.end, "room": hour.room]
            row["email"] = hour.email
            return row
        }
        XCTAssertEqual(got as NSArray, block["expected"] as? NSArray)
        XCTAssertThrowsError(try OfficeHour.parse(Data("<html>".utf8)))
    }

    func testOwnClassIsTheMostFrequentOffered() throws {
        let data = Data(#"{"result":[{"id":1,"date":20261214,"startTime":800,"endTime":850,"kl":[{"id":7}]},{"id":2,"date":20261214,"startTime":900,"endTime":950,"kl":[{"id":7},{"id":9}]},{"id":3,"date":20261214,"startTime":1000,"endTime":1050}]}"#.utf8)
        let lessons = try SchoolModels.lessons(from: data)
        XCTAssertEqual(UntisClass.own([UntisClass(id: 9, name: "5B"), UntisClass(id: 7, name: "5A")], lessons: lessons)?.id, 7)
        XCTAssertNil(UntisClass.own([UntisClass(id: 3, name: "1A")], lessons: lessons))
    }

    func testServicesShowOnlyRecognisedFields() throws {
        let services = Data(#"{"data":{"classServices":[{"id":1,"name":"Tafeldienst","startDate":20261214,"endDate":20261218,"text":"bitte","x":{"y":1}},{"foo":1}]}}"#.utf8)
        XCTAssertEqual(try SchoolRecord.dated(services), [SchoolRecord(title: "Tafeldienst", from: 20_261_214, to: 20_261_218, text: "bitte")])
        let exemption = Data(#"{"data":[{"student":{"name":"Anna"},"reason":{"name":"Sport"},"startDate":"2026-12-14"}]}"#.utf8)
        XCTAssertEqual(try SchoolRecord.dated(exemption), [SchoolRecord(title: "Anna", from: 20_261_214, to: 20_261_214, text: "Sport")])
        XCTAssertEqual(try SchoolRecord.dated(Data(#"{"data":[{"foo":1}]}"#.utf8)), [])
        XCTAssertThrowsError(try SchoolRecord.dated(Data("<html>".utf8)))
    }

    func testRegisterReadsBothSources() throws {
        let rest = Data(#"{"data":{"classRegEvents":[{"date":20261214,"subject":"D","text":"Heft vergessen"}]}}"#.utf8)
        XCTAssertEqual(try SchoolRecord.register(rest), [SchoolRecord(title: "D", from: 20_261_214, to: 20_261_214, text: "Heft vergessen")])
        let rpc = Data(#"{"result":[{"date":20261214,"subjectname":"M","reason":"Zu spät","text":""}]}"#.utf8)
        XCTAssertEqual(try SchoolRecord.register(rpc).map(\.text), ["Zu spät"])
    }

    func testLessonExtra() throws {
        let data = Data(#"{"calendarEntries":[{"teachingContent":"","lessonTopic":{"text":"Balladen"},"notesAll":"<p>Mappe</p>","homeworks":[{"text":"S. 12","remark":"bis Freitag","attachments":[{"id":"h-1","name":"h.pdf"}]}],"attachments":[{"id":"a-1","name":"a.pdf"},{"id":"a-2"}]}]}"#.utf8)
        let extra = try LessonExtra.parse(data)
        XCTAssertEqual(extra.topic, "Balladen")
        XCTAssertEqual(extra.notes, "Mappe")
        XCTAssertEqual(extra.homework, ["S. 12 – bis Freitag"])
        XCTAssertEqual(extra.files.map(\.storageID), ["a-1", "h-1"])
        XCTAssertTrue(try LessonExtra.parse(Data(#"{"calendarEntries":[]}"#.utf8)).isEmpty)
        XCTAssertEqual(LessonExtra.stamp(day: 20_261_205, time: 805), "2026-12-05T08:05:00")
    }
}
