import SwiftUI

/// Abstimmung: Optionen, Absenden nach Rückfrage, Ergebnis.
struct CourseChoiceView: View {
    @Environment(SchoolData.self) private var data
    let activity: SchoolCourseActivity
    let courseID: Int
    let language: String
    @State private var selection: Set<Int>?
    @State private var revision = 0
    @State private var confirming = false
    @State private var sending = false
    @State private var failure: String?
    private var instance: Int { activity.instance ?? 0 }
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        EduvidualReadView(language: language, resource: "choice-\(instance)", refreshRevision: revision, fetch: {
            [client = data.client, courseID = courseID, instance = instance, offered = data.offered] in
            try await client.choice(courseID: courseID, instance: instance, offered: offered)
        }) { detail in
            if let detail {
                options(detail)
                if let results = detail.results, !results.isEmpty { resultRows(results) }
            }
        }
        .navigationTitle(activity.name).navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func options(_ detail: ChoiceDetail) -> some View {
        let chosen = selection ?? Set(detail.options.filter(\.checked).map(\.id))
        let locked = (detail.answered && !detail.canUpdate) || !data.offers("mod_choice_submit_choice_response")
        Section {
            if !detail.intro.isEmpty { Text(detail.intro) }
            if detail.options.isEmpty { Text(tr("Keine Optionen.", "No options.")).foregroundStyle(Theme.textSecondary) }
            ForEach(detail.options) { option in
                Button { pick(option.id, detail, chosen) } label: {
                    HStack {
                        Image(systemName: chosen.contains(option.id) ? (detail.multiple ? "checkmark.square.fill" : "largecircle.fill.circle") : (detail.multiple ? "square" : "circle"))
                            .foregroundStyle(option.selectable ? Theme.accent : Theme.textSecondary)
                        Text(option.text).foregroundStyle(option.selectable ? Theme.textPrimary : Theme.textSecondary)
                        Spacer()
                        if !option.selectable { Text(tr("nicht wählbar", "unavailable")).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary) }
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(locked || sending || !option.selectable)
                .accessibilityAddTraits(chosen.contains(option.id) ? .isSelected : [])
            }
        }
        Section {
            if detail.answered { Label(tr("Du hast abgestimmt.", "You have voted."), systemImage: "checkmark.circle.fill").foregroundStyle(Theme.success) }
            if let failure { Text(failure).foregroundStyle(Theme.cancelled) }
            if locked {
                if !detail.answered {
                    NavigationLink(tr("Auf Eduvidual abstimmen", "Vote on Eduvidual")) {
                        EduvidualBrowserView(title: activity.name, url: activity.browserURL, language: language)
                    }
                }
            } else {
                Button(sending ? tr("Wird gesendet …", "Sending…") : tr("Abstimmen", "Vote")) { confirming = true }
                    .disabled(sending || !detail.isValid(chosen))
                    .confirmationDialog(tr("Bei „\(activity.name)“ abstimmen?", "Vote in “\(activity.name)”?"), isPresented: $confirming, titleVisibility: .visible) {
                        Button(tr("Abstimmen", "Vote")) { Task { await send(chosen) } }
                    } message: { Text(detail.options.filter { chosen.contains($0.id) }.map(\.text).joined(separator: ", ")) }
            }
        }
    }

    private func resultRows(_ results: [ChoiceResult]) -> some View {
        let most = max(1, results.map(\.count).max() ?? 1)
        return Section(tr("Ergebnis", "Results")) {
            ForEach(Array(results.enumerated()), id: \.offset) { _, result in
                ProgressView(value: Double(result.count), total: Double(most)) { LabeledContent(result.text, value: String(result.count)) }.tint(Theme.accent)
            }
        }
    }

    private func pick(_ id: Int, _ detail: ChoiceDetail, _ chosen: Set<Int>) {
        var next = detail.multiple ? chosen : []
        if chosen.contains(id) { next.remove(id) } else { next.insert(id) }
        selection = next
    }

    private func send(_ chosen: Set<Int>) async {
        guard !sending else { return }
        sending = true
        failure = nil
        defer { sending = false }
        do {
            try await data.client.sendChoice(instance: instance, selection: chosen)
            selection = nil
        } catch let error as MoodleRejection {
            failure = tr("Eduvidual hat die Stimme nicht angenommen.", "Eduvidual did not accept the vote.") + (error.message.isEmpty ? "" : " " + error.message)
        } catch {
            failure = tr("Unklar, ob deine Stimme angekommen ist. Unten steht der Stand von Eduvidual.", "It is unclear whether your vote arrived. Below is what Eduvidual has.")
        }
        revision += 1
    }
}

/// Feedback: Stand und Fragen lesen; ausgefüllt wird auf Eduvidual.
struct CourseFeedbackView: View {
    @Environment(SchoolData.self) private var data
    let activity: SchoolCourseActivity
    let language: String
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        let instance = activity.instance ?? 0
        EduvidualReadView(language: language, resource: "feedback-\(instance)", fetch: { [client = data.client, offered = data.offered] in
            try await client.feedback(instance, offered: offered)
        }) { detail in
            if let detail {
                Section {
                    Text(status(detail))
                    if detail.anonymous { Text(tr("Die Antworten sind anonym.", "Answers are anonymous.")).foregroundStyle(Theme.textSecondary) }
                    if detail.open, detail.canSubmit {
                        NavigationLink(tr("Auf Eduvidual ausfüllen", "Fill in on Eduvidual")) {
                            EduvidualBrowserView(title: activity.name, url: activity.browserURL, language: language)
                        }
                    }
                }
                if !detail.questions.isEmpty {
                    Section(tr("Fragen", "Questions")) {
                        ForEach(Array(detail.questions.enumerated()), id: \.offset) { _, question in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(question.title)
                                if !question.options.isEmpty {
                                    Text(question.options.joined(separator: " · ")).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(activity.name).navigationBarTitleDisplayMode(.inline)
    }

    private func status(_ detail: FeedbackDetail) -> String {
        if detail.submitted { return tr("Du hast dieses Feedback schon abgegeben.", "You have already submitted this feedback.") }
        if !detail.open { return tr("Dieses Feedback ist gerade geschlossen.", "This feedback is currently closed.") }
        return detail.canSubmit ? tr("Noch nicht ausgefüllt.", "Not filled in yet.") : tr("Du kannst dieses Feedback nicht ausfüllen.", "You cannot fill in this feedback.")
    }
}
