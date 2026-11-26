import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/untis_models.dart';
import 'timetable_analyzer.dart';

class ExcusePdfService {
  const ExcusePdfService._();

  static final PdfColor _barColor = PdfColor.fromInt(0xFFCCCCCC);

  static Future<Uint8List> buildExcusePdf({
    required String studentName,
    required String className,
    required List<UntisAbsence> absences,
    required UserSettings settings,
    String? customReason,
    DateTime? issueDate,
    String? username,
  }) async {
    final effectiveDate = issueDate ?? DateTime.now();
    final schoolYearStart = effectiveDate.month >= 9
        ? effectiveDate.year
        : effectiveDate.year - 1;
    final schoolYearEnd = schoolYearStart + 1;

    final displayName = settings.studentFullName.trim().isNotEmpty
        ? settings.studentFullName.trim()
        : studentName.trim();
    final effectiveUsername =
        (username != null && username.trim().isNotEmpty)
            ? username.trim()
            : studentName.trim();
    final teacherName = settings.classTeacherName.trim();
    final trimmedCustomReason = customReason?.trim() ?? '';

    final groups = TimetableAnalyzer.groupAbsencesByDay(absences);
    final dateRangeText = groups.isNotEmpty
        ? '${_formatDate(groups.first.date)} - ${_formatDate(groups.last.date)}'
        : '14.09.$schoolYearStart - 11.07.$schoolYearEnd';

    final theme = pw.ThemeData.withFont(
      base: pw.Font.times(),
      bold: pw.Font.timesBold(),
      italic: pw.Font.timesItalic(),
    );

    final document = pw.Document(
      theme: theme,
      title: 'Entschuldigung über das Fernbleiben vom Unterricht',
      author: displayName,
      creator: 'Units - HTBLA Grieskirchen',
    );

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 32),
        footer: (context) => _buildFooter(
          username: effectiveUsername,
          date: effectiveDate,
          pageNumber: context.pageNumber,
          pagesCount: context.pagesCount,
        ),
        build: (context) => [
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  'HTBLA GRIESKIRCHEN',
                  style: const pw.TextStyle(fontSize: 9.5),
                ),
                pw.Text(
                  'A-4710, Parzer Schulstr. 1',
                  style: const pw.TextStyle(fontSize: 9.5),
                ),
                pw.Text(
                  'Schuljahr : $schoolYearStart/$schoolYearEnd',
                  style: const pw.TextStyle(fontSize: 9.5),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Center(
            child: pw.Text(
              'Entschuldigung über das Fernbleiben vom Unterricht',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                fontSize: 14.5,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          pw.SizedBox(height: 12),
          _shadedBar(
            pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Text(
                    'Name: $displayName',
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                ),
                pw.Expanded(
                  child: pw.Text(
                    'Klasse: $className',
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 4),
          _shadedBar(
            pw.Text(
              'Klassenlehrkraft: $teacherName',
              style: const pw.TextStyle(fontSize: 10),
            ),
          ),
          pw.SizedBox(height: 4),
          _shadedBar(
            pw.Text(
              dateRangeText,
              style: const pw.TextStyle(fontSize: 10),
            ),
          ),
          pw.SizedBox(height: 14),
          _buildAbsenceTable(
            groups: groups,
            customReason: trimmedCustomReason,
          ),
          pw.SizedBox(height: 50),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              _signatureField(
                label: 'Datum',
                width: 130,
              ),
              _signatureField(
                label: 'Unterschrift (Erzber./Eigenber.)',
                width: 230,
              ),
            ],
          ),
        ],
      ),
    );

    return document.save();
  }

  static Future<void> printOrShareExcusePdf(
    Uint8List pdfBytes, {
    String filename = 'Entschuldigung_HTBLA_Grieskirchen.pdf',
  }) async {
    await Printing.layoutPdf(
      onLayout: (_) async => pdfBytes,
      name: filename,
    );
  }

  static pw.Widget _shadedBar(pw.Widget child) {
    return pw.Container(
      width: double.infinity,
      color: _barColor,
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      child: child,
    );
  }

  static pw.Widget _buildAbsenceTable({
    required List<DailyAbsenceGroup> groups,
    required String customReason,
  }) {
    final totalSchoolHours =
        groups.fold<int>(0, (sum, group) => sum + group.schoolHours);
    final totalMinutes =
        groups.fold<int>(0, (sum, group) => sum + group.totalMinutes);
    final totalFormattedDuration =
        '${totalMinutes ~/ 60}:${(totalMinutes % 60).toString().padLeft(2, '0')}';

    final rows = <pw.TableRow>[
      pw.TableRow(
        children: [
          _tableCell('Datum', bold: true),
          _tableCell('Schulstd.', bold: true, align: pw.TextAlign.right),
          _tableCell('Fehlstd.', bold: true, align: pw.TextAlign.right),
          _tableCell('Abwesenheitsgrund', bold: true, leftPadding: 14),
        ],
      ),
    ];

    if (groups.isEmpty) {
      rows.add(
        pw.TableRow(
          children: [
            _tableCell(''),
            _tableCell('0', align: pw.TextAlign.right),
            _tableCell('0:00', align: pw.TextAlign.right),
            _reasonCell(customReason),
          ],
        ),
      );
    } else {
      for (final group in groups) {
        final reason = customReason.isNotEmpty
            ? customReason
            : group.combinedReason;
        rows.add(
          pw.TableRow(
            children: [
              _tableCell(_formatDate(group.date)),
              _tableCell('${group.schoolHours}', align: pw.TextAlign.right),
              _tableCell(group.formattedDuration, align: pw.TextAlign.right),
              _reasonCell(reason),
            ],
          ),
        );
      }
    }

    rows.add(
      pw.TableRow(
        children: [
          _tableCell('Summe', bold: true),
          _tableCell(
            '$totalSchoolHours',
            bold: true,
            align: pw.TextAlign.right,
          ),
          _tableCell(
            totalFormattedDuration,
            bold: true,
            align: pw.TextAlign.right,
          ),
          _tableCell('', bold: true, leftPadding: 14),
        ],
      ),
    );

    return pw.Table(
      columnWidths: const {
        0: pw.FlexColumnWidth(1.6),
        1: pw.FlexColumnWidth(1.4),
        2: pw.FlexColumnWidth(1.5),
        3: pw.FlexColumnWidth(3.8),
      },
      children: rows,
    );
  }

  static pw.Widget _tableCell(
    String text, {
    bool bold = false,
    pw.TextAlign align = pw.TextAlign.left,
    double leftPadding = 4,
  }) {
    return pw.Padding(
      padding: pw.EdgeInsets.fromLTRB(leftPadding, 3.5, 4, 3.5),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: 10,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  static pw.Widget _reasonCell(String reason) {
    if (reason.isNotEmpty) {
      return _tableCell(reason, leftPadding: 14);
    }
    return pw.Padding(
      padding: const pw.EdgeInsets.fromLTRB(14, 12, 4, 3.5),
      child: _dashedLine(),
    );
  }

  static pw.Widget _signatureField({
    required String label,
    required double width,
  }) {
    return pw.SizedBox(
      width: width,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          _dashedLine(width: width),
          pw.SizedBox(height: 4),
          pw.Text(
            label,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _dashedLine({double? width}) {
    return pw.Container(
      width: width,
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(
            color: PdfColors.black,
            width: 0.7,
            style: pw.BorderStyle.dashed,
          ),
        ),
      ),
    );
  }

  static pw.Widget _buildFooter({
    required String username,
    required DateTime date,
    required int pageNumber,
    required int pagesCount,
  }) {
    final timestamp = '${_formatDate(date)}   ${_formatTime(date)}';
    return pw.Container(
      padding: const pw.EdgeInsets.only(top: 5),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: PdfColors.black, width: 0.6),
        ),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(username, style: const pw.TextStyle(fontSize: 8.5)),
                pw.Text('Units', style: const pw.TextStyle(fontSize: 8.5)),
              ],
            ),
          ),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text(timestamp, style: const pw.TextStyle(fontSize: 8.5)),
                pw.Text(
                  'HTBLA Grieskirchen',
                  style: const pw.TextStyle(fontSize: 8.5),
                ),
              ],
            ),
          ),
          pw.Expanded(
            child: pw.Align(
              alignment: pw.Alignment.topRight,
              child: pw.Text(
                'Seite $pageNumber von $pagesCount',
                style: const pw.TextStyle(fontSize: 8.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day.$month.${date.year}';
  }

  static String _formatTime(DateTime date) {
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}
