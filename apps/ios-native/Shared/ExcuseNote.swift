import Foundation

/// Inhalt der Entschuldigung über das Fernbleiben vom Unterricht (gleiche Gliederung wie lib/core/services/excuse_pdf_service.dart).
/// Das Dokument bleibt deutsch: Es wird an einer österreichischen Schule abgegeben.
struct ExcuseNote: Equatable {
    struct Row: Equatable {
        let date: Int
        let units: Int
        let minutes: Int
        let reason: String
    }

    let rows: [Row]
    var totalUnits: Int { rows.reduce(0) { $0 + $1.units } }
    var totalMinutes: Int { rows.reduce(0) { $0 + $1.minutes } }

    /// Je Schultag eine Zeile. Wochenenden und Ferien fehlen. Ein eigener Grund ersetzt die Gründe aus WebUntis.
    static func make(entries: [AbsenceEntry], calendar: Calendar = .current, school: SchoolCalendar = SchoolCalendar(), customReason: String = "") -> Self {
        struct Day { var units = 0; var minutes = 0; var reasons: [String] = [] }
        var days: [Int: Day] = [:]
        let custom = customReason.trimmingCharacters(in: .whitespacesAndNewlines)
        for entry in entries {
            guard let first = AbsenceStats.dayDate(entry.start, calendar), let last = AbsenceStats.dayDate(max(entry.end, entry.start), calendar) else { continue }
            var day = first
            var guardCount = 0
            while day <= last, guardCount < 400 {
                guardCount += 1
                let number = AbsenceStats.number(day, calendar)
                let from = number == entry.start ? entry.from : 0
                let until = number == max(entry.end, entry.start) ? entry.until : 1440
                let part = AbsenceEntry(start: number, end: number, from: from, until: until, status: entry.status, reason: entry.reason, deadline: nil)
                let units = AbsenceStats.units(part, calendar: calendar, school: school)
                if units > 0 {
                    var value = days[number] ?? Day()
                    value.units += units
                    value.minutes += missedMinutes(from: from, until: until, grid: school.grid)
                    let reason = entry.reason.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !reason.isEmpty, !value.reasons.contains(reason) { value.reasons.append(reason) }
                    days[number] = value
                }
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
        }
        return Self(rows: days.keys.sorted().map { number in
            let day = days[number] ?? Day()
            return Row(date: number, units: day.units, minutes: day.minutes, reason: custom.isEmpty ? day.reasons.joined(separator: ", ") : custom)
        })
    }

    /// Versäumte Minuten innerhalb der Unterrichtszeit (Zeitraster, sonst 8 bis 17 Uhr).
    private static func missedMinutes(from: Int, until: Int, grid: [TimegridSlot]) -> Int {
        let slots = grid.isEmpty ? [TimegridSlot(start: 480, end: 1020)] : grid
        return slots.reduce(0) { $0 + max(0, min(until, $1.end) - max(from, $1.start)) }
    }

    static func duration(_ minutes: Int) -> String { "\(minutes / 60):" + String(format: "%02d", minutes % 60) }

    static func date(_ number: Int) -> String { String(format: "%02d.%02d.%04d", number % 100, number / 100 % 100, number / 10000) }

    /// `Entschuldigung_HTBLA_Grieskirchen_2026-12-04.pdf`
    static func fileName(school: String, day: Int) -> String {
        let cleaned = school.unicodeScalars.map { scalar -> String in
            let ascii = (scalar.value >= 0x30 && scalar.value <= 0x39) || (scalar.value >= 0x41 && scalar.value <= 0x5A) || (scalar.value >= 0x61 && scalar.value <= 0x7A)
            return ascii || "ÄÖÜäöüß".unicodeScalars.contains(scalar) ? String(scalar) : "_"
        }.joined()
        var name = cleaned
        while name.contains("__") { name = name.replacingOccurrences(of: "__", with: "_") }
        name = name.trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        let stamp = String(format: "%04d-%02d-%02d", day / 10000, day / 100 % 100, day % 100)
        return name.isEmpty ? "Entschuldigung_\(stamp).pdf" : "Entschuldigung_\(name)_\(stamp).pdf"
    }
}
