import UIKit

/// Kopfdaten der Entschuldigung. Das Dokument bleibt deutsch (Abgabe an einer österreichischen Schule).
struct ExcuseHeader: Equatable {
    var student = ""
    var className = ""
    var teacher = ""
    var school = ""
    var selfAuthorized = false
    var schoolYear = ""
    var username = ""
}

/// Zeichnet die Entschuldigung als A4-PDF, gleiche Gliederung wie die Flutter-App.
enum ExcusePDF {
    private static let page = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
    private static let margin = (left: CGFloat(40), right: CGFloat(40), top: CGFloat(36), bottom: CGFloat(32))
    private static let footerHeight: CGFloat = 30

    private static func font(_ size: CGFloat, bold: Bool = false) -> UIFont {
        UIFont(name: bold ? "TimesNewRomanPS-BoldMT" : "TimesNewRomanPSMT", size: size) ?? .systemFont(ofSize: size, weight: bold ? .bold : .regular)
    }

    static func render(note: ExcuseNote, header: ExcuseHeader, issued: Date = Date(), calendar: Calendar = .current) -> Data {
        let pages = draw(note: note, header: header, issued: issued, calendar: calendar, totalPages: 0, into: nil)
        let meta = [kCGPDFContextTitle as String: "Entschuldigung über das Fernbleiben vom Unterricht",
                    kCGPDFContextCreator as String: header.school.isEmpty ? "Schulpult" : "Schulpult - \(header.school)"]
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = meta
        return UIGraphicsPDFRenderer(bounds: page, format: format).pdfData { context in
            _ = draw(note: note, header: header, issued: issued, calendar: calendar, totalPages: pages, into: context)
        }
    }

    /// Gibt die Seitenzahl zurück. Ohne `context` wird nur gezählt.
    private static func draw(note: ExcuseNote, header: ExcuseHeader, issued: Date, calendar: Calendar,
                             totalPages: Int, into context: UIGraphicsPDFRendererContext?) -> Int {
        let width = page.width - margin.left - margin.right
        let bottom = page.height - margin.bottom - footerHeight
        var pageNumber = 0
        var y = margin.top

        func text(_ value: String, _ size: CGFloat, bold: Bool = false, align: NSTextAlignment = .left) -> (NSAttributedString) {
            let style = NSMutableParagraphStyle()
            style.alignment = align
            return NSAttributedString(string: value, attributes: [.font: font(size, bold: bold), .paragraphStyle: style, .foregroundColor: UIColor.black])
        }
        func height(_ value: NSAttributedString, _ width: CGFloat) -> CGFloat {
            ceil(value.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin, context: nil).height)
        }
        func put(_ value: NSAttributedString, x: CGFloat, y: CGFloat, width: CGFloat) {
            if context != nil { value.draw(with: CGRect(x: x, y: y, width: width, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin, context: nil) }
        }
        func line(from: CGPoint, to: CGPoint, dashed: Bool = false, widthPoints: CGFloat = 0.7) {
            guard let cg = context?.cgContext else { return }
            cg.saveGState()
            cg.setStrokeColor(UIColor.black.cgColor)
            cg.setLineWidth(widthPoints)
            if dashed { cg.setLineDash(phase: 0, lengths: [3, 2]) }
            cg.move(to: from)
            cg.addLine(to: to)
            cg.strokePath()
            cg.restoreGState()
        }
        func bar(_ value: NSAttributedString) {
            let h = height(value, width - 12) + 6
            if let cg = context?.cgContext {
                cg.setFillColor(UIColor(white: 0.8, alpha: 1).cgColor)
                cg.fill(CGRect(x: margin.left, y: y, width: width, height: h))
            }
            put(value, x: margin.left + 6, y: y + 3, width: width - 12)
            y += h + 4
        }
        func footer() {
            let top = page.height - margin.bottom - footerHeight + 6
            line(from: CGPoint(x: margin.left, y: top), to: CGPoint(x: page.width - margin.right, y: top), widthPoints: 0.6)
            let third = width / 3
            let formatter = DateFormatter()
            formatter.calendar = calendar
            formatter.dateFormat = "dd.MM.yyyy   HH:mm"
            put(text(header.username + "\nSchulpult", 8.5), x: margin.left, y: top + 4, width: third)
            put(text(formatter.string(from: issued) + "\n" + header.school, 8.5, align: .center), x: margin.left + third, y: top + 4, width: third)
            put(text("Seite \(pageNumber) von \(max(totalPages, pageNumber))", 8.5, align: .right), x: margin.left + 2 * third, y: top + 4, width: third)
        }
        func newPage(first: Bool = false) {
            if !first { footer() }
            context?.beginPage()
            pageNumber += 1
            y = margin.top
        }

        newPage(first: true)
        for value in [header.school.uppercased(), header.schoolYear.isEmpty ? "" : "Schuljahr : \(header.schoolYear)"] where !value.isEmpty {
            let attributed = text(value, 9.5, align: .right)
            put(attributed, x: margin.left, y: y, width: width)
            y += height(attributed, width) + 1
        }
        y += 12
        let title = text("Entschuldigung über das Fernbleiben vom Unterricht", 14.5, bold: true, align: .center)
        put(title, x: margin.left, y: y, width: width)
        y += height(title, width) + 12
        bar(text("Name: \(header.student)      Klasse: \(header.className)", 10))
        bar(text("Klassenlehrkraft: \(header.teacher)", 10))
        let range = note.rows.isEmpty ? "" : ExcuseNote.date(note.rows[0].date) + " - " + ExcuseNote.date(note.rows[note.rows.count - 1].date)
        bar(text(range.isEmpty ? " " : range, 10))
        y += 10

        let columns: [CGFloat] = [1.6, 1.4, 1.5, 3.8].map { $0 / 8.3 * width }
        func row(_ cells: [String], bold: Bool = false) {
            let aligns: [NSTextAlignment] = [.left, .right, .right, .left]
            let pads: [CGFloat] = [4, 4, 4, 14]
            var x = margin.left
            let attributed = zip(cells, zip(aligns, pads)).map { text($0.0, 10, bold: bold, align: $0.1.0) }
            let h = max(zip(attributed, zip(columns, pads)).map { height($0.0, $0.1.0 - $0.1.1 - 4) }.max() ?? 0, 12) + 7
            if y + h > bottom { newPage() }
            for (index, value) in attributed.enumerated() {
                put(value, x: x + pads[index], y: y + 3.5, width: columns[index] - pads[index] - 4)
                x += columns[index]
            }
            y += h
        }
        row(["Datum", "Schulstd.", "Fehlstd.", "Abwesenheitsgrund"], bold: true)
        if note.rows.isEmpty { row(["", "0", "0:00", ""]) }
        for item in note.rows { row([ExcuseNote.date(item.date), String(item.units), ExcuseNote.duration(item.minutes), item.reason]) }
        row(["Summe", String(note.totalUnits), ExcuseNote.duration(note.totalMinutes), ""], bold: true)

        if y + 90 > bottom { newPage() }
        y += 50
        let label = header.selfAuthorized ? "Unterschrift (eigenberechtigt)" : "Unterschrift Erziehungsberechtigte/r"
        for (caption, fieldWidth, x) in [("Datum", CGFloat(130), margin.left), (label, CGFloat(230), page.width - margin.right - 230)] {
            line(from: CGPoint(x: x, y: y), to: CGPoint(x: x + fieldWidth, y: y), dashed: true)
            put(text(caption, 9.5, bold: true, align: .center), x: x, y: y + 4, width: fieldWidth)
        }
        footer()
        return pageNumber
    }
}
