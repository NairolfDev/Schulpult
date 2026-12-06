import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/untis_models.dart';
import 'absence_stats.dart';
import 'timetable_analyzer.dart';

/// Builds the excuse note ("Entschuldigung") PDF. The document stays German:
/// it is handed in at an Austrian school.
class ExcusePdfService {
  const ExcusePdfService._();

  static final PdfColor _barColor = PdfColor.fromInt(0xFFCCCCCC);

  static Future<Uint8List> buildExcusePdf({
    required SchoolProfile profile,
    required String className,
    required List<UntisAbsence> absences,
    List<TimegridSlot> timegrid = const [],
    SchoolYear? schoolYear,
    String? customReason,
    DateTime? issueDate,
  }) async {
    final effectiveDate = issueDate ?? DateTime.now();
    final year = schoolYear != null && schoolYear.startDate > 0
        ? schoolYear
        : SchoolYear.fallbackFor(effectiveDate);
    final schoolYearStart = year.start.year;
    final schoolYearEnd = year.end.year;

    final displayName = profile.effectiveStudentName;
    final effectiveUsername = profile.username.trim().isNotEmpty
        ? profile.username.trim()
        : displayName;
    final teacherName = profile.effectiveClassTeacher;
    final schoolName = profile.schoolLabel.trim();
    final schoolAddress = profile.schoolAddress.trim();
    final signatureLabel = profile.isSelfAuthorized
        ? 'Unterschrift (eigenberechtigt)'
        : 'Unterschrift Erziehungsberechtigte/r';
    final trimmedCustomReason = customReason?.trim() ?? '';

    final groups = TimetableAnalyzer.groupAbsencesByDay(absences);
    // Same counting as the rest of the app (lesson units from the timegrid).
    int hoursOf(DailyAbsenceGroup group) => timegrid.isEmpty
        ? group.schoolHours
        : group.items.fold<int>(
            0, (sum, a) => sum + AbsenceStats.lessonUnits(a, timegrid));
    final dateRangeText = groups.isNotEmpty
        ? '${_formatDate(groups.first.date)} - ${_formatDate(groups.last.date)}'
        : '${_formatDate(year.start)} - ${_formatDate(year.end)}';

    final theme = pw.ThemeData.withFont(
      base: pw.Font.times(),
      bold: pw.Font.timesBold(),
      italic: pw.Font.timesItalic(),
    );

    final document = pw.Document(
      theme: theme,
      title: 'Entschuldigung über das Fernbleiben vom Unterricht',
      author: displayName,
      creator: schoolName.isNotEmpty ? 'Schulpult - $schoolName' : 'Schulpult',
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
          schoolName: schoolName,
        ),
        build: (context) => [
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                if (schoolName.isNotEmpty)
                  pw.Text(
                    schoolName.toUpperCase(),
                    style: const pw.TextStyle(fontSize: 9.5),
                  ),
                if (schoolAddress.isNotEmpty)
                  pw.Text(
                    schoolAddress,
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
            hoursOf: hoursOf,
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
                label: signatureLabel,
                width: 230,
              ),
            ],
          ),
        ],
      ),
    );

    return document.save();
  }

  /// `Entschuldigung_HTBLA_Grieskirchen_2026-12-04.pdf`
  static String fileNameFor(SchoolProfile profile, DateTime date) {
    final school = profile.schoolLabel
        .replaceAll(RegExp(r'[^A-Za-z0-9ÄÖÜäöüß]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final day =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    return school.isEmpty ? 'Entschuldigung_$day.pdf' : 'Entschuldigung_${school}_$day.pdf';
  }

  static Future<void> printOrShareExcusePdf(
    Uint8List pdfBytes, {
    String filename = 'Entschuldigung.pdf',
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
    required int Function(DailyAbsenceGroup) hoursOf,
  }) {
    final totalSchoolHours =
        groups.fold<int>(0, (sum, group) => sum + hoursOf(group));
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
              _tableCell('${hoursOf(group)}', align: pw.TextAlign.right),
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
    required String schoolName,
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
                pw.Text('Schulpult', style: const pw.TextStyle(fontSize: 8.5)),
              ],
            ),
          ),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text(timestamp, style: const pw.TextStyle(fontSize: 8.5)),
                pw.Text(
                  schoolName,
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
