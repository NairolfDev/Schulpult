import SwiftUI

struct PlannerView: View {
    @Environment(\.scenePhase) private var scenePhase
    let server: String
    let school: String
    let username: String
    let language: String
    let profileRevision: Int
    var lessons: [SchoolLesson] = []
    let profileChanged: () -> Void
    private let store = PlannerStore()
    @State private var data = PlannerData()
    @State private var loaded = false
    @State private var error: String?
    @State private var editing: PlannerTask?
    @State private var deleted: PlannerTask?
    @State private var noteSubject = ""
    @State private var noteText = ""
    @State private var selectedNote: String?
    @State private var reminderStatus: PlannerReminderScheduler.Result?

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    var body: some View {
        LookList {
            if let error { Section { Text(error).foregroundStyle(Theme.cancelled) } }
            if let reminderStatus {
                switch reminderStatus {
                case .ready(let count) where count > 0:
                    Text(tr("Geplante Aufgabenerinnerungen", "Scheduled task reminders") + " · \(count)").font(Theme.font(.footnote))
                case .permissionRequired:
                    Text(tr("Aktiviere Schulpult-Mitteilungen in den iOS-Einstellungen.", "Enable Schulpult notifications in iOS Settings.")).font(Theme.font(.footnote))
                case .failed:
                    Text(tr("Aufgabenerinnerungen konnten nicht geplant werden.", "Could not schedule task reminders.")).foregroundStyle(Theme.cancelled)
                default: EmptyView()
                }
            }
            Section {
                NavigationLink {
                    GradeBookView(server: server, school: school, username: username, language: language,
                                  profileRevision: profileRevision, lessons: lessons, hideNavBar: false, profileChanged: profileChanged)
                } label: {
                    Label(tr("Notenbuch", "Gradebook"), systemImage: "list.number")
                }
                NavigationLink {
                    BackupView(server: server, school: school, username: username, language: language, profileChanged: profileChanged)
                } label: {
                    Label(tr("Sicherung", "Backup"), systemImage: "externaldrive")
                }
            }
            if loaded {
                Section(tr("Meine Aufgaben", "My tasks")) {
                    if data.todos.isEmpty { Text(tr("Noch keine Aufgaben.", "No tasks yet.")).foregroundStyle(Theme.textSecondary) }
                    ForEach(data.todos) { task in
                        HStack {
                            Button { toggle(task.id) } label: {
                                ZStack {
                                    if task.done {
                                        Circle().fill(Theme.success)
                                        Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.canvas)
                                    } else {
                                        Circle().stroke(Theme.homework, lineWidth: 2)
                                    }
                                }
                                .frame(width: 24, height: 24)
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityLabel(task.done ? tr("Als offen markieren", "Mark incomplete") : tr("Als erledigt markieren", "Mark complete"))
                            Button { editing = task } label: {
                                VStack(alignment: .leading) {
                                    Text(task.title).strikethrough(task.done)
                                    if let subject = task.subject, !subject.isEmpty { Text(subject).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary) }
                                    if let date = PlannerDates.date(task.due) { Text(date, style: .date).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary) }
                                    if let items = task.checklist, !items.isEmpty { Text("\(items.filter(\.done).count)/\(items.count)").font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary) }
                                }
                            }.buttonStyle(.plain)
                        }
                    }.onDelete { offsets in
                        guard let index = offsets.first, data.todos.indices.contains(index) else { return }
                        let task = data.todos[index]
                        var next = data; next.todos.remove(at: index)
                        if persist(next) { deleted = task }
                    }
                    Button { editing = PlannerTask() } label: { Label(tr("Aufgabe hinzufügen", "Add task"), systemImage: "plus") }
                    if let deleted {
                        Button(tr("Löschen rückgängig", "Undo deletion")) {
                            var next = data; next.todos.append(deleted)
                            if persist(next) { self.deleted = nil }
                        }
                    }
                    if data.todos.contains(where: \.done) {
                        Button(tr("Erledigte entfernen", "Remove completed"), role: .destructive) {
                            var next = data; next.todos.removeAll(where: \.done); _ = persist(next)
                        }
                    }
                }
                Section(tr("Fachnotizen", "Subject notes")) {
                    ForEach(data.notes.keys.filter { $0.hasPrefix("S:") }.sorted(), id: \.self) { key in
                        Button(String(key.dropFirst(2))) { selectedNote = key; noteSubject = String(key.dropFirst(2)); noteText = data.notes[key] ?? "" }
                    }
                    TextField(tr("Fach", "Subject"), text: $noteSubject)
                    TextField(tr("Notiz", "Note"), text: $noteText, axis: .vertical).lineLimit(3...8)
                    Button(tr("Notiz speichern", "Save note")) { saveNote() }.disabled(noteSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if selectedNote != nil { Button(tr("Bearbeitung abbrechen", "Cancel editing")) { clearNote() } }
                    Text(tr("Eine leere Notiz entfernt den Eintrag.", "An empty note removes the entry.")).font(Theme.font(.footnote)).foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .navigationTitle(tr("Planer", "Planner"))
        .task(id: "\(server)|\(school)|\(username)") { load() }
        .onChange(of: profileRevision) { _, _ in reloadSyncedData() }
        .onAppear { if loaded { reloadSyncedData() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, loaded { updateReminders(requestPermission: false) }
        }
        .sheet(item: $editing) { task in
            PlannerTaskEditor(task: task, language: language) { updated in
                var next = data
                if let index = next.todos.firstIndex(where: { $0.id == updated.id }) { next.todos[index] = updated } else { next.todos.append(updated) }
                let newReminder = updated.remindAt != nil && updated.remindAt != task.remindAt && !updated.done
                return persist(next, requestReminderPermission: newReminder)
            }
        }
    }
    private func load() {
        loaded = false; error = nil; deleted = nil; clearNote()
        reloadSyncedData()
    }
    private func reloadSyncedData() {
        do {
            data = try store.load(server: server, school: school, username: username)
            loaded = true
            error = nil
            updateReminders(requestPermission: false)
        }
        catch { self.error = tr("Planer konnte nicht geladen werden. Bitte erneut öffnen.", "Could not load planner. Please reopen it.") }
    }
    @discardableResult private func persist(_ next: PlannerData, requestReminderPermission: Bool = false) -> Bool {
        do {
            try store.save(next, server: server, school: school, username: username)
            let tasksChanged = data.todos != next.todos
            data = next
            error = nil
            if tasksChanged { updateReminders(requestPermission: requestReminderPermission) }
            profileChanged()
            return true
        }
        catch { self.error = tr("Änderung konnte nicht gespeichert werden.", "Could not save the change."); return false }
    }
    private func updateReminders(requestPermission: Bool) {
        let tasks = data.todos
        let profile = EduvidualCache.profileKey(server: server, school: school, username: username)
        Task {
            let result = await PlannerReminderScheduler.shared.refresh(tasks: tasks, profile: profile, language: language, requestPermission: requestPermission)
            if case .replaced = result { return }
            reminderStatus = result
        }
    }
    private func toggle(_ id: String) {
        Haptics.tap()
        var next = data
        guard let index = next.todos.firstIndex(where: { $0.id == id }) else { return }
        next.todos[index].done.toggle()
        next.todos[index].doneAt = next.todos[index].done ? PlannerDates.string(Date()) : nil
        _ = persist(next)
    }
    private func saveNote() {
        let key = "S:" + noteSubject.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        var next = data
        if let selectedNote, selectedNote != key { next.notes.removeValue(forKey: selectedNote) }
        if noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { next.notes.removeValue(forKey: key) } else { next.notes[key] = noteText }
        if persist(next) { clearNote() }
    }
    private func clearNote() { selectedNote = nil; noteSubject = ""; noteText = "" }
}

private struct PlannerTaskEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var task: PlannerTask
    let language: String
    let save: (PlannerTask) -> Bool
    @State private var newItem = ""
    @State private var saveFailed = false
    @State private var hasDue: Bool
    @State private var due: Date
    @State private var hasReminder: Bool
    @State private var reminder: Date
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    init(task: PlannerTask, language: String, save: @escaping (PlannerTask) -> Bool) {
        _task = State(initialValue: task); self.language = language; self.save = save
        _hasDue = State(initialValue: task.due != nil); _due = State(initialValue: PlannerDates.date(task.due) ?? Date())
        _hasReminder = State(initialValue: task.remindAt != nil); _reminder = State(initialValue: PlannerDates.date(task.remindAt) ?? Date())
    }
    var body: some View {
        NavigationStack {
            LookForm {
                if saveFailed { Text(tr("Änderung konnte nicht gespeichert werden.", "Could not save the change.")).foregroundStyle(Theme.cancelled) }
                TextField(tr("Titel", "Title"), text: $task.title)
                TextField(tr("Fach", "Subject"), text: Binding(get: { task.subject ?? "" }, set: { task.subject = $0 }))
                Toggle(tr("Fälligkeitsdatum", "Due date"), isOn: $hasDue)
                if hasDue { DatePicker(tr("Fällig", "Due"), selection: $due, displayedComponents: .date) }
                Toggle(tr("Erinnerungszeit", "Reminder time"), isOn: $hasReminder)
                if hasReminder {
                    DatePicker(tr("Erinnerung", "Reminder"), selection: $reminder)
                    if reminder <= Date() {
                        Text(tr("Wähle für eine Mitteilung einen Zeitpunkt in der Zukunft.", "Choose a future time to receive a notification.")).font(Theme.font(.footnote)).foregroundStyle(Theme.textSecondary)
                    }
                }
                TextField(tr("Notiz", "Note"), text: Binding(get: { task.note ?? "" }, set: { task.note = $0 }), axis: .vertical)
                Section(tr("Checkliste", "Checklist")) {
                    ForEach(Array((task.checklist ?? []).enumerated()), id: \.offset) { index, item in
                        HStack {
                            Button { toggleItem(index) } label: { Image(systemName: item.done ? "checkmark.circle.fill" : "circle") }.buttonStyle(.plain)
                                .accessibilityLabel(item.done ? tr("Als offen markieren", "Mark incomplete") : tr("Als erledigt markieren", "Mark complete"))
                            Text(item.text)
                        }
                    }.onDelete { offsets in
                        var items = task.checklist ?? []; items.remove(atOffsets: offsets); task.checklist = items
                    }
                    HStack {
                        TextField(tr("Neuer Schritt", "New step"), text: $newItem)
                        Button(tr("Hinzufügen", "Add")) {
                            let text = newItem.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !text.isEmpty else { return }
                            var items = task.checklist ?? []; items.append(PlannerChecklistItem(text: text)); task.checklist = items; newItem = ""
                        }.disabled(newItem.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .navigationTitle(tr("Aufgabe", "Task"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Abbrechen", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Speichern", "Save")) {
                        task.title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        task.due = hasDue ? PlannerDates.string(due) : nil
                        task.remindAt = hasReminder ? PlannerDates.string(reminder) : nil
                        if save(task) { dismiss() } else { saveFailed = true }
                    }.disabled(task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
    private func toggleItem(_ index: Int) {
        var items = task.checklist ?? []
        guard items.indices.contains(index) else { return }
        items[index].done.toggle(); task.checklist = items
        task.done = !items.isEmpty && items.allSatisfy(\.done)
        task.doneAt = task.done ? (task.doneAt ?? PlannerDates.string(Date())) : nil
    }
}
