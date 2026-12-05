import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/excuse_pdf_service.dart';

/// Decompresses all FlateDecode streams in a generated PDF and extracts both
/// the raw decompressed stream operators and the reconstructed text tokens.
({String rawStreams, String plainText}) _inspectPdf(Uint8List pdfBytes) {
  final raw = latin1.decode(pdfBytes);
  final rawBuffer = StringBuffer();
  const streamMarker = 'stream\n';
  const endStreamMarker = '\nendstream';

  var searchFrom = 0;
  while (true) {
    final startIdx = raw.indexOf(streamMarker, searchFrom);
    if (startIdx == -1) break;
    final dataStart = startIdx + streamMarker.length;
    final endIdx = raw.indexOf(endStreamMarker, dataStart);
    if (endIdx == -1) break;
    searchFrom = endIdx + endStreamMarker.length;

    final compressed = pdfBytes.sublist(dataStart, endIdx);
    try {
      final inflated = zlib.decode(compressed);
      rawBuffer.writeln(latin1.decode(inflated, allowInvalid: true));
    } catch (_) {
      // Non-zlib stream (e.g. xref stream).
    }
  }

  final rawStreams = rawBuffer.toString();
  final tokenRegex = RegExp(r'\[\((.*?)\)\]TJ');
  final words = tokenRegex
      .allMatches(rawStreams)
      .map((m) => m.group(1)!.replaceAll(r'\(', '(').replaceAll(r'\)', ')'))
      .join(' ');

  return (rawStreams: rawStreams, plainText: words);
}

SchoolProfile _profile({
  String studentName = '',
  String username = 'mustmax',
  String classTeacher = '',
  bool selfAuthorized = false,
}) => SchoolProfile(
  id: 'p1',
  server: 'htbla-grieskirchen.webuntis.com',
  schoolLoginName: 'htbla-grieskirchen',
  username: username,
  schoolDisplayName: 'HTBLA Grieskirchen',
  schoolAddress: 'A-4710, Parzer Schulstr. 1',
  studentNameOverride: studentName,
  classTeacherOverride: classTeacher,
  isSelfAuthorized: selfAuthorized,
);

void main() {
  group('ExcusePdfService.buildExcusePdf', () {
    final sampleAbsences = [
      const UntisAbsence(
        id: 1,
        startDate: 20261124,
        endDate: 20261124,
        startTime: 800,
        endTime: 1030, // 2:30 -> 3 Schulstd
        reason: 'Krankheit',
        isExcused: false,
      ),
      const UntisAbsence(
        id: 2,
        startDate: 20261124,
        endDate: 20261124,
        startTime: 1050,
        endTime: 1230, // 1:40 -> 2 Schulstd (same day total: 4:10, 5 Schulstd)
        reason: 'Krankheit',
        isExcused: false,
      ),
      const UntisAbsence(
        id: 3,
        startDate: 20261125,
        endDate: 20261125,
        startTime: 800,
        endTime: 850, // 0:50 -> 1 Schulstd
        text: 'Arzttermin',
        isExcused: true,
      ),
    ];

    test(
      'generates official HTBLA Grieskirchen PDF with day-by-day grouping',
      () async {
        final bytes = await ExcusePdfService.buildExcusePdf(
          profile: _profile(
            studentName: 'Max Mustermann',
            classTeacher: 'Prof. Mag. Gruber',
          ),
          className: '4AHIF',
          absences: sampleAbsences,
          issueDate: DateTime(2026, 11, 26, 14, 5),
        );

        expect(bytes.length, greaterThan(1000));
        expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');

        final pdf = _inspectPdf(bytes);
        expect(pdf.plainText, contains('HTBLA GRIESKIRCHEN'));
        expect(pdf.plainText, contains('A-4710, Parzer Schulstr. 1'));
        expect(pdf.plainText, contains('Schuljahr : 2026/2027'));
        expect(
          pdf.plainText,
          contains('Entschuldigung über das Fernbleiben vom Unterricht'),
        );
        expect(pdf.plainText, contains('Name: Max Mustermann'));
        expect(pdf.plainText, contains('Klasse: 4AHIF'));
        expect(pdf.plainText, contains('Klassenlehrkraft: Prof. Mag. Gruber'));
        expect(pdf.plainText, contains('24.11.2026 - 25.11.2026'));
        expect(pdf.plainText, contains('24.11.2026 5 4:10 Krankheit'));
        expect(pdf.plainText, contains('25.11.2026 1 0:50 Arzttermin'));
        expect(pdf.plainText, contains('Summe 6 5:00'));
        expect(pdf.plainText, contains('Unterschrift Erziehungsberechtigte/r'));
        expect(pdf.plainText, contains('mustmax'));
        expect(pdf.plainText, contains('26.11.2026 14:05'));
        expect(pdf.plainText, contains('Seite 1 von 1'));
      },
    );

    test('uses customReason and the self-authorized signature label', () async {
      final bytes = await ExcusePdfService.buildExcusePdf(
        profile: _profile(studentName: 'Anna Beispiel', selfAuthorized: true),
        className: '5BHIF',
        absences: sampleAbsences,
        customReason: 'Grippaler Infekt mit Bestaetigung',
        issueDate: DateTime(2026, 2, 10, 9, 30),
      );

      expect(bytes.length, greaterThan(1000));
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');

      final pdf = _inspectPdf(bytes);
      expect(pdf.plainText, contains('Schuljahr : 2025/2026'));
      expect(pdf.plainText, contains('Name: Anna Beispiel'));
      expect(pdf.plainText, contains('Grippaler Infekt mit Bestaetigung'));
      expect(pdf.plainText, isNot(contains('Krankheit')));
      expect(pdf.plainText, contains('Unterschrift (eigenberechtigt)'));
      // Only the 2 signature dashed lines (reasons are text, not dashed lines).
      expect('[3 3] 0 d'.allMatches(pdf.rawStreams).length, 2);
    });

    test(
      'renders dashed handwriting line when reason and customReason are empty',
      () async {
        final bytes = await ExcusePdfService.buildExcusePdf(
          profile: _profile(studentName: 'Lea OhneGrund'),
          className: '2AHIF',
          absences: const [
            UntisAbsence(
              id: 10,
              startDate: 20261124,
              endDate: 20261124,
              startTime: 800,
              endTime: 850,
            ),
          ],
          issueDate: DateTime(2026, 11, 26),
        );

        expect(bytes.length, greaterThan(1000));
        expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');

        final pdf = _inspectPdf(bytes);
        expect(pdf.plainText, contains('24.11.2026 1 0:50'));
        // 1 dashed line for empty reason + 2 dashed lines for signature fields.
        expect('[3 3] 0 d'.allMatches(pdf.rawStreams).length, 3);
      },
    );

    test(
      'generates valid PDF for empty absence list with school year range',
      () async {
        final bytes = await ExcusePdfService.buildExcusePdf(
          profile: _profile(studentName: 'Lukas Leer'),
          className: '3CHIF',
          absences: const [],
          issueDate: DateTime(2026, 11, 26),
        );

        expect(bytes.length, greaterThan(1000));
        expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');

        final pdf = _inspectPdf(bytes);
        expect(pdf.plainText, contains('01.09.2026 - 15.07.2027'));
        expect(pdf.plainText, contains('0 0:00'));
        expect(pdf.plainText, contains('Summe 0 0:00'));
        // 1 dashed line for blank row reason + 2 dashed lines for signature fields.
        expect('[3 3] 0 d'.allMatches(pdf.rawStreams).length, 3);
      },
    );
  });
}
