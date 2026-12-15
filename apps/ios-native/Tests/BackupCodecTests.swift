import XCTest
@testable import SchulpultContract

final class BackupCodecTests: XCTestCase {
    func testRoundTripKeepsFlutterFields() throws {
        var book = GradeBook()
        var entry = GradeEntry(); entry.id = "g1"; entry.subject = "AM"; entry.actualGrade = 2; entry.examId = 7
        book.entries = [entry]
        book.targetGrades = ["AM": 2]
        book.dismissedExamIds = [3]
        var planner = PlannerData()
        var task = PlannerTask(); task.id = "t1"; task.title = "Lernen"
        planner.todos = [task]; planner.notes = ["S:AM": "Notiz"]; planner.homeworkDone = [5]
        let text = try BackupCodec.encode(book: book, planner: planner, now: Date(timeIntervalSince1970: 0))
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        XCTAssertEqual(root["format"] as? String, "units-backup")
        XCTAssertEqual(root["version"] as? Int, 2)
        XCTAssertNotNil(root["exportedAt"])
        let back = try BackupCodec.decode(text)
        XCTAssertEqual(back.gradeBook, book)
        XCTAssertEqual(back.planner, planner)
        XCTAssertEqual(back.itemCount, 3)
    }

    func testReadsFlutterFileWithNullsAndLegacyGradesOnly() throws {
        let flutter = """
        \u{FEFF}{"format":"units-backup","version":2,"exportedAt":"2026-12-14T10:00:00.000",
        "gradeBook":{"entries":[{"id":"exam-9","subject":"DBI","subjectLongName":"","category":"schoolwork","title":"SA",
        "date":"2026-12-10T09:45:00.000","examId":9,"estimateGrade":null,"estimatePercent":null,"actualGrade":2.5,"actualPercent":null,
        "status":"done","source":"exam","lastResultPromptDate":null,"note":""}],
        "gradeKey":[90,80,70,60],"defaultWeights":{"schoolwork":60},"subjectWeights":{},"subjectGradeKeys":{},"dismissedExamIds":[4],"targetGrades":{"DBI":1}},
        "planner":{"todos":[{"id":"a","title":"HÜ","done":false,"createdAt":"2026-12-01T08:00:00.000"}],"notes":{"L:1":"x"},"homeworkDone":[2,1]}}
        """
        let back = try BackupCodec.decode(flutter)
        XCTAssertEqual(back.gradeBook?.entries.first?.actualGrade, 2.5)
        XCTAssertEqual(back.gradeBook?.entries.first?.category, .schoolwork)
        XCTAssertEqual(back.gradeBook?.gradeKey, [90, 80, 70, 60])
        XCTAssertEqual(back.gradeBook?.dismissedExamIds, [4])
        XCTAssertEqual(back.planner?.todos.first?.title, "HÜ")
        XCTAssertEqual(back.planner?.homeworkDone.sorted(), [1, 2])
        let legacy = try BackupCodec.decode(#"{"entries":[{"id":"x","subject":"AM"}]}"#)
        XCTAssertEqual(legacy.gradeBook?.entries.count, 1)
        XCTAssertNil(legacy.planner)
    }

    func testRejectsForeignFiles() {
        for raw in ["", "[]", "{}", #"{"gradeBook":{"x":1}}"#, "kein json", #"{"planner":"x"}"#] {
            XCTAssertThrowsError(try BackupCodec.decode(raw), raw)
        }
    }

    func testMergeImportedWinsAndKeepsRest() {
        var a = GradeEntry(); a.id = "1"; a.subject = "AM"; a.actualGrade = 4
        var b = GradeEntry(); b.id = "2"; b.subject = "D"
        var current = GradeBook(); current.entries = [a, b]; current.targetGrades = ["AM": 3, "D": 2]
        var newer = a; newer.actualGrade = 1
        var imported = GradeBook(); imported.entries = [newer]; imported.targetGrades = ["AM": 1]
        let merged = BackupCodec.mergeGrades(current, imported)
        XCTAssertEqual(merged.entries.map(\.id), ["1", "2"])
        XCTAssertEqual(merged.entries[0].actualGrade, 1)
        XCTAssertEqual(merged.targetGrades, ["AM": 1, "D": 2])
        var old = PlannerTask(); old.id = "t"; old.title = "alt"
        var fresh = old; fresh.title = "neu"
        let plan = BackupCodec.mergePlanner(PlannerData(todos: [old], notes: ["a": "1"], homeworkDone: [1]),
                                            PlannerData(todos: [fresh], notes: ["b": "2"], homeworkDone: [2]))
        XCTAssertEqual(plan.todos.map(\.title), ["neu"])
        XCTAssertEqual(plan.notes, ["a": "1", "b": "2"])
        XCTAssertEqual(plan.homeworkDone, [1, 2])
    }
}
