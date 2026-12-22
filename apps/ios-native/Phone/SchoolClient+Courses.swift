import Foundation

/// Kursinhalte und übrige Eduvidual-Bereiche. Gelesen wird mit den Parsern aus `CourseActivities` und `EduvidualExtras`.
extension SchoolClient {
    /// Namen aller Funktionen, die dieses Eduvidual anbietet.
    func eduvidualFunctions() async throws -> [String] {
        let names = try EduvidualOnlineTextStatus.functions(in: await moodleRead("core_webservice_get_site_info", parameters: [:]))
        guard !names.isEmpty else { throw EduvidualError.unexpectedResponse }
        return names.sorted()
    }

    /// Eigene Nummer; meldet bei Bedarf zuerst an.
    private func eduvidualUser() async throws -> Int {
        _ = try await currentEduvidualToken(generation: eduvidualGeneration)
        guard let id = eduvidualUserID else { throw ClientError.notSignedIn }
        return id
    }

    // MARK: HTML mit Bildern

    /// Lädt die Bilder eines Textes und setzt sie als `data:` ein. Ein fehlendes Bild wird durch seinen Ersatztext ersetzt.
    /// `base` gilt für Bilder ohne eigene Adresse (Buchkapitel).
    func safeHTML(_ html: String, base: String? = nil) async -> String {
        SafePage.clean(html, images: await images(in: [html], base: base))
    }

    /// ponytail: höchstens 40 Bilder je Seite, nacheinander; parallel laden, wenn Seiten damit zu lange brauchen.
    func images(in texts: [String], base: String? = nil) async -> [String: String] {
        var out: [String: String] = [:]
        for source in texts.flatMap({ SafePage.imageSources($0) }).prefix(40) where out[source] == nil && !Task.isCancelled {
            guard let url = URL(string: source, relativeTo: base.flatMap { URL(string: $0) })?.absoluteString,
                  let bytes = try? await downloadMaterial(SchoolCourseFile(name: "", size: 0, url: url)) else { continue }
            out[source] = SafePage.dataURI(bytes)
        }
        return out
    }

    private func safe(_ list: [CourseText]) async -> [CourseText] {
        var out: [CourseText] = []
        for item in list { out.append(CourseText(id: item.id, title: item.title, html: await safeHTML(item.html))) }
        return out
    }

    // MARK: Aktivitäten

    func coursePage(courseID: Int, instance: Int) async throws -> [CourseText] {
        let data = try await moodleRead("mod_page_get_pages_by_courses", parameters: ["courseids[0]": String(courseID)])
        return await safe([try CourseModels.page(data, instance: instance)])
    }

    func courseChapter(_ chapter: CourseChapter) async throws -> [CourseText] {
        let html = String(decoding: try await downloadMaterial(chapter.file), as: UTF8.self)
        return [CourseText(id: 0, title: chapter.title, html: await safeHTML(html, base: chapter.file.url))]
    }

    func courseGlossary(_ instance: Int) async throws -> [CourseText] {
        var all: [CourseText] = []
        // ponytail: höchstens 1000 Einträge; mehr zeigt der Browser.
        for _ in 0..<10 {
            let page = try CourseModels.glossary(await moodleRead("mod_glossary_get_entries_by_letter", parameters: [
                "id": String(instance), "letter": "ALL", "from": String(all.count), "limit": "100",
            ]))
            all += page.entries
            if page.entries.isEmpty || all.count >= page.total { break }
        }
        return await safe(all)
    }

    func courseWiki(_ instance: Int) async throws -> [CourseText] {
        await safe(try CourseModels.wiki(await moodleRead("mod_wiki_get_subwiki_pages", parameters: ["wikiid": String(instance)])))
    }

    func choice(courseID: Int, instance: Int, offered: Set<String>) async throws -> ChoiceDetail {
        let id = ["choiceid": String(instance)]
        var detail = ChoiceDetail(options: try CourseModels.choiceOptions(await moodleRead("mod_choice_get_choice_options", parameters: id)))
        if offered.contains("mod_choice_get_choices_by_courses") {
            try CourseModels.choiceRules(await moodleRead("mod_choice_get_choices_by_courses", parameters: ["courseids[0]": String(courseID)]),
                                         instance: instance, into: &detail)
        }
        // Ergebnisse zeigt Moodle erst, wenn die Lehrkraft es erlaubt.
        if offered.contains("mod_choice_get_choice_results") {
            let data = try? await moodleRead("mod_choice_get_choice_results", parameters: id)
            detail.results = data.flatMap { try? CourseModels.choiceResults($0) }
        }
        return detail
    }

    func sendChoice(instance: Int, selection: Set<Int>) async throws {
        _ = try Loose.moodle(await moodleCall("mod_choice_submit_choice_response", parameters: ChoiceDetail.fields(choice: instance, selection: selection),
                                              readOnly: false, detailed: true), "answers")
    }

    func feedback(_ instance: Int, offered: Set<String>) async throws -> FeedbackDetail {
        var detail = try CourseModels.feedbackAccess(await moodleRead("mod_feedback_get_feedback_access_information", parameters: ["feedbackid": String(instance)]))
        guard detail.canSubmit, detail.open, offered.contains("mod_feedback_get_page_items") else { return detail }
        // ponytail: höchstens 20 Seiten.
        for page in 0..<20 {
            guard let data = try? await moodleRead("mod_feedback_get_page_items", parameters: ["feedbackid": String(instance), "page": String(page)]),
                  let next = try? CourseModels.feedbackPage(data) else { break }
            detail.questions += next.questions
            if !next.more { break }
        }
        return detail
    }

    func tickActivity(_ id: Int, done: Bool) async throws {
        try CourseModels.validateTick(await moodleCall("core_completion_update_activity_completion_status_manually",
                                                       parameters: ["cmid": String(id), "completed": done ? "1" : "0"], readOnly: false))
    }

    // MARK: Termine, Noten, Direktnachrichten

    func upcomingEvents() async throws -> [EduvidualEvent] {
        try EduvidualEvent.parse(await moodleRead("core_calendar_get_calendar_upcoming_view", parameters: [:]))
    }

    func courseGrades() async throws -> [EduvidualCourseGrade] {
        try EduvidualCourseGrade.parse(await moodleRead("gradereport_overview_get_course_grades", parameters: ["userid": String(try await eduvidualUser())]))
    }

    func conversations() async throws -> [EduvidualConversation] {
        let me = try await eduvidualUser()
        return try EduvidualConversation.parse(await moodleRead("core_message_get_conversations", parameters: [
            "userid": String(me), "limitfrom": "0", "limitnum": "100",
        ]), me: me)
    }

    func directMessages(_ conversation: Int) async throws -> [EduvidualDirectMessage] {
        let me = try await eduvidualUser()
        return try EduvidualDirectMessage.parse(await moodleRead("core_message_get_conversation_messages", parameters: [
            "currentuserid": String(me), "convid": String(conversation), "limitfrom": "0", "limitnum": "100", "newest": "1",
        ]), me: me)
    }

    func unreadConversations() async throws -> Int {
        let data = try await moodleRead("core_message_get_unread_conversations_count", parameters: ["useridto": String(try await eduvidualUser())])
        guard let count = try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) as? NSNumber else { throw EduvidualError.unexpectedResponse }
        return max(0, count.intValue)
    }

    func markConversationRead(_ conversation: Int) async throws {
        _ = try await moodleCall("core_message_mark_all_conversation_messages_as_read", parameters: [
            "userid": String(try await eduvidualUser()), "conversationid": String(conversation),
        ], readOnly: false)
    }

    /// Ein Versuch. Nur eine Ablehnung durch Moodle heißt sicher „nicht gesendet“; alles andere ist unklar.
    func sendDirectMessage(conversation: Int, text: String) async throws {
        guard conversation > 0, !text.isEmpty else { throw UntisWrite.Outcome.notSent }
        do { _ = try await eduvidualUser() } catch { throw UntisWrite.Outcome.notSent }
        let data: Data
        do {
            data = try await moodleCall("core_message_send_messages_to_conversation",
                                        parameters: EduvidualDirectMessage.sendFields(conversation: conversation, text: text), readOnly: false, detailed: true)
        } catch is MoodleRejection { throw UntisWrite.Outcome.notSent }
        catch EduvidualError.sessionExpired { throw UntisWrite.Outcome.notSent }
        catch { throw UntisWrite.Outcome.unknown }
        guard (try? EduvidualDirectMessage.confirmed(data)) != nil else { throw UntisWrite.Outcome.unknown }
    }
}
