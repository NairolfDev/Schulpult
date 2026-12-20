import XCTest
@testable import SchulpultContract

final class MasterDataTests: XCTestCase {
    func testParsesEntitiesAndSkipsIncomplete() {
        let rows: [[String: Any]] = [
            ["id": 7, "name": " MEY ", "longName": "Meyrhuber"],
            ["id": 8, "name": "", "longName": "ohne Namen"],
            ["name": "X"],
            ["id": 9, "name": "5B"],
        ]
        let list = MasterData.entities(from: rows, kind: .klasse)
        XCTAssertEqual(list.map(\.id), [7, 9])
        XCTAssertEqual(list.first?.name, "MEY")
        XCTAssertEqual(list.first?.type, 1)
        XCTAssertEqual(list.last?.title, "5B")
        XCTAssertTrue(MasterData.entities(from: nil, kind: .room).isEmpty)
    }

    func testSearchMatchesNameAndLongNameAndSorts() {
        let list = [UntisEntity(id: 1, type: 2, name: "ZED", longName: "Zedler"),
                    UntisEntity(id: 2, type: 2, name: "abc", longName: "Meyer"),
                    UntisEntity(id: 3, type: 2, name: "MEY", longName: "")]
        XCTAssertEqual(MasterData.search(list, query: "").map(\.id), [2, 3, 1])
        XCTAssertEqual(MasterData.search(list, query: " mey ").map(\.id), [2, 3])
        XCTAssertEqual(MasterData.search(list, query: "zedl").map(\.id), [1])
        XCTAssertTrue(MasterData.search(list, query: "nix").isEmpty)
    }

    func testSearchLimit() {
        let list = (0..<300).map { UntisEntity(id: $0, type: 4, name: "R\($0)", longName: "") }
        XCTAssertEqual(MasterData.search(list, query: "").count, MasterData.limit)
    }

    func testKindMethods() {
        XCTAssertEqual(EntityKind.allCases.map(\.method), ["getTeachers", "getKlassen", "getRooms", "getSubjects"])
    }

    func testIsRoomFreeHandlesOverlapCancelledAndBoundaries() {
        let lessons = [
            SchoolLesson(id: 1, date: 20261221, startTime: 800, endTime: 850, subject: "M", room: "R1", teacher: "T", code: nil),
            SchoolLesson(id: 2, date: 20261221, startTime: 900, endTime: 950, subject: "D", room: "R1", teacher: "T", code: "cancelled"),
            SchoolLesson(id: 3, date: 20261222, startTime: 1000, endTime: 1050, subject: "E", room: "R1", teacher: "T", code: nil),
        ]
        XCTAssertFalse(MasterData.isRoomFree(lessons: lessons, date: 20261221, startTime: 800, endTime: 850))
        XCTAssertFalse(MasterData.isRoomFree(lessons: lessons, date: 20261221, startTime: 825, endTime: 900))
        XCTAssertTrue(MasterData.isRoomFree(lessons: lessons, date: 20261221, startTime: 850, endTime: 940), "Angrenzend und entfallen blockieren nicht")
        XCTAssertTrue(MasterData.isRoomFree(lessons: lessons, date: 20261221, startTime: 1000, endTime: 1050), "Anderer Tag blockiert nicht")
        XCTAssertFalse(MasterData.isRoomFree(lessons: lessons, date: 20261221, startTime: 900, endTime: 900), "Ungültiges Zeitfenster")
        XCTAssertFalse(MasterData.isRoomFree(lessons: lessons, date: 20261221, startTime: 1000, endTime: 900), "Ende vor Start")
    }
}

