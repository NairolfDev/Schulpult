import XCTest
@testable import SchulpultContract

final class GlobalSearchTests: XCTestCase {
    func testNormalizeFoldsUmlautsAndEszett() {
        XCTAssertEqual(SearchIndex.normalize("Übung Straße"), "ubung strasse")
    }

    func testEveryWordMustMatchAndRankingPrefersExactAndPrefix() {
        XCTAssertEqual(SearchIndex.score("mathe", ["Mathe"]), 300)
        XCTAssertGreaterThan(SearchIndex.score("mat", ["Mathe"]), SearchIndex.score("the", ["Mathe"]))
        XCTAssertEqual(SearchIndex.score("mathe physik", ["Mathe"]), 0)
        XCTAssertGreaterThan(SearchIndex.score("ubung", ["Hausübung"]), 0)
        XCTAssertGreaterThan(SearchIndex.score("test", ["Der Test"]), SearchIndex.score("est", ["Der Test"]))
        XCTAssertEqual(SearchIndex.score("", ["x"]), 0)
    }

    func testSearchAcrossSourcesGroupsAndCapsPerKind() {
        var todo = PlannerTask(); todo.title = "Referat Mathe"; todo.subject = "AM"
        var grade = GradeEntry(); grade.subject = "AM"; grade.title = "Mathe Test"
        let exam = UntisModuleItem(id: "1-0", title: "Mathe Schularbeit", date: 20261220, details: [], subject: "AM", startTime: 800)
        let lesson = SchoolLesson(id: 1, date: 20261214, startTime: 800, endTime: 850, subject: "Mathematik", room: "", teacher: "", code: nil)
        let sources = SearchSources(todos: [todo], exams: [exam], lessons: [lesson], notes: ["S:AM": "Formeln mathe\nzweite Zeile"], grades: [grade])
        let hits = SearchIndex.search("mathe", sources, today: 20261214)
        XCTAssertEqual(Set(hits.map(\.kind)), [.todo, .exam, .subject, .note, .grade])
        XCTAssertEqual(SearchIndex.grouped(hits).flatMap(\.1).count, hits.count)
        XCTAssertEqual(hits.first { $0.kind == .note }?.title, "Formeln mathe")
        var many = SearchSources()
        many.todos = (0..<10).map { index in var t = PlannerTask(); t.title = "Mathe \(index)"; return t }
        XCTAssertEqual(SearchIndex.search("mathe", many, today: 0).count, 6)
        XCTAssertTrue(SearchIndex.search("   ", sources, today: 0).isEmpty)
    }
}

final class MessageMaterialSearchTests: XCTestCase {
    func testFindsMessagesAndMaterials() {
        let unread = MoodleNotification(id: 1, subject: "Neue Aufgabe", text: "Abgabe Mathe bis Freitag", created: nil, read: false)
        let read = MoodleNotification(id: 2, subject: "Forum", text: "Mathe Hinweis", created: nil, read: true)
        let file = SchoolCourseFile(name: "Mathe Skript.pdf", size: 10, url: "https://www.eduvidual.at/pluginfile.php/1/skript.pdf")
        let sources = SearchSources(messages: [read, unread], materials: [SearchMaterial(course: "AM 3A", activity: "Woche 1", file: file)])
        let hits = SearchIndex.search("mathe", sources, today: 0)
        XCTAssertEqual(Set(hits.filter { $0.kind == .message }.map(\.title)), ["Neue Aufgabe", "Forum"])
        let material = hits.first { $0.kind == .material }
        XCTAssertEqual(material?.title, "Mathe Skript.pdf")
        XCTAssertEqual(material?.subtitle, "AM 3A · Woche 1")
        XCTAssertEqual(SearchKind.allCases.count, 9)
        XCTAssertEqual(SearchKind.material.title("en"), "Materials")
        XCTAssertTrue(SearchIndex.search("woche", sources, today: 0).contains { $0.kind == .material })
    }
}
