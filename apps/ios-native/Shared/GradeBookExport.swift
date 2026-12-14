import Foundation

struct GradeTrendPoint: Identifiable, Equatable {
    let id: String
    let date: Date
    let grade: Double
    let subject: String
}

extension GradeBook {
    /// Entries with a result in date order (skipped entries excluded), like Flutter's grade trend.
    func trend() -> [GradeTrendPoint] {
        entries.compactMap { entry -> GradeTrendPoint? in
            guard entry.status != "skipped", let grade = result(entry) else { return nil }
            return GradeTrendPoint(id: entry.id, date: PlannerDates.date(entry.date) ?? .distantPast, grade: grade, subject: entry.subject)
        }.sorted { $0.date < $1.date }
    }

    /// CSV like Flutter's CsvExport.grades: ";"-separated, UTF-8 BOM, decimal comma in German.
    func csv(language: String, calendar: Calendar = .current) -> String {
        let english = language == "en"
        func cell(_ text: String) -> String {
            text.contains(where: { ";\"\n\r".contains($0) }) ? "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : text
        }
        func number(_ value: Double?) -> String {
            guard let value else { return "" }
            let text = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value)
            return english ? text : text.replacingOccurrences(of: ".", with: ",")
        }
        func day(_ string: String) -> String {
            guard let date = PlannerDates.date(string) else { return "" }
            let c = calendar.dateComponents([.year, .month, .day], from: date)
            return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        }
        let header = english ? "Date;Subject;Category;Title;Estimate;Result;Status" : "Datum;Fach;Kategorie;Titel;Einschätzung;Ergebnis;Status"
        let sorted = entries.sorted { (PlannerDates.date($0.date) ?? .distantPast) < (PlannerDates.date($1.date) ?? .distantPast) }
        let rows = sorted.map { entry -> String in
            let subject = entry.subjectLongName.isEmpty ? entry.subject : "\(entry.subjectLongName) (\(entry.subject))"
            let pending = result(entry) == nil ? (english ? "1 pending" : "1 offen") : ""
            return [day(entry.date), subject, entry.category.label(language), entry.title,
                    number(estimate(entry)), number(result(entry)), pending].map(cell).joined(separator: ";")
        }
        return "\u{FEFF}" + ([header] + rows).joined(separator: "\n") + "\n"
    }
}
