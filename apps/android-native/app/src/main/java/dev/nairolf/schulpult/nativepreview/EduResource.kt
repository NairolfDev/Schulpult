package dev.nairolf.schulpult.nativepreview

/**
 * Ein Bereich, dessen ganze Antwort (ohne Token) im Zwischenspeicher liegt und erst in der Ansicht gelesen wird.
 * [params] bekommt die eigene Nutzernummer.
 */
internal class EduResource(val key: String, val function: String, val policy: CachePolicy = CachePolicy.EDUVIDUAL, val params: (me: Long) -> Map<String, String>) {
    companion object {
        fun contents(course: Long) = EduResource("contents:$course", "core_course_get_contents") { mapOf("courseid" to "$course") }
        fun quizzes(course: Long) = EduResource("quizDetails:$course", "mod_quiz_get_quizzes_by_courses") { mapOf("courseids[0]" to "$course") }
        fun page(course: Long) = EduResource("pages:$course", "mod_page_get_pages_by_courses") { mapOf("courseids[0]" to "$course") }
        fun glossary(id: Long) = EduResource("glossary:$id", "mod_glossary_get_entries_by_letter") { mapOf("id" to "$id", "letter" to "ALL", "from" to "0", "limit" to "500") }
        fun wiki(id: Long) = EduResource("wiki:$id", "mod_wiki_get_subwiki_pages") { mapOf("wikiid" to "$id", "options[includecontent]" to "1") }
        fun choice(id: Long) = EduResource("choice:$id", "mod_choice_get_choice_options") { mapOf("choiceid" to "$id") }
        fun choiceResults(id: Long) = EduResource("choiceResults:$id", "mod_choice_get_choice_results") { mapOf("choiceid" to "$id") }
        fun feedback(id: Long) = EduResource("feedback:$id", "mod_feedback_get_feedback_access_information") { mapOf("feedbackid" to "$id") }
        fun feedbackPage(id: Long) = EduResource("feedbackPage:$id", "mod_feedback_get_page_items") { mapOf("feedbackid" to "$id", "page" to "0") }
        /** [classification]: `past` oder `future`; die laufenden Kurse haben ihren eigenen Datensatz. */
        fun courses(classification: String) = EduResource("courses:$classification", "core_course_get_enrolled_courses_by_timeline_classification") { mapOf("classification" to classification, "limit" to "0", "offset" to "0") }
        val upcoming = EduResource("upcoming", "core_calendar_get_calendar_upcoming_view") { emptyMap() }
        val grades = EduResource("gradeOverview", "gradereport_overview_get_course_grades") { emptyMap() }
        val talks = EduResource("talks", "core_message_get_conversations") { me -> mapOf("userid" to "$me", "limitfrom" to "0", "limitnum" to "50") }
        fun talk(id: Long) = EduResource("talk:$id", "core_message_get_conversation_messages") { me -> mapOf("currentuserid" to "$me", "convid" to "$id", "limitnum" to "100", "newest" to "1") }
        val unreadTalks = EduResource("unreadTalks", "core_message_get_unread_conversations_count") { me -> mapOf("useridto" to "$me") }
        const val SEND = "core_message_send_messages_to_conversation"
        const val READ_TALK = "core_message_mark_all_conversation_messages_as_read"
        const val TICK = "core_completion_update_activity_completion_status_manually"
        const val VOTE = "mod_choice_submit_choice_response"
    }
}

/** Wie [EduResource] für WebUntis; ein verbotener Bereich gilt als „nicht freigegeben“. */
internal class UntisResource(val key: String, val path: String, val policy: CachePolicy = CachePolicy.SCHOOL, val params: Map<String, String> = emptyMap()) {
    companion object {
        val permissions = UntisResource("messagePermissions", "rest/view/v1/messages/permissions", CachePolicy.FOREIGN)
        val recipients = UntisResource("messageRecipients", "rest/view/v1/messages/recipients/static/persons", CachePolicy.MASTER)
        val sent = UntisResource("messagesSent", "rest/view/v1/messages/sent")
        val unread = UntisResource("messagesUnread", "rest/view/v1/messages/status")
        val officeClasses = UntisResource("officeClasses", "public/officehours/classes", CachePolicy.MASTER)
        fun officeHours(classId: Long, day: String) = UntisResource("officeHours:$classId:$day", "public/officehours/hours", CachePolicy.FOREIGN, mapOf("date" to day, "klasseId" to "$classId"))
        fun services(classId: Int, from: String, to: String) = UntisResource("classServices", "classreg/classservices", CachePolicy.FOREIGN, mapOf("startDate" to from, "endDate" to to, "elementId" to "$classId"))
        fun exemptions(student: Int, from: String, to: String) = UntisResource("exemptions", "classreg/exemptions", CachePolicy.FOREIGN, mapOf("startDate" to from, "endDate" to to, "studentId" to "$student"))
        fun lesson(l: Lesson, person: SchoolRepository.Person) = UntisResource("lesson:${l.id}:${l.date}:${l.start}", "rest/view/v2/calendar-entry/detail", CachePolicy.FOREIGN, run {
            fun at(time: Int) = "%04d-%02d-%02dT%02d:%02d:00".format(l.date / 10000, l.date / 100 % 100, l.date % 100, time / 100, time % 100)
            mapOf("elementId" to "${person.id}", "elementType" to "${person.type.takeIf { it > 0 } ?: 5}", "startDateTime" to at(l.start), "endDateTime" to at(l.end), "homeworkOption" to "DUE")
        })
    }
}
