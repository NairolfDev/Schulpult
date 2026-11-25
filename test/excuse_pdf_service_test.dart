import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/excuse_pdf_service.dart';

void main() {
  group('ExcusePdfService.buildExcusePdf', () {
    final sampleAbsences = [
      const UntisAbsence(
        id: 1,
        startDate: 20261124,
        endDate: 20261124,
        startTime: 800,
        endTime: 1330,
        reason: 'Krankheit',
        isExcused: false,
      ),
      const UntisAbsence(
        id: 2,
        startDate: 20261125,
        endDate: 20261125,
        startTime: 800,
        endTime: 940,
        text: 'Arzttermin',
        isExcused: true,
      ),
    ];

    test('generates valid PDF for populated absences in guardian mode',
        () async {
      final bytes = await ExcusePdfService.buildExcusePdf(
        studentName: 'Max Mustermann',
        className: '4AHIF',
        absences: sampleAbsences,
        settings: const UserSettings(
          classTeacherName: 'Prof. Mag. Gruber',
          isSelfAuthorized: false,
        ),
        customReason: 'Grippaler Infekt mit ärztlicher Bestätigung.',
        issueDate: DateTime(2026, 11, 26),
      );

      expect(bytes.length, greaterThan(1000));
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    });

    test('generates valid PDF for populated absences in self-authorized mode',
        () async {
      final bytes = await ExcusePdfService.buildExcusePdf(
        studentName: 'Anna Beispiel',
        className: '5BHIF',
        absences: sampleAbsences,
        settings: const UserSettings(
          isSelfAuthorized: true,
        ),
        issueDate: DateTime(2026, 11, 26),
      );

      expect(bytes.length, greaterThan(1000));
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    });

    test('generates valid PDF for empty absence list without throwing',
        () async {
      final bytes = await ExcusePdfService.buildExcusePdf(
        studentName: 'Lukas Leer',
        className: '3CHIF',
        absences: const [],
        settings: const UserSettings(
          isSelfAuthorized: false,
        ),
        issueDate: DateTime(2026, 11, 26),
      );

      expect(bytes.length, greaterThan(1000));
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    });
  });
}
