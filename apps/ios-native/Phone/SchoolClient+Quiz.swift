import Foundation

/// Testversuche. Jede Funktion ist genau eine Anfrage; Reihenfolge, Wiederholung und Zeit regelt `QuizRun`.
extension SchoolClient {
    private func quizRead(_ function: String, _ fields: [String: String]) async throws -> Data {
        try await moodleCall(function, parameters: fields, readOnly: true, detailed: true)
    }
    private func quizWrite(_ function: String, _ fields: [String: String]) async throws -> Data {
        try await moodleCall(function, parameters: fields, readOnly: false, detailed: true)
    }

    func quizInfo(courseID: Int, instance: Int) async throws -> QuizInfo {
        let list = try QuizModels.quizzes(await quizRead("mod_quiz_get_quizzes_by_courses", ["courseids[0]": String(courseID)]))
        guard let quiz = list.first(where: { $0.id == instance }) else { throw EduvidualError.unexpectedResponse }
        return quiz
    }

    func quizAccess(_ quiz: Int) async throws -> QuizAccess {
        try QuizModels.access(await quizRead("mod_quiz_get_quiz_access_information", ["quizid": String(quiz)]))
    }

    func quizTypes(_ quiz: Int) async throws -> [String] {
        try QuizModels.types(await quizRead("mod_quiz_get_quiz_required_qtypes", ["quizid": String(quiz)]))
    }

    func quizAttempts(_ quiz: Int) async throws -> [QuizAttempt] {
        try QuizModels.attempts(await quizRead("mod_quiz_get_user_attempts", ["quizid": String(quiz), "status": "all"]))
    }

    func startQuiz(_ quiz: Int, password: String?) async throws -> QuizAttempt {
        var fields = QuizModels.preflight(password)
        fields["quizid"] = String(quiz)
        return try QuizModels.started(await quizWrite("mod_quiz_start_attempt", fields))
    }

    func quizPage(_ attempt: Int, page: Int, password: String?) async throws -> QuizPage {
        var fields = QuizModels.preflight(password)
        fields["attemptid"] = String(attempt)
        fields["page"] = String(page)
        return try QuizModels.page(await quizRead("mod_quiz_get_attempt_data", fields), page: page)
    }

    func quizEnd(_ quiz: Int, attempt: Int) async throws -> Date? {
        try QuizModels.endTime(await quizRead("mod_quiz_get_attempt_access_information", ["quizid": String(quiz), "attemptid": String(attempt)]))
    }

    func quizSummary(_ attempt: Int, password: String?) async throws -> [QuizSummaryRow] {
        var fields = QuizModels.preflight(password)
        fields["attemptid"] = String(attempt)
        return try QuizModels.summary(await quizRead("mod_quiz_get_attempt_summary", fields))
    }

    func saveQuiz(_ attempt: Int, answers: [QuizField], password: String?) async throws {
        try QuizModels.validateSaved(await quizWrite("mod_quiz_save_attempt", QuizModels.saveFields(attempt: attempt, answers: answers, password: password)))
    }

    /// Neuer Zustand des Versuchs.
    func processQuiz(_ attempt: Int, answers: [QuizField], finish: Bool, timeUp: Bool, password: String?) async throws -> String {
        try QuizModels.processed(await quizWrite("mod_quiz_process_attempt", QuizModels.processFields(
            attempt: attempt, answers: answers, finish: finish, timeUp: timeUp, password: password)))
    }

    /// Auswertung; das HTML ist gesäubert, Bilder sind eingesetzt.
    func quizReview(_ attempt: Int) async throws -> QuizReview {
        let review = try QuizModels.review(await quizRead("mod_quiz_get_attempt_review", ["attemptid": String(attempt)]))
        var questions: [QuizQuestion] = []
        for item in review.questions {
            questions.append(QuizQuestion(slot: item.slot, number: item.number, type: item.type, html: await safeHTML(item.html), status: item.status,
                                          blocked: item.blocked))
        }
        return QuizReview(grade: review.grade, notes: review.notes, questions: questions)
    }
}
