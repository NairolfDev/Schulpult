import SwiftUI

/// Fehlzeiten fürs Schuljahr: Summe, Grenze, Fristen und Filter offen/entschuldigt/alle.
struct AbsenceYearView: View {
    let entries: [AbsenceEntry]
    var school = SchoolCalendar()
    var schoolName = ""
    var username = ""
    let language: String
    var report: ((AbsenceReport) async throws -> Void)? = nil
    @AppStorage("absenceThresholdHours") private var threshold = 32
    @AppStorage("excuseDeadlineDays") private var excuseDays = 7
    @State private var filter: Filter = .open
    @State private var showExcuse = false
    @State private var showReport = false

    private enum Filter: String, CaseIterable, Identifiable {
        case open, excused, all
        var id: String { rawValue }
    }

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    private var calendar: Calendar { .current }
    private var year: ClosedRange<Int> { school.schoolYear(containing: Date(), calendar: calendar) }
    private var today: Int { AbsenceStats.number(Date(), calendar) }

    private func label(_ filter: Filter) -> String {
        switch filter {
        case .open: return tr("Offen", "Open")
        case .excused: return tr("Entschuldigt", "Excused")
        case .all: return tr("Alle", "All")
        }
    }

    private func formatted(_ value: Int) -> String {
        let year = value / 10000, month = value / 100 % 100, day = value % 100
        return language == "en" ? "\(year)-\(String(format: "%02d-%02d", month, day))" : "\(day).\(month).\(year)"
    }

    private func statusText(_ status: AbsenceEntry.Status) -> String {
        switch status {
        case .excused: return tr("Entschuldigt", "Excused")
        case .open: return tr("Offen", "Open")
        case .unknown: return tr("Status unbekannt", "Unknown status")
        }
    }

    private var summary: AbsenceSummary { AbsenceStats.summary(entries, year: year, calendar: calendar, school: school) }

    private var shown: [AbsenceEntry] {
        entries.filter { year.contains($0.start) }.filter {
            switch filter {
            case .open: return $0.status == .open
            case .excused: return $0.status == .excused
            case .all: return true
            }
        }
    }

    private func levelColor(_ level: Int) -> Color {
        [Color.green, Color.yellow, Color.orange, Color.red][min(max(level, 0), 3)]
    }

    var body: some View {
        Group {
            Stepper(tr("Grenze", "Limit") + ": \(threshold) h", value: $threshold, in: 4...200, step: 2)
            Stepper(tr("Frist", "Deadline") + ": \(excuseDays) " + tr("Tage", "days"), value: $excuseDays, in: 1...60)
            Group {
                let totals = summary
                let level = WatchAbsence(hours: totals.openHours, limit: threshold).level
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Unentschuldigt", "Unexcused") + ": \(totals.openHours) / \(threshold) h").font(.headline)
                    ProgressView(value: min(Double(totals.openHours), Double(max(threshold, 1))), total: Double(max(threshold, 1)))
                        .tint(levelColor(level))
                    Text(tr("Entschuldigt", "Excused") + ": \(totals.excusedHours) h").font(.subheadline)
                    if totals.unknownHours > 0 {
                        Text(tr("Status unbekannt", "Unknown status") + ": \(totals.unknownHours) h").font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let next = AbsenceStats.nextDeadline(entries, today: today, defaultDays: excuseDays, calendar: calendar) {
                        Text(tr("Nächste Frist", "Next deadline") + ": " + formatted(next)).font(.subheadline)
                    }
                }
                Button(tr("Entschuldigung ausgeben", "Create excuse note")) { showExcuse = true }
                if report != nil { Button(tr("Abwesenheit melden", "Report absence")) { showReport = true } }
                Picker(tr("Filter", "Filter"), selection: $filter) {
                    ForEach(Filter.allCases) { Text(label($0)).tag($0) }
                }.pickerStyle(.segmented)
                if shown.isEmpty {
                    Text(tr("Keine Einträge im Schuljahr.", "No entries this school year.")).foregroundStyle(.secondary)
                }
                ForEach(Array(shown.enumerated()), id: \.offset) { _, entry in
                    let due = entry.status == .open ? AbsenceStats.deadline(entry, defaultDays: excuseDays, calendar: calendar) : nil
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.start == entry.end ? formatted(entry.start) : formatted(entry.start) + " – " + formatted(entry.end)).font(.headline)
                        Text(statusText(entry.status) + (entry.reason.isEmpty ? "" : " · " + entry.reason)).font(.subheadline).foregroundStyle(.secondary)
                        if let due {
                            Text(tr(due < today ? "Frist überschritten" : "Frist", due < today ? "Deadline passed" : "Deadline") + ": " + formatted(due))
                                .font(.caption).foregroundStyle(due < today ? Color.red : Color.secondary)
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showReport) {
            if let report { AbsenceReportView(language: language, submit: report) }
        }
        .sheet(isPresented: $showExcuse) {
            ExcuseView(entries: entries.filter { year.contains($0.start) }, school: school, schoolName: schoolName,
                       username: username, language: language)
        }
    }
}
