import SwiftUI

/// Lehrstoff, Notizen, Hausübungen und Anhänge einer Stunde. Ohne Inhalt oder Freigabe bleibt der Bereich unsichtbar.
struct LessonExtraView: View {
    @Environment(SchoolData.self) private var data
    let lesson: SchoolLesson
    let language: String
    @State private var entry = Entry<LessonExtra>()
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        Group {
            if !entry.denied, let extra = entry.value, !extra.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    if !extra.topic.isEmpty { part(tr("Lehrstoff", "Topic"), [extra.topic]) }
                    if !extra.homework.isEmpty { part(tr("Hausübungen", "Homework"), extra.homework) }
                    if !extra.notes.isEmpty { part(tr("Notizen der Schule", "School notes"), [extra.notes]) }
                    ForEach(Array(extra.files.enumerated()), id: \.offset) { _, file in attachment(file) }
                }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
            } else { Color.clear.frame(height: 0) }
        }
        .task { await load() }
    }

    private func part(_ title: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(Theme.font(.caption, .semibold)).foregroundStyle(Theme.textSecondary)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(UntisMessageDetailView.linked(line)).foregroundStyle(Theme.textPrimary).textSelection(.enabled)
            }
        }
    }

    @ViewBuilder private func attachment(_ file: UntisMessageAttachment) -> some View {
        if let id = file.storageID {
            RemoteFileRow(name: file.name, language: language) { [client = data.client] in try await client.untisAttachment(id) }
        } else if let url = file.openableURL {
            Link(destination: url) { Label(file.name, systemImage: "paperclip").foregroundStyle(Theme.accent) }
        }
    }

    private func load() async {
        let client = data.client, lesson = self.lesson
        // Zusammengelegte Doppelstunden haben ein eigenes Ende und damit eine eigene Antwort.
        let key = "lesson-\(lesson.id)-\(lesson.date)-\(lesson.startTime)-\(lesson.endTime)"
        let saved = await data.untis(LessonExtra.self, key, policy: .school, .saved) { try await client.untisLessonExtra(lesson) }
        if entry.snapshot == nil { entry = saved }
        let next = await data.untis(LessonExtra.self, key, policy: .school, .normal) { try await client.untisLessonExtra(lesson) }
        if !Task.isCancelled { entry = next }
    }
}
