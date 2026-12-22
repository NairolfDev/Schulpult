import SwiftUI

/// Private notes for one lesson and its subject (planner keys "L:date:SUBJECT:start" and "S:SUBJECT", like Flutter).
struct LessonNotesView: View {
    @Environment(\.dismiss) private var dismiss
    let lesson: SchoolLesson
    let server: String
    let school: String
    let username: String
    let language: String
    let profileChanged: () -> Void
    private let store = PlannerStore()
    @State private var data = PlannerData()
    @State private var lessonNote = ""
    @State private var subjectNote = ""
    @State private var failed = false
    @State private var loaded = true
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    private var lessonKey: String { PlannerLogic.lessonNoteKey(date: lesson.date, subject: lesson.subject, start: lesson.startTime) }
    private var subjectKey: String { PlannerLogic.subjectNoteKey(lesson.subject) }
    var body: some View {
        NavigationStack {
            LookForm {
                if failed { Text(tr("Änderung konnte nicht gespeichert werden.", "Could not save the change.")).foregroundStyle(Theme.cancelled) }
                Section(tr("Notiz zur Stunde", "Lesson note")) {
                    TextField(tr("Notiz", "Note"), text: $lessonNote, axis: .vertical).lineLimit(2...8)
                }
                if !lesson.subject.isEmpty {
                    Section(tr("Fachnotiz", "Subject note") + " · " + lesson.subject) {
                        TextField(tr("Notiz", "Note"), text: $subjectNote, axis: .vertical).lineLimit(2...8)
                    }
                }
            }
            .navigationTitle(lesson.subject.isEmpty ? tr("Unterricht", "Lesson") : lesson.subject)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Abbrechen", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(tr("Speichern", "Save")) { save() }.disabled(!loaded) }
            }
            .task {
                do { data = try store.load(server: server, school: school, username: username) } catch { failed = true; loaded = false; return }
                lessonNote = data.notes[lessonKey] ?? ""
                subjectNote = data.notes[subjectKey] ?? ""
            }
        }
    }
    private func save() {
        var next = PlannerLogic.settingNote(data, key: lessonKey, text: lessonNote)
        if !lesson.subject.isEmpty { next = PlannerLogic.settingNote(next, key: subjectKey, text: subjectNote) }
        do {
            if next != data { try store.save(next, server: server, school: school, username: username); profileChanged() }
            dismiss()
        } catch { failed = true }
    }
}
