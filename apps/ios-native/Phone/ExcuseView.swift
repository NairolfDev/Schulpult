import SwiftUI
import UIKit

/// Entschuldigung ausgeben: offene Abwesenheiten wählen, als PDF teilen oder drucken. Es wird nichts an die Schule gesendet.
struct ExcuseView: View {
    let entries: [AbsenceEntry]
    let school: SchoolCalendar
    let schoolName: String
    let username: String
    let language: String
    @Environment(\.dismiss) private var dismiss
    @AppStorage("excuseStudent") private var student = ""
    @AppStorage("excuseClass") private var className = ""
    @AppStorage("excuseTeacher") private var teacher = ""
    @AppStorage("excuseSelfAuthorized") private var selfAuthorized = false
    @State private var chosen = Set<Int>()
    @State private var reason = ""
    @State private var file: URL?
    @State private var error: String?

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    private var calendar: Calendar { .current }
    private var open: [AbsenceEntry] { entries.filter { $0.status == .open } }
    private var selected: [AbsenceEntry] { open.enumerated().filter { chosen.contains($0.offset) }.map { $0.element } }
    private var note: ExcuseNote { ExcuseNote.make(entries: selected, calendar: calendar, school: school, customReason: reason) }

    var body: some View {
        NavigationStack {
            LookForm {
                Section(tr("Abwesenheiten", "Absences")) {
                    if open.isEmpty { Text(tr("Keine offenen Abwesenheiten.", "No open absences.")).foregroundStyle(Theme.textSecondary) }
                    ForEach(Array(open.enumerated()), id: \.offset) { index, entry in
                        Toggle(isOn: Binding(get: { chosen.contains(index) }, set: { on in
                            if on { chosen.insert(index) } else { chosen.remove(index) }
                            file = nil
                        })) {
                            VStack(alignment: .leading) {
                                Text(entry.start == entry.end ? ExcuseNote.date(entry.start) : ExcuseNote.date(entry.start) + " – " + ExcuseNote.date(entry.end))
                                if !entry.reason.isEmpty { Text(entry.reason).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary) }
                            }
                        }
                    }
                }
                Section(tr("Angaben", "Details")) {
                    TextField(tr("Name", "Name"), text: $student)
                    TextField(tr("Klasse", "Class"), text: $className)
                    TextField(tr("Klassenlehrkraft", "Class teacher"), text: $teacher)
                    TextField(tr("Grund (ersetzt die Gründe aus WebUntis)", "Reason (replaces the reasons from WebUntis)"), text: $reason)
                    Toggle(tr("Eigenberechtigt", "Of legal age"), isOn: $selfAuthorized)
                }
                Section {
                    Text(tr("\(note.rows.count) Tage, \(note.totalUnits) Stunden", "\(note.rows.count) days, \(note.totalUnits) hours"))
                    Button(tr("Als PDF teilen", "Share as PDF")) { prepare { file = $0 } }
                        .disabled(note.rows.isEmpty)
                    if let file {
                        ShareLink(item: file) { Label(tr("PDF öffnen oder senden", "Open or send PDF"), systemImage: "square.and.arrow.up") }
                    }
                    Button(tr("Drucken", "Print")) { prepare { printPDF($0) } }
                        .disabled(note.rows.isEmpty)
                    if let error { Text(error).foregroundStyle(Theme.cancelled) }
                } footer: {
                    Text(tr("Das Dokument bleibt deutsch und wird nur auf diesem Gerät erzeugt. Unterschreiben und Abgeben übernimmst du.",
                            "The document stays German and is created on this device only. You sign and hand it in yourself."))
                }
            }
            .navigationTitle(tr("Entschuldigung", "Excuse note"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Schließen", "Close")) { dismiss() } } }
            .onAppear {
                if chosen.isEmpty { chosen = Set(open.indices) }
                if student.isEmpty { student = username }
            }
        }
    }

    private func prepare(_ then: (URL) -> Void) {
        error = nil
        let year = school.schoolYear(containing: Date(), calendar: calendar)
        let header = ExcuseHeader(student: student.isEmpty ? username : student, className: className, teacher: teacher, school: schoolName,
                                  selfAuthorized: selfAuthorized, schoolYear: "\(year.lowerBound / 10000)/\(year.upperBound / 10000)", username: username)
        let data = ExcusePDF.render(note: note, header: header, calendar: calendar)
        let name = ExcuseNote.fileName(school: schoolName, day: AbsenceStats.number(Date(), calendar))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            then(url)
        } catch { self.error = tr("Das PDF konnte nicht erstellt werden.", "Could not create the PDF.") }
    }

    private func printPDF(_ url: URL) {
        guard UIPrintInteractionController.isPrintingAvailable else {
            error = tr("Drucken ist auf diesem Gerät nicht verfügbar.", "Printing is not available on this device.")
            return
        }
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = url.lastPathComponent
        let controller = UIPrintInteractionController.shared
        controller.printInfo = info
        controller.printingItem = url
        _ = controller.present(animated: true)
    }
}
