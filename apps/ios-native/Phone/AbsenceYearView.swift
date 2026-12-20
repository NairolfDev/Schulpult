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

    private func statusHeadline(_ level: Int, openHours: Int) -> String {
        if openHours == 0 { return tr("Alles im grünen Bereich", "All good") }
        switch level {
        case 3: return tr("Grenze erreicht", "Limit reached")
        case 2: return tr("Fast an der Grenze", "Close to the limit")
        default: return tr("Unentschuldigt", "Unexcused")
        }
    }

    private func guidanceText(_ level: Int, openHours: Int) -> String {
        if openHours == 0 {
            return tr("Aktuell sind keine offenen Fehlstunden vorhanden.", "You currently have no unexcused hours.")
        }
        switch level {
        case 3:
            return tr("Die Grenze von \(threshold) h ist erreicht. Bitte bald entschuldigen.", "The limit of \(threshold) h is reached. Submit excuses soon.")
        case 2:
            return tr("Nur noch \(max(threshold - openHours, 0)) h bis zur Grenze. Bald entschuldigen.", "Only \(max(threshold - openHours, 0)) h left until the limit. Excuse soon.")
        default:
            return tr("Behalte das im Auge und entschuldige bald.", "Keep an eye on it and submit excuses soon.")
        }
    }

    private func shortDayParts(_ value: Int) -> (day: String, month: String) {
        let day = "\(value % 100)"
        let monthsDe = ["Jan", "Feb", "Mär", "Apr", "Mai", "Jun", "Jul", "Aug", "Sep", "Okt", "Nov", "Dez"]
        let monthsEn = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let idx = value / 100 % 100 - 1
        let list = language == "en" ? monthsEn : monthsDe
        let month = list.indices.contains(idx) ? list[idx] : ""
        return (day, month)
    }

    var body: some View {
        let totals = summary
        let level = WatchAbsence(hours: totals.openHours, limit: threshold).level
        let primaryActionColor = level >= 3 ? Theme.cancelled : (level >= 2 ? Theme.substitution : accent)
        VStack(alignment: .leading, spacing: 14) {
            // Zentrierte 270°-Ring-Übersichtskarte (wie de-5-absences.png)
            VStack(spacing: 14) {
                AbsenceRingGauge(openHours: totals.openHours, limit: threshold, level: level, size: 168)
                    .padding(.top, 4)
                VStack(spacing: 5) {
                    Text(statusHeadline(level, openHours: totals.openHours))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .multilineTextAlignment(.center)
                    Text(guidanceText(level, openHours: totals.openHours))
                        .font(.subheadline)
                        .foregroundStyle(level >= 2 ? primaryActionColor : Theme.textSecondary)
                        .fontWeight(level >= 2 ? .semibold : .regular)
                        .multilineTextAlignment(.center)
                }
                HStack(spacing: 0) {
                    statColumn("\(totals.openHours)", tr("Unentschuldigt", "Unexcused"))
                    statColumn("\(totals.excusedHours)", tr("Entschuldigt", "Excused"))
                    statColumn("\(totals.openEntries)", tr("Offen", "Open"))
                }
                .padding(.top, 2)
                if let next = AbsenceStats.nextDeadline(entries, today: today, defaultDays: excuseDays, calendar: calendar) {
                    Label(tr("Nächste Frist: ", "Next deadline: ") + formatted(next), systemImage: "clock")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(next < today ? Theme.cancelled : Theme.roomChange)
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Capsule().fill((next < today ? Theme.cancelled : Theme.roomChange).opacity(0.14)))
                }
                Button { Haptics.tap(); showExcuse = true } label: {
                    Label(tr("Jetzt entschuldigen", "Excuse now"), systemImage: "printer")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(onAccent)
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(Capsule().fill(primaryActionColor))
                }.buttonStyle(.plain)
                if report != nil {
                    Button { Haptics.tap(); showReport = true } label: {
                        Label(tr("Abwesenheit melden", "Report absence"), systemImage: "plus.circle")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                            .frame(maxWidth: .infinity).padding(.vertical, 11)
                            .background(Capsule().fill(surface))
                            .overlay(Capsule().stroke(border, lineWidth: 1))
                    }.buttonStyle(.plain)
                }
                Text(tr("Grenze und Frist änderst du in den Einstellungen.", "You can change the limit and deadline in Settings."))
                    .font(.caption).foregroundStyle(Theme.textTertiary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .schulpultCard(padding: 20)

            // Segmented Filter (Offen | Entschuldigt | Alle) wie de-5-absences.png
            HStack(spacing: 0) {
                ForEach(Array(Filter.allCases.enumerated()), id: \.element.id) { index, item in
                    let selected = filter == item
                    Button { Haptics.tap(); filter = item } label: {
                        Text(label(item))
                            .font(.subheadline.weight(selected ? .bold : .semibold))
                            .foregroundStyle(selected ? accent : Theme.textSecondary)
                            .frame(maxWidth: .infinity).padding(.vertical, 11)
                            .background(selected ? accent.opacity(dark ? 0.20 : 0.12) : Color.clear)
                    }.buttonStyle(.plain)
                    if index < Filter.allCases.count - 1 {
                        Rectangle().fill(border).frame(width: 1).padding(.vertical, 8)
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(surface))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(border, lineWidth: 1))

            // Liste
            if shown.isEmpty {
                Text(tr("Keine Einträge im Schuljahr.", "No entries this school year."))
                    .foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity).schulpultCard()
            } else {
                VStack(spacing: 10) {
                    ForEach(Array(shown.enumerated()), id: \.offset) { _, entry in
                        let due = entry.status == .open ? AbsenceStats.deadline(entry, defaultDays: excuseDays, calendar: calendar) : nil
                        let color = statusColor(entry.status)
                        let badge = shortDayParts(entry.start)
                        HStack(alignment: .center, spacing: 12) {
                            VStack(spacing: 0) {
                                Text(badge.day).font(.headline.weight(.bold).monospacedDigit()).foregroundStyle(color)
                                Text(badge.month).font(.caption2.weight(.semibold)).foregroundStyle(color.opacity(0.85))
                            }
                            .frame(width: 44, height: 44)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(color.opacity(0.14)))
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 8) {
                                    Text(entry.start == entry.end ? formatted(entry.start) : formatted(entry.start) + " – " + formatted(entry.end))
                                        .font(.headline).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                    Text(statusText(entry.status).lowercased())
                                        .font(.caption.weight(.bold)).foregroundStyle(color)
                                        .padding(.horizontal, 8).padding(.vertical, 2)
                                        .background(Capsule().fill(color.opacity(0.14)))
                                    Spacer(minLength: 0)
                                }
                                if !entry.reason.isEmpty {
                                    Text(entry.reason).font(.subheadline).foregroundStyle(Theme.textSecondary).lineLimit(2)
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
        }
        .sheet(isPresented: $showReport) {
            if let report { AbsenceReportView(language: language, submit: report) }
        }
        .sheet(isPresented: $showExcuse) {
            ExcuseView(entries: entries.filter { year.contains($0.start) }, school: school, schoolName: schoolName,
                       username: username, language: language)
        }
    }

    private func statColumn(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title2.weight(.bold).monospacedDigit()).foregroundStyle(Theme.textPrimary)
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
        }.frame(maxWidth: .infinity)
    }
}
