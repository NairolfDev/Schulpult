import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/untis_models.dart';

class ExcusePdfService {
  const ExcusePdfService._();

  static Future<Uint8List> buildExcusePdf({
    required String studentName,
    required String className,
    required List<UntisAbsence> absences,
    required UserSettings settings,
    String? customReason,
    DateTime? issueDate,
  }) async {
    final effectiveDate = issueDate ?? DateTime.now();
    final formattedIssueDate = _formatDate(effectiveDate);
    final teacherName = settings.classTeacherName.trim();
    final trimmedReason = customReason?.trim() ?? '';
    final signatureLabel = settings.isSelfAuthorized
        ? 'Unterschrift Eigenberechtigte/r'
        : 'Unterschrift Erziehungsberechtigte/r';

    final document = pw.Document(
      title: 'Entschuldigung / Abwesenheitsbestätigung',
      author: studentName,
      creator: 'Units - HTBLA Grieskirchen',
    );

    final primaryColor = PdfColor.fromInt(0xFF1F3A5F);
    final borderColor = PdfColor.fromInt(0xFFCBD5E1);
    final headerBg = PdfColor.fromInt(0xFFF1F5F9);
    final mutedText = PdfColor.fromInt(0xFF475569);

    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 42, vertical: 44),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'HTBLA Grieskirchen',
                        style: pw.TextStyle(
                          fontSize: 18,
                          fontWeight: pw.FontWeight.bold,
                          color: primaryColor,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Höhere Technische Bundeslehranstalt',
                        style: pw.TextStyle(
                          fontSize: 10,
                          color: mutedText,
                        ),
                      ),
                    ],
                  ),
                  pw.Text(
                    'Datum: $formattedIssueDate',
                    style: pw.TextStyle(
                      fontSize: 10,
                      color: mutedText,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 10),
              pw.Divider(color: primaryColor, thickness: 1.5),
              pw.SizedBox(height: 18),
              pw.Text(
                'Entschuldigung / Abwesenheitsbestätigung',
                style: pw.TextStyle(
                  fontSize: 15,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.black,
                ),
              ),
              pw.SizedBox(height: 14),
              pw.Container(
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  color: headerBg,
                  border: pw.Border.all(color: borderColor),
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _metaRow('Schüler/in:', studentName),
                    pw.SizedBox(height: 4),
                    _metaRow('Klasse:', className),
                    if (teacherName.isNotEmpty) ...[
                      pw.SizedBox(height: 4),
                      _metaRow('Klassenvorstand:', teacherName),
                    ],
                  ],
                ),
              ),
              pw.SizedBox(height: 18),
              pw.Text(
                'Fehlzeiten',
                style: pw.TextStyle(
                  fontSize: 11.5,
                  fontWeight: pw.FontWeight.bold,
                  color: primaryColor,
                ),
              ),
              pw.SizedBox(height: 8),
              _buildAbsenceTable(
                absences: absences,
                borderColor: borderColor,
                headerBg: headerBg,
                mutedText: mutedText,
              ),
              if (trimmedReason.isNotEmpty) ...[
                pw.SizedBox(height: 16),
                pw.Text(
                  'Begründung',
                  style: pw.TextStyle(
                    fontSize: 11.5,
                    fontWeight: pw.FontWeight.bold,
                    color: primaryColor,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: borderColor),
                    borderRadius: pw.BorderRadius.circular(4),
                  ),
                  child: pw.Text(
                    trimmedReason,
                    style: const pw.TextStyle(fontSize: 10.5),
                  ),
                ),
              ],
              pw.SizedBox(height: 20),
              pw.Text(
                'Ich bitte um Kenntnisnahme und Entschuldigung der angeführten Abwesenheit(en).',
                style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 3),
              ),
              pw.Spacer(),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Grieskirchen, am $formattedIssueDate',
                        style: const pw.TextStyle(fontSize: 10.5),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'Ort, Datum',
                        style: pw.TextStyle(fontSize: 8.5, color: mutedText),
                      ),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Container(
                        width: 220,
                        decoration: const pw.BoxDecoration(
                          border: pw.Border(
                            bottom: pw.BorderSide(
                              color: PdfColors.black,
                              width: 0.8,
                            ),
                          ),
                        ),
                        child: pw.SizedBox(height: 28),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        signatureLabel,
                        style: pw.TextStyle(fontSize: 9, color: mutedText),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );

    return document.save();
  }

  static Future<void> printOrShareExcusePdf(
    Uint8List pdfBytes, {
    String filename = 'Entschuldigung_HTBLA_Grieskirchen.pdf',
  }) async {
    await Printing.sharePdf(
      bytes: pdfBytes,
      filename: filename,
    );
  }

  static pw.Widget _metaRow(String label, String value) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 115,
          child: pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
        pw.Expanded(
          child: pw.Text(
            value,
            style: const pw.TextStyle(fontSize: 10.5),
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildAbsenceTable({
    required List<UntisAbsence> absences,
    required PdfColor borderColor,
    required PdfColor headerBg,
    required PdfColor mutedText,
  }) {
    if (absences.isEmpty) {
      return pw.Table(
        border: pw.TableBorder.all(color: borderColor, width: 0.8),
        children: [
          pw.TableRow(
            decoration: pw.BoxDecoration(color: headerBg),
            children: [
              _cell('Abwesenheitszeitraum', bold: true),
            ],
          ),
          pw.TableRow(
            children: [
              pw.Padding(
                padding: const pw.EdgeInsets.all(10),
                child: pw.Text(
                  'Keine konkreten Fehlstunden angegeben.',
                  style: pw.TextStyle(
                    fontSize: 10,
                    color: mutedText,
                    fontStyle: pw.FontStyle.italic,
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return pw.Table(
      border: pw.TableBorder.all(color: borderColor, width: 0.8),
      columnWidths: const {
        0: pw.FlexColumnWidth(2.2),
        1: pw.FlexColumnWidth(2.0),
        2: pw.FlexColumnWidth(3.0),
        3: pw.FlexColumnWidth(1.6),
      },
      children: [
        pw.TableRow(
          decoration: pw.BoxDecoration(color: headerBg),
          children: [
            _cell('Datum', bold: true),
            _cell('Zeitraum', bold: true),
            _cell('Grund / Anmerkung', bold: true),
            _cell('Status', bold: true),
          ],
        ),
        for (final absence in absences)
          pw.TableRow(
            children: [
              _cell(_formatAbsenceDates(absence)),
              _cell(
                '${formatUntisTime(absence.startTime)} - ${formatUntisTime(absence.endTime)}',
              ),
              _cell(_absenceReasonText(absence)),
              _cell(_absenceStatusText(absence)),
            ],
          ),
      ],
    );
  }

  static pw.Widget _cell(String text, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 9.5,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  static String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day.$month.${date.year}';
  }

  static String _formatAbsenceDates(UntisAbsence absence) {
    final start = parseUntisDate(absence.startDate);
    final end = parseUntisDate(absence.endDate > 0 ? absence.endDate : absence.startDate);
    final startStr = _formatDate(start);
    final endStr = _formatDate(end);
    return startStr == endStr ? startStr : '$startStr - $endStr';
  }

  static String _absenceReasonText(UntisAbsence absence) {
    if (absence.reason.trim().isNotEmpty) {
      return absence.reason.trim();
    }
    if (absence.text.trim().isNotEmpty) {
      return absence.text.trim();
    }
    return '-';
  }

  static String _absenceStatusText(UntisAbsence absence) {
    if (absence.isExcused) {
      return 'Entschuldigt';
    }
    if (absence.excuseStatus.trim().isNotEmpty) {
      return absence.excuseStatus.trim();
    }
    return 'Offen';
  }
}
