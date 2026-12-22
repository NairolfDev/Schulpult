import Foundation

/// WebUntis-Nachrichten schreiben, Stundendetails, Sprechstunden und Dienste. Pfade, Felder und Regeln stehen in `UntisWriting` und `UntisExtras`.
extension SchoolClient {
    private func messages(_ path: String) async throws -> Data { try await untisRequest(path: UntisWrite.root + "v1/messages/" + path, query: []) }

    func untisPermissions() async throws -> UntisMessagePermissions { try .parse(await messages("permissions")) }
    func untisRecipients() async throws -> [UntisRecipient] { try UntisRecipient.parse(await messages("recipients/static/persons")) }
    func untisSent() async throws -> [UntisMessage] { try UntisMessages.sent(await messages("sent")) }

    /// Anzahl ungelesener Nachrichten.
    func untisUnread() async throws -> Int {
        let row = try Loose.object(await messages("status"))
        guard row["unreadMessagesCount"] != nil else { throw ClientError.invalidResponse }
        return max(0, Loose.int(row["unreadMessagesCount"]))
    }

    func untisConfirm(_ id: Int) async throws {
        guard id > 0 else { throw UntisWrite.Outcome.notSent }
        try await untisWrite(path: UntisWrite.confirmPath(id), body: Data("{}".utf8), contentType: "application/json")
    }

    /// Neue Nachricht oder, mit `reply`, eine Antwort.
    func untisSend(_ draft: UntisMessageDraft, reply: UntisMessage? = nil) async throws {
        guard draft.isComplete(reply: reply != nil) else { throw UntisWrite.Outcome.notSent }
        let json = try reply.map { try UntisWrite.replyBody(subject: $0.subject, content: draft.content) } ?? UntisWrite.sendBody(draft)
        let boundary = "schulpult-" + UUID().uuidString
        try await untisWrite(path: reply.map { UntisWrite.replyPath($0.id) } ?? UntisWrite.sendPath,
                             body: UntisWrite.multipart(json, files: draft.files, boundary: boundary),
                             contentType: "multipart/form-data; boundary=\(boundary)")
    }

    /// Lädt einen Anhang aus dem Speicher von WebUntis. An den fremden Host gehen nur die Kopfzeilen, die WebUntis dafür nennt.
    func untisAttachment(_ id: String) async throws -> Data {
        guard UntisFile.isID(id) else { throw ClientError.requestFailed }
        let target = try UntisFile.target(await messages("\(id)/attachmentstorageurl"))
        let (data, response) = try await session.data(for: target.request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count <= MaterialStore.maxFileBytes else { throw ClientError.requestFailed }
        return data
    }

    func untisLessonExtra(_ lesson: SchoolLesson) async throws -> LessonExtra {
        _ = try await untisSession() // legt `personID` fest
        return try LessonExtra.parse(await untisRequest(path: UntisWrite.root + "v2/calendar-entry/detail", query: [
            URLQueryItem(name: "elementId", value: String(personID)), URLQueryItem(name: "elementType", value: String(personType)),
            URLQueryItem(name: "startDateTime", value: LessonExtra.stamp(day: lesson.date, time: lesson.startTime)),
            URLQueryItem(name: "endDateTime", value: LessonExtra.stamp(day: lesson.date, time: lesson.endTime)),
            URLQueryItem(name: "homeworkOption", value: "DUE"),
        ]))
    }

    func officeClasses() async throws -> [UntisClass] {
        try OfficeHour.classes(await untisRequest(path: "/WebUntis/api/public/officehours/classes", query: []))
    }

    func officeHours(day: Int, classID: Int) async throws -> [OfficeHour] {
        try OfficeHour.parse(await untisRequest(path: "/WebUntis/api/public/officehours/hours", query: [
            URLQueryItem(name: "date", value: String(day)), URLQueryItem(name: "klasseId", value: String(classID)),
        ]))
    }

    private func register(_ path: String, _ person: String, from: Int, through: Int) async throws -> Data {
        _ = try await untisSession() // legt `personID` fest
        return try await untisRequest(path: "/WebUntis/api/classreg/" + path, query: [
            URLQueryItem(name: "startDate", value: String(from)), URLQueryItem(name: "endDate", value: String(through)),
            URLQueryItem(name: person, value: String(personID)),
        ])
    }

    func classServices(from: Int, through: Int) async throws -> [SchoolRecord] {
        try SchoolRecord.dated(await register("classservices", "elementId", from: from, through: through))
    }

    func exemptions(from: Int, through: Int) async throws -> [SchoolRecord] {
        try SchoolRecord.dated(await register("exemptions", "studentId", from: from, through: through))
    }

    /// Klassenbucheinträge; sperrt die Schule die bisherige Abfrage, gilt die der Webseite.
    func registerEntries(from: Int, through: Int) async throws -> [SchoolRecord] {
        do {
            let response = try await untisCall("getClassregEvents", params: ["options": ["startDate": from, "endDate": through]])
            return try SchoolRecord.register(JSONSerialization.data(withJSONObject: response))
        } catch UntisModuleError.permission {
        } catch UntisModuleError.unavailable {}
        return try SchoolRecord.register(await register("classregevents", "studentId", from: from, through: through))
    }
}
