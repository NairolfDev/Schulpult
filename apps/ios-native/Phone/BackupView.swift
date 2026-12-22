import SwiftUI
import UniformTypeIdentifiers

/// Sicherung der lokalen Noten, Planer und Notizen im Flutter-Format (Datei oder eingefügter Text).
struct BackupView: View {
    let server: String
    let school: String
    let username: String
    let language: String
    let profileChanged: () -> Void
    @State private var file: URL?
    @State private var pasted = ""
    @State private var picking = false
    @State private var message: String?
    @State private var failed = false
    @State private var pendingImport: BackupContents?

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        LookForm {
            Section(tr("Exportieren", "Export")) {
                if let file {
                    ShareLink(item: file) { Label(tr("Sicherung teilen", "Share backup"), systemImage: "square.and.arrow.up") }
                }
                Text(tr("Enthält Noten, Aufgaben, Notizen und Hausübungshäkchen dieses Schulprofils. Zugangsdaten sind nicht enthalten.",
                        "Contains grades, tasks, notes and homework ticks of this school profile. Sign-in details are not included."))
                    .font(Theme.font(.footnote)).foregroundStyle(Theme.textSecondary)
            }
            Section(tr("Importieren", "Import")) {
                Button(tr("Datei wählen", "Choose file")) { picking = true }
                TextField(tr("Oder JSON-Text einfügen", "Or paste JSON text"), text: $pasted, axis: .vertical).lineLimit(3...8)
                Button(tr("Text importieren", "Import text")) { prepare(pasted) }
                    .disabled(pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let message { Section { Text(message).foregroundStyle(failed ? Theme.cancelled : Theme.textSecondary) } }
        }
        .navigationTitle(tr("Sicherung", "Backup"))
        .task(id: "\(server)|\(school)|\(username)") { exportFile() }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.json, .plainText]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else { return report(tr("Datei konnte nicht gelesen werden.", "Could not read the file."), failed: true) }
            prepare(text)
        }
        .alert(tr("Sicherung importieren?", "Import backup?"), isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } })) {
            Button(tr("Importieren", "Import")) { if let pendingImport { apply(pendingImport) }; pendingImport = nil }
            Button(tr("Abbrechen", "Cancel"), role: .cancel) { pendingImport = nil }
        } message: {
            Text(tr("\(pendingImport?.itemCount ?? 0) Einträge werden mit den vorhandenen Daten zusammengeführt. Gleiche Einträge werden ersetzt.",
                    "\(pendingImport?.itemCount ?? 0) items are merged into your existing data. Matching items are replaced."))
        }
    }

    private func report(_ text: String, failed: Bool) { message = text; self.failed = failed }

    private func exportFile() {
        do {
            let book = try GradeBookStore().load(server: server, school: school, username: username)
            let planner = try PlannerStore().load(server: server, school: school, username: username)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("units-sicherung.json")
            try Data(try BackupCodec.encode(book: book, planner: planner, now: Date()).utf8).write(to: url, options: [.atomic, .completeFileProtection])
            file = url
        } catch { file = nil; report(tr("Die Sicherung konnte nicht erstellt werden.", "Could not create the backup."), failed: true) }
    }

    private func prepare(_ text: String) {
        do {
            let contents = try BackupCodec.decode(text)
            pendingImport = contents
        } catch { report(tr("Das ist keine gültige Schulpult-Sicherung.", "This is not a valid Schulpult backup."), failed: true) }
    }

    private func apply(_ contents: BackupContents) {
        do {
            if let imported = contents.gradeBook {
                let store = GradeBookStore()
                try store.save(BackupCodec.mergeGrades(try store.load(server: server, school: school, username: username), imported),
                               server: server, school: school, username: username)
            }
            if let imported = contents.planner {
                let store = PlannerStore()
                try store.save(BackupCodec.mergePlanner(try store.load(server: server, school: school, username: username), imported),
                               server: server, school: school, username: username)
            }
            pasted = ""
            report(tr("\(contents.itemCount) Einträge importiert.", "Imported \(contents.itemCount) items."), failed: false)
            exportFile()
            profileChanged()
        } catch { report(tr("Der Import konnte nicht gespeichert werden.", "Could not save the import."), failed: true) }
    }
}
