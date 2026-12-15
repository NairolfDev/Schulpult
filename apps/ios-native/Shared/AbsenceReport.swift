import Foundation

/// Selbstgemeldete Abwesenheit (POST `classreg/absences/students`), Felder wie Flutter `WebUntisClient.reportAbsence`.
struct AbsenceReport: Equatable {
    enum Reason: String, CaseIterable, Identifiable {
        case illness, doctor, personal
        var id: String { rawValue }
        /// Text, der an WebUntis geht (wie Flutter `_Reason.pdfText`).
        var text: String {
            switch self {
            case .illness: return "Krankheit"
            case .doctor: return "Arzttermin"
            case .personal: return "Privater Grund"
            }
        }
        func label(_ language: String) -> String {
            switch self {
            case .illness: return language == "en" ? "Illness" : "Krankheit"
            case .doctor: return language == "en" ? "Doctor's appointment" : "Arzttermin"
            case .personal: return language == "en" ? "Personal reason" : "Privater Grund"
            }
        }
    }

    var start: Int          // yyyymmdd
    var end: Int
    var wholeDay = true
    var from = 800          // hhmm, nur wenn nicht ganztägig
    var until = 1200
    var reason = Reason.illness
    var note = ""

    /// Beginn vor Ende, gültige Daten und Uhrzeiten.
    var isValid: Bool {
        func valid(_ day: Int) -> Bool {
            let (y, m, d) = (day / 10000, day / 100 % 100, day % 100)
            return y >= 2000 && (1...12).contains(m) && (1...31).contains(d)
        }
        func time(_ value: Int) -> Bool { (0...23).contains(value / 100) && (0...59).contains(value % 100) }
        guard valid(start), valid(end), start <= end else { return false }
        return wholeDay || (time(from) && time(until) && (start < end || from < until))
    }

    func body(studentID: Int) throws -> Data {
        let fields: [String: Any] = [
            "studentId": studentID,
            "startDate": String(start),
            "endDate": String(end),
            "startTime": wholeDay ? 0 : from,
            "endTime": wholeDay ? 2359 : until,
            "reason": reason.text,
            "text": note.trimmingCharacters(in: .whitespacesAndNewlines),
        ]
        return try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])
    }
}
