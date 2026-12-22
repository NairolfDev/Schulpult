import SwiftUI

/// Abwesenheit an WebUntis melden (nur auf Nutzeraktion, nach Bestätigung).
struct AbsenceReportView: View {
    @Environment(\.dismiss) private var dismiss
    let language: String
    let submit: (AbsenceReport) async throws -> Void
    @State private var start = Date()
    @State private var end = Date()
    @State private var wholeDay = true
    @State private var from = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var until = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var reason = AbsenceReport.Reason.illness
    @State private var note = ""
    @State private var busy = false
    @State private var confirm = false
    @State private var message: String?

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    private func number(_ date: Date, time: Bool = false) -> Int {
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return time ? (c.hour ?? 0) * 100 + (c.minute ?? 0) : (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }
    private var report: AbsenceReport {
        AbsenceReport(start: number(start), end: number(end), wholeDay: wholeDay, from: number(from, time: true),
                      until: number(until, time: true), reason: reason, note: note)
    }

    var body: some View {
        NavigationStack {
            LookForm {
                Section {
                    DatePicker(tr("Von", "From"), selection: $start, displayedComponents: .date)
                        .onChange(of: start) { _, value in if end < value { end = value } }
                    DatePicker(tr("Bis", "To"), selection: $end, in: start..., displayedComponents: .date)
                    Toggle(tr("Ganztägig", "Whole day"), isOn: $wholeDay)
                    if !wholeDay {
                        DatePicker(tr("Ab", "From time"), selection: $from, displayedComponents: .hourAndMinute)
                        DatePicker(tr("Bis", "Until"), selection: $until, displayedComponents: .hourAndMinute)
                    }
                }
                Section(tr("Grund", "Reason")) {
                    Picker(tr("Grund", "Reason"), selection: $reason) {
                        ForEach(AbsenceReport.Reason.allCases) { Text($0.label(language)).tag($0) }
                    }.pickerStyle(.inline).labelsHidden()
                    TextField(tr("Notiz", "Note"), text: $note, axis: .vertical)
                }
                if let message { Section { Text(message).foregroundStyle(Theme.cancelled) } }
                Section {
                    Button(tr("Melden", "Report")) { confirm = true }.disabled(busy || !report.isValid)
                    Text(tr("Die Meldung geht direkt an WebUntis und ist nur möglich, wenn deine Schule es erlaubt.",
                            "The report is sent straight to WebUntis and only works if your school allows it."))
                        .font(Theme.font(.footnote)).foregroundStyle(Theme.textSecondary)
                }
            }
            .navigationTitle(tr("Abwesenheit melden", "Report absence"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Abbrechen", "Cancel")) { dismiss() } } }
            .alert(tr("Abwesenheit an WebUntis melden?", "Report this absence to WebUntis?"), isPresented: $confirm) {
                Button(tr("Melden", "Report")) { Task { await send() } }
                Button(tr("Abbrechen", "Cancel"), role: .cancel) {}
            }
        }
    }

    private func send() async {
        busy = true; message = nil
        defer { busy = false }
        do { try await submit(report); dismiss() }
        catch SchoolClient.UntisModuleError.permission { message = tr("Deine Schule erlaubt das Melden nicht.", "Your school does not allow reporting.") }
        catch SchoolClient.UntisModuleError.sessionExpired { message = tr("Die Sitzung ist abgelaufen. Bitte erneut anmelden.", "Your session expired. Please sign in again.") }
        catch { message = tr("Die Meldung konnte nicht gesendet werden.", "Could not send the report.") }
    }
}
