import Foundation
import XCTest
@testable import SchulpultContract

final class MaterialIndexTests: XCTestCase {
    private func fixture() throws -> [String: Any] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("spec/fixtures/course_mapping.json"))
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testCourseMappingFixture() throws {
        let fixture = try fixture()
        let longNames = try XCTUnwrap(fixture["subjectLongNames"] as? [String: String])
        let calendar = Calendar(identifier: .gregorian)
        for item in try XCTUnwrap(fixture["cases"] as? [[String: Any]]) {
            let name = try XCTUnwrap(item["course"] as? String)
            let day = try XCTUnwrap(item["date"] as? String).split(separator: "-").compactMap { Int($0) }
            let date = try XCTUnwrap(calendar.date(from: DateComponents(year: day[0], month: day[1], day: day[2], hour: 12)))
            XCTAssertEqual(CourseNames.isPast(name, now: date, calendar: calendar), item["past"] as? Bool, name)
            XCTAssertEqual(CourseNames.subjectCode(for: name, longNames: longNames), item["subject"] as? String, name)
            if let parsed = item["parsed"] as? [String: Any] {
                XCTAssertEqual(CourseNames.parse(name), CourseNames.SchoolYearCourse(startYear: parsed["startYear"] as? Int ?? 0, klasse: parsed["klasse"] as? String ?? "", rest: parsed["rest"] as? String ?? ""))
            } else if item.keys.contains("parsed") {
                XCTAssertNil(CourseNames.parse(name))
            }
        }
    }

    func testLongNameMatching() {
        let names = ["E": "Englisch", "AM": "Angewandte Mathematik", "GGP": ""]
        XCTAssertEqual(CourseNames.subjectCode(for: "SJ 26/27 5B Englisch - Meyrhuber", longNames: names), "E")
        XCTAssertEqual(CourseNames.subjectCode(for: "Unterlagenkurs GGP 1", longNames: names), "GGP")
        XCTAssertNil(CourseNames.subjectCode(for: "SJ 26/27 5B XYZ", longNames: names))
        XCTAssertNil(CourseNames.subjectCode(for: "SJ 26/27 5B E", longNames: [:]))
    }

    func testGroupsDropPastYearsAndKeepOthers() {
        let courses = [SchoolCourse(id: 1, title: "SJ 26/27 5B DBI Praxis"), SchoolCourse(id: 2, title: "SJ 25/26 4B DBI"),
                       SchoolCourse(id: 3, title: "SJ 26/27 5B SYP"), SchoolCourse(id: 4, title: "Digitaler Schulhof"), SchoolCourse(id: 5, title: "SJ 26/27 5B DBI Theorie")]
        let now = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 15))!
        let groups = MaterialIndex.group(courses, longNames: ["DBI": "Datenbanken", "SYP": "Systemplanung"], now: now)
        XCTAssertEqual(groups.subjects.map(\.code), ["DBI", "SYP"])
        XCTAssertEqual(groups.subjects.first?.courses.map(\.id), [1, 5])
        XCTAssertEqual(groups.others.map(\.id), [4])
        XCTAssertEqual(MaterialIndex.label("dbi", ["DBI": "Datenbanken"]), "Datenbanken (DBI)")
        XCTAssertEqual(MaterialIndex.label("X", [:]), "X")
    }

    func testContentsParseFolderLinkAndMaterialList() throws {
        let json = #"""
        [{"id":1,"name":"Woche 1","modules":[
          {"id":10,"name":"Skript","modname":"resource","url":"https://m.example/mod/resource/view.php?id=10","contents":[{"type":"file","filename":"skript.pdf","filesize":100,"fileurl":"https://m.example/f/skript.pdf","filepath":"/","timemodified":1000}]},
          {"id":11,"name":"Blätter","modname":"folder","contents":[{"type":"file","filename":"a.pdf","fileurl":"https://m.example/f/a.pdf","filepath":"/Übungen/","timemodified":3000},{"type":"file","filename":"b.pdf","fileurl":"https://m.example/f/b.pdf","filepath":"/"}]},
          {"id":12,"name":"Doku","modname":"url","url":"https://m.example/mod/url/view.php?id=12","contents":[{"type":"url","fileurl":"file://server/x.exe"}]},
          {"id":13,"name":"Forum","modname":"forum"}]}]
        """#
        let sections = try SchoolModels.courseContents(from: Data(json.utf8))
        XCTAssertEqual(sections[0].activities[2].link, "file://server/x.exe")
        XCTAssertEqual(sections[0].activities[1].files?.first?.path, "/Übungen/")
        XCTAssertNil(sections[0].activities[1].files?.last?.path)
        let one = MaterialIndex.materials(courses: [SchoolCourse(id: 7, title: "SJ 26/27 5B DBI")], contents: [7: sections])
        XCTAssertEqual(one.map(\.name), ["a.pdf", "Skript", "b.pdf", "Doku"])
        XCTAssertEqual(one[0].subtitle, "Woche 1 · Blätter › Übungen")
        XCTAssertEqual(one[2].subtitle, "Woche 1 · Blätter")
        // Link ohne Webadresse: Fallback auf die Seite der Aktivität, nie das Linkziel.
        XCTAssertEqual(one[3].webLink?.absoluteString, "https://m.example/mod/url/view.php?id=12")
        let two = MaterialIndex.materials(courses: [SchoolCourse(id: 7, title: "SJ 26/27 5B DBI Praxis"), SchoolCourse(id: 8, title: "SJ 26/27 5B DBI Theorie")], contents: [7: sections])
        XCTAssertEqual(two[1].subtitle, "DBI Praxis · Woche 1")
        XCTAssertEqual(Set(one.map(\.id)).count, one.count)
    }

    func testWebURLAllowsOnlyHttp() {
        XCTAssertNotNil(CourseMaterial.webURL("https://a.example/x"))
        XCTAssertNotNil(CourseMaterial.webURL("http://a.example/x"))
        XCTAssertNil(CourseMaterial.webURL("search-ms:query=x"))
        XCTAssertNil(CourseMaterial.webURL("javascript:alert(1)"))
        XCTAssertNil(CourseMaterial.webURL(nil))
    }
}

final class SubjectNamesTests: XCTestCase {
    func testLongNamesFromGetSubjects() {
        let rows: [[String: Any]] = [["id": 1, "name": "dbi", "longName": "Datenbanken"], ["id": 2, "name": "E"], ["id": 3, "name": ""]]
        XCTAssertEqual(MaterialIndex.longNames(from: rows), ["DBI": "Datenbanken", "E": ""])
        XCTAssertEqual(MaterialIndex.longNames(from: nil), [:])
    }
}
