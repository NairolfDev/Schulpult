import SwiftUI

/// Ring-Anzeige „X / 32 h“ im Stil von `lib/features/absences/absence_gauge.dart`.
struct AbsenceRingGauge: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
    let openHours: Int
    let limit: Int
    let level: Int
    var size: CGFloat = 116

    private var ratio: Double {
        guard limit > 0 else { return 0 }
        return min(max(Double(openHours) / Double(limit), 0), 1)
    }

    private var strokeColor: Color {
        [Theme.success, Theme.special, Theme.substitution, Theme.cancelled][min(max(level, 0), 3)]
    }

    var body: some View {
        let lineWidth = size * 0.1
        let track = Theme.nested(dark: colorScheme == .dark, amoled: appearance.amoled)
        ZStack {
            Circle()
                .trim(from: 0, to: 0.75)
                .stroke(track, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(135))
            if ratio > 0 {
                Circle()
                    .trim(from: 0, to: 0.75 * ratio)
                    .stroke(
                        AngularGradient(
                            colors: [Theme.success, Theme.special, Theme.substitution, Theme.cancelled],
                            center: .center,
                            startAngle: .degrees(0),
                            endAngle: .degrees(270)
                        ),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(135))
            }
            VStack(spacing: 1) {
                Text("\(openHours)")
                    .font(.system(size: size * 0.28, weight: .heavy).monospacedDigit())
                    .foregroundStyle(level == 0 ? Theme.textPrimary : strokeColor)
                Text("/ \(limit) h")
                    .font(.system(size: size * 0.11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(openHours) / \(limit) h")
    }
}

/// Fehlzeiten fürs Schuljahr: Ring-Anzeige, Warnbanner, Grenze, Fristen, Filter und Kartenliste.
struct AbsenceYearView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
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

    private var dark: Bool { colorScheme == .dark }
    private var accent: Color { Theme.accent(key: appearance.accentKey, dark: dark) }
    private var onAccent: Color { Theme.onAccent(dark: dark, amoled: appearance.amoled) }
    private var surface: Color { Theme.surface(dark: dark, amoled: appearance.amoled) }
    private var border: Color { Theme.border(dark: dark, amoled: appearance.amoled) }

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

    private func statusColor(_ status: AbsenceEntry.Status) -> Color {
        switch status {
        case .excused: return Theme.success
        case .open: return Theme.substitution
        case .unknown: return Theme.textSecondary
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

    var body: some View {
        let totals = summary
        let level = WatchAbsence(hours: totals.openHours, limit: threshold).level
        VStack(alignment: .leading, spacing: 14) {
            // Ring-Übersichtskarte
            HStack(spacing: 18) {
                AbsenceRingGauge(openHours: totals.openHours, limit: threshold, level: level, size: 112)
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Unentschuldigt", "Unexcused")).font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                    Text("\(totals.openHours) / \(threshold) h").font(.title3.weight(.bold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
                    Divider().overlay(border)
                    statRow(tr("Entschuldigt", "Excused"), "\(totals.excusedHours) h", Theme.success)
                    if totals.unknownHours > 0 {
                        statRow(tr("Unbekannt", "Unknown"), "\(totals.unknownHours) h", Theme.textSecondary)
                    }
                    if let next = AbsenceStats.nextDeadline(entries, today: today, defaultDays: excuseDays, calendar: calendar) {
                        statRow(tr("Nächste Frist", "Next deadline"), formatted(next), next < today ? Theme.cancelled : Theme.roomChange)
                    }
                }
                Spacer(minLength: 0)
            }.frame(maxWidth: .infinity).schulpultCard(padding: 18)

            // Warnbanner bei >= 75 %
            if level >= 2 {
                let critical = level >= 3
                let color = critical ? Theme.cancelled : Theme.substitution
                HStack(spacing: 12) {
                    Image(systemName: critical ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                        .font(.title2).foregroundStyle(critical ? .white : color)
                    Text(critical
                         ? tr("Die Grenze von \(threshold) h ist erreicht.", "The limit of \(threshold) h has been reached.")
                         : tr("Nur noch \(max(threshold - totals.openHours, 0)) h bis zur Grenze.", "Only \(max(threshold - totals.openHours, 0)) h left until the limit."))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(critical ? .white : Theme.textPrimary)
                    Spacer()
                }
                .schulpultCard(padding: 14, fill: critical ? color : color.opacity(0.12))
                .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).stroke(color, lineWidth: critical ? 2 : 1))
            }

            // Aktionsknöpfe
            HStack(spacing: 10) {
                Button { Haptics.tap(); showExcuse = true } label: {
                    Label(tr("Entschuldigung", "Excuse note"), systemImage: "doc.text")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(onAccent)
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(accent))
                }.buttonStyle(.plain)
                if report != nil {
                    Button { Haptics.tap(); showReport = true } label: {
                        Label(tr("Melden", "Report"), systemImage: "plus.circle")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(surface))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(border, lineWidth: 1))
                    }.buttonStyle(.plain)
                }
            }

            // Filter-Pillen
            HStack(spacing: 8) {
                ForEach(Filter.allCases) { item in
                    Button { Haptics.tap(); filter = item } label: {
                        PillLabel(text: label(item), selected: filter == item)
                            .background(Capsule().fill(filter == item ? Color.clear : surface))
                            .overlay(Capsule().stroke(filter == item ? Color.clear : border, lineWidth: 1))
                    }.buttonStyle(.plain)
                }
                Spacer()
            }

            // Liste
            if shown.isEmpty {
                Text(tr("Keine Einträge im Schuljahr.", "No entries this school year."))
                    .foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity).schulpultCard()
            } else {
                VStack(spacing: 10) {
                    ForEach(Array(shown.enumerated()), id: \.offset) { _, entry in
                        let due = entry.status == .open ? AbsenceStats.deadline(entry, defaultDays: excuseDays, calendar: calendar) : nil
                        let color = statusColor(entry.status)
                        HStack(alignment: .top, spacing: 12) {
                            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 4, height: 44)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(entry.start == entry.end ? formatted(entry.start) : formatted(entry.start) + " – " + formatted(entry.end))
                                        .font(.headline).foregroundStyle(Theme.textPrimary)
                                    Spacer()
                                    Text(statusText(entry.status))
                                        .font(.caption.weight(.bold)).foregroundStyle(color)
                                        .padding(.horizontal, 9).padding(.vertical, 3)
                                        .background(Capsule().fill(color.opacity(0.14)))
                                }
                                if !entry.reason.isEmpty {
                                    Text(entry.reason).font(.subheadline).foregroundStyle(Theme.textSecondary)
                                }
                                if let due {
                                    Text(tr(due < today ? "Frist überschritten" : "Frist", due < today ? "Deadline passed" : "Deadline") + ": " + formatted(due))
                                        .font(.caption.weight(.semibold)).foregroundStyle(due < today ? Theme.cancelled : Theme.textTertiary)
                                }
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard(padding: 14)
                    }
                }
            }

            // Einstellungen für Grenze & Frist
            VStack(spacing: 10) {
                Stepper(tr("Grenze", "Limit") + ": \(threshold) h", value: $threshold, in: 4...200, step: 2)
                Divider().overlay(border)
                Stepper(tr("Frist", "Deadline") + ": \(excuseDays) " + tr("Tage", "days"), value: $excuseDays, in: 1...60)
            }.font(.subheadline).foregroundStyle(Theme.textPrimary).schulpultCard()
        }
        .sheet(isPresented: $showReport) {
            if let report { AbsenceReportView(language: language, submit: report) }
        }
        .sheet(isPresented: $showExcuse) {
            ExcuseView(entries: entries.filter { year.contains($0.start) }, school: school, schoolName: schoolName,
                       username: username, language: language)
        }
    }

    private func statRow(_ label: String, _ value: String, _ color: Color) -> some View {
        HStack {
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 4)
            Text(value).font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(color)
        }
    }
}
