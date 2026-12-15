import Foundation

/// Start-Tab der Flutter-App (`UserSettings.startTab`) auf die Reiter der nativen App abgebildet.
/// Reiter-Nummern wie in `SchoolView`: 5 Start, 0 Stundenplan, 1 Kurse, 2 WebUntis, 3 Planer, 4 Einstellungen.
enum StartTab {
    static let ids = ["/home", "/timetable", "/grades", "/absences", "/tasks", "/messages", "/filter"]
    static let fallback = "/home"
    /// Reihenfolge der Reiter in der Leiste.
    static let defaultOrder = [5, 0, 1, 2, 3, 4]

    static func tag(for id: String?) -> Int {
        switch id {
        case "/timetable", "/filter": return 0
        case "/absences", "/messages": return 2
        case "/grades", "/tasks": return 3
        default: return 5
        }
    }

    /// Der Start-Tab steht vorn, damit er auf dem iPhone nicht unter „Mehr“ landet (dort passen nur vier Reiter in die Leiste).
    static func order(first: Int) -> [Int] {
        defaultOrder.contains(first) ? [first] + defaultOrder.filter { $0 != first } : defaultOrder
    }

    static func title(_ id: String, _ language: String) -> String {
        let en = language == "en"
        switch id {
        case "/timetable": return en ? "Timetable" : "Stundenplan"
        case "/grades": return en ? "Grades" : "Noten"
        case "/absences": return en ? "Absences" : "Fehlzeiten"
        case "/tasks": return en ? "Planner" : "Planer"
        case "/messages": return en ? "Messages" : "Nachrichten"
        case "/filter": return en ? "Search & filter" : "Suche & Filter"
        default: return en ? "Home" : "Start"
        }
    }
}
