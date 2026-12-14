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
