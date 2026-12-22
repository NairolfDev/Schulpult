import Foundation

/// Eine WebUntis-Abwesenheit. Datumswerte sind yyyymmdd, Zeiten Minuten nach Mitternacht.
struct AbsenceEntry: Codable, Equatable {
    enum Status: String, Codable { case excused, open, unknown }
    let start: Int
    let end: Int
    let from: Int
    let until: Int
    let status: Status
    let reason: String
    let deadline: Int?
}

/// Eine Stunde des WebUntis-Zeitrasters, in Minuten seit Mitternacht.
struct TimegridSlot: Codable, Equatable {
    let start: Int
    let end: Int
}

/// Schulfreier Zeitraum (yyyymmdd, beide Tage eingeschlossen).
struct SchoolHoliday: Codable, Equatable {
    let start: Int
    let end: Int
}

/// Zeitraster und Ferien der Schule. Leer bedeutet: Näherung mit 50-Minuten-Einheiten.
struct SchoolCalendar: Codable, Equatable {
    var grid: [TimegridSlot] = []
    var holidays: [SchoolHoliday] = []
    /// Schuljahr aus WebUntis; ohne Angabe gilt die weite Näherung 1.9. bis 15.7.
    var year: ClosedRange<Int>? = nil
    func schoolYear(containing today: Date, calendar: Calendar = .current) -> ClosedRange<Int> {
        year ?? AbsenceStats.schoolYear(containing: today, calendar: calendar)
    }
}

struct AbsenceSummary: Equatable {
    var excusedHours = 0
    var openHours = 0
    var unknownHours = 0
    var openEntries = 0
}

/// Fehlzeiten fürs Schuljahr, gleiche Regeln wie lib/core/services/absence_stats.dart.
enum AbsenceStats {
    enum ParseError: Error { case invalidResponse }

    static func date(_ value: Any?) -> Int? {
        let text: String
        if let value = value as? String { text = String(value.prefix(10)).replacingOccurrences(of: "-", with: "") }
        else if let value = value as? NSNumber { text = value.stringValue }
        else { return nil }
        return text.count == 8 && text.allSatisfy(\.isNumber) ? Int(text) : nil
    }

    private static func minutes(_ value: Int) -> Int {
        (0...2359).contains(value) && value % 100 < 60 ? value / 100 * 60 + value % 100 : 0
    }

    private static func status(_ value: Any?) -> AbsenceEntry.Status {
        switch value {
        case let flag as Bool: return flag ? .excused : .open
        case let text as String:
            switch text.lowercased() {
            case "true", "1": return .excused
            case "false", "0": return .open
            default: return .unknown
            }
        default: return .unknown
        }
    }

    static func entries(from data: Data) throws -> [AbsenceEntry] {
        let root = try JSONSerialization.jsonObject(with: data)
        let candidate = (root as? [String: Any])?["data"] ?? root
        let object = candidate as? [String: Any]
        guard let list = (candidate as? [[String: Any]])
                ?? ["absences", "items", "rows"].compactMap({ object?[$0] as? [[String: Any]] }).first
        else { throw ParseError.invalidResponse }
        func int(_ value: Any?) -> Int { (value as? NSNumber)?.intValue ?? Int(value as? String ?? "") ?? 0 }
        return list.compactMap { item -> AbsenceEntry? in
            guard let start = date(item["startDate"]) else { return nil }
            let end = date(item["endDate"]).flatMap { $0 >= start ? $0 : nil } ?? start
            var flag: Any? = item["isExcused"]
            if flag == nil || flag is NSNull { flag = item["excused"] }
            let endTime = int(item["endTime"])
            let reasonValue = item["reason"] ?? item["reasonName"]
            let reason = reasonValue as? String ?? (reasonValue as? [String: Any])?["name"] as? String ?? ""
            return AbsenceEntry(start: start, end: end, from: minutes(int(item["startTime"])),
                                until: endTime == 0 ? 1440 : minutes(endTime), status: status(flag),
                                reason: reason, deadline: date(item["deadline"]))
        }.sorted { $0.start > $1.start }
    }

    static func dayDate(_ number: Int, _ calendar: Calendar) -> Date? {
        guard let date = calendar.date(from: DateComponents(year: number / 10000, month: number / 100 % 100, day: number % 100)),
              self.number(date, calendar) == number else { return nil }
        return date
    }

    static func number(_ date: Date, _ calendar: Calendar) -> Int {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return (parts.year ?? 0) * 10000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
    }

    /// 1. September bis 15. Juli; ponytail: das echte Schuljahr aus WebUntis wird noch nicht gelesen.
    static func schoolYear(containing today: Date, calendar: Calendar = .current) -> ClosedRange<Int> {
        let parts = calendar.dateComponents([.year, .month], from: today)
        let year = (parts.year ?? 2000) - ((parts.month ?? 9) < 9 ? 1 : 0)
        return (year * 10000 + 901)...((year + 1) * 10000 + 715)
    }

    /// Unterrichtseinheiten einer Abwesenheit. Mit Zeitraster zählt eine Stunde, wenn mindestens die Hälfte versäumt wurde;
    /// Wochenenden und Ferien zählen nicht. Ohne Zeitraster zählen 50 Minuten zwischen 8 und 17 Uhr als eine Einheit (wie die Flutter-App).
    static func units(_ entry: AbsenceEntry, calendar: Calendar = .current, school: SchoolCalendar = SchoolCalendar()) -> Int {
        guard let first = dayDate(entry.start, calendar), let last = dayDate(entry.end, calendar) else { return 0 }
        var day = first
        var total = 0
        var guardCount = 0
        while day <= last, guardCount < 400 {
            guardCount += 1
            let weekday = calendar.component(.weekday, from: day)
            let number = self.number(day, calendar)
            if weekday != 1 && weekday != 7 && !school.holidays.contains(where: { $0.start <= number && number <= $0.end }) {
                let from = day == first ? entry.from : 0
                let until = day == last ? entry.until : 1440
                total += units(from: from, until: until, grid: school.grid)
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return total
    }

    private static func units(from: Int, until: Int, grid: [TimegridSlot]) -> Int {
        guard until > from else { return 0 }
        if grid.isEmpty {
            let overlap = min(until, 1020) - max(from, 480)
            return overlap > 0 ? max(1, Int((Double(overlap) / 50).rounded())) : 0
        }
        return grid.filter {
            let overlap = min(until, $0.end) - max(from, $0.start)
            return overlap > 0 && overlap * 2 >= $0.end - $0.start
        }.count
    }

    /// `getTimegridUnits`: Liste von Tagen mit `timeUnits` (oder direkt Stunden). Doppelte Stunden zählen einmal.
    static func timegrid(from result: Any?) -> [TimegridSlot] {
        var seen = Set<String>()
        var slots: [TimegridSlot] = []
        func add(_ unit: [String: Any]) {
            func time(_ key: String) -> Int? {
                let raw = (unit[key] as? NSNumber)?.intValue ?? Int(unit[key] as? String ?? "")
                return raw.flatMap { (0...2359).contains($0) && $0 % 100 < 60 ? $0 / 100 * 60 + $0 % 100 : nil }
            }
            guard let start = time("startTime"), let end = time("endTime"), end > start,
                  seen.insert("\(unit["name"] as? String ?? "")|\(start)|\(end)").inserted else { return }
            slots.append(TimegridSlot(start: start, end: end))
        }
        for entry in result as? [[String: Any]] ?? [] {
            if let units = entry["timeUnits"] as? [[String: Any]] { units.forEach(add) }
            else if entry["startTime"] != nil { add(entry) }
        }
        return slots.sorted { $0.start < $1.start }
    }

    /// `getHolidays`: Zeiträume mit `startDate` und `endDate` (yyyymmdd).
    static func holidays(from result: Any?) -> [SchoolHoliday] {
        (result as? [[String: Any]] ?? []).compactMap { item in
            guard let start = date(item["startDate"]), let end = date(item["endDate"]), end >= start else { return nil }
            return SchoolHoliday(start: start, end: end)
        }.sorted { $0.start < $1.start }
    }

    /// Schuljahr aus WebUntis (getCurrentSchoolyear); nil, wenn es fehlt oder unbrauchbar ist.
    static func schoolYear(from result: Any?) -> ClosedRange<Int>? {
        guard let object = result as? [String: Any], let start = date(object["startDate"]), let end = date(object["endDate"]), end >= start else { return nil }
        return start...end
    }

    static func summary(_ entries: [AbsenceEntry], year: ClosedRange<Int>, calendar: Calendar = .current, school: SchoolCalendar = SchoolCalendar()) -> AbsenceSummary {
        var result = AbsenceSummary()
        for entry in entries where year.contains(entry.start) {
            let count = units(entry, calendar: calendar, school: school)
            switch entry.status {
            case .excused: result.excusedHours += count
            case .open: result.openHours += count; result.openEntries += 1
            case .unknown: result.unknownHours += count
            }
        }
        return result
    }

    /// Frist aus WebUntis oder Ende der Abwesenheit plus Standardtage (yyyymmdd).
    static func deadline(_ entry: AbsenceEntry, defaultDays: Int, calendar: Calendar = .current) -> Int? {
        if let deadline = entry.deadline { return deadline }
        guard let end = dayDate(entry.end, calendar), let due = calendar.date(byAdding: .day, value: defaultDays, to: end) else { return nil }
        return number(due, calendar)
    }

    /// Früheste Frist unter den offenen Einträgen, die noch nicht verstrichen ist (yyyymmdd).
    static func nextDeadline(_ entries: [AbsenceEntry], today: Int, defaultDays: Int, calendar: Calendar = .current) -> Int? {
        entries.filter { $0.status == .open }.compactMap { deadline($0, defaultDays: defaultDays, calendar: calendar) }
            .filter { $0 >= today }.min()
    }
}
