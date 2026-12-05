import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/theme/app_theme.dart';

void main() {
  group('Untis date and time helpers', () {
    test('parseUntisDate and formatUntisDate round-trip', () {
      final date = parseUntisDate(20261125);
      expect(date, DateTime(2026, 11, 25));
      expect(formatUntisDate(date), 20261125);

      final janOne = parseUntisDate(20260105);
      expect(janOne, DateTime(2026, 1, 5));
      expect(formatUntisDate(janOne), 20260105);
    });

    test('parseUntisTime converts HHMM to minutes since midnight', () {
      expect(parseUntisTime(850), 530);
      expect(parseUntisTime(0), 0);
      expect(parseUntisTime(1345), 825);
    });

    test('formatUntisTime pads hours and minutes', () {
      expect(formatUntisTime(850), '08:50');
      expect(formatUntisTime(5), '00:05');
      expect(formatUntisTime(1400), '14:00');
    });
  });

  group('UntisLesson.fromJson', () {
    test('parses normal lesson with wire keys', () {
      final lesson = UntisLesson.fromJson({
        'id': 101,
        'date': 20261125,
        'startTime': 800,
        'endTime': 845,
        'su': [
          {'id': 10, 'name': 'MAT', 'longname': 'Mathematik'},
        ],
        'te': [
          {'id': 20, 'name': 'MUE', 'longname': 'Müller'},
        ],
        'ro': [
          {'id': 30, 'name': 'A101', 'longname': 'Raum A101'},
        ],
        'kl': [
          {'id': 40, 'name': '10A', 'longname': 'Klasse 10A'},
        ],
        'lstype': 'ls',
        'info': 'Bring calculator',
      });

      expect(lesson.id, 101);
      expect(lesson.date, 20261125);
      expect(lesson.startTime, 800);
      expect(lesson.endTime, 845);
      expect(lesson.subjects.single.name, 'MAT');
      expect(lesson.subjects.single.longName, 'Mathematik');
      expect(lesson.teachers.single.name, 'MUE');
      expect(lesson.rooms.single.name, 'A101');
      expect(lesson.classes.single.name, '10A');
      expect(lesson.isCancelled, isFalse);
      expect(lesson.isIrregular, isFalse);
      expect(lesson.isExam, isFalse);
      expect(lesson.info, 'Bring calculator');
    });

    test('identifies cancelled lesson', () {
      final lesson = UntisLesson.fromJson({
        'id': 102,
        'date': 20261125,
        'startTime': 900,
        'endTime': 945,
        'code': 'cancelled',
        'substText': 'Entfällt',
      });

      expect(lesson.isCancelled, isTrue);
      expect(lesson.isIrregular, isFalse);
      expect(lesson.substText, 'Entfällt');
    });

    test('identifies irregular and exam lesson', () {
      final lesson = UntisLesson.fromJson({
        'id': 103,
        'date': 20261125,
        'startTime': 1000,
        'endTime': 1130,
        'code': 'irregular',
        'lstype': 'exam',
        'lessonText': 'Klausur',
      });

      expect(lesson.isCancelled, isFalse);
      expect(lesson.isIrregular, isTrue);
      expect(lesson.isExam, isTrue);
      expect(lesson.lessonText, 'Klausur');
    });

    test('handles missing optional arrays te/ro/su/kl', () {
      final lesson = UntisLesson.fromJson({
        'id': 104,
        'date': 20261125,
        'startTime': 1200,
        'endTime': 1245,
      });

      expect(lesson.subjects, isEmpty);
      expect(lesson.teachers, isEmpty);
      expect(lesson.rooms, isEmpty);
      expect(lesson.classes, isEmpty);
    });
  });

  group('UntisAbsence.fromJson', () {
    test('parses open absence with missing excuseStatus', () {
      final absence = UntisAbsence.fromJson({
        'id': 501,
        'startDate': 20261120,
        'endDate': 20261120,
        'startTime': 800,
        'endTime': 945,
        'reason': 'Krankheit',
        'text': 'Arzttermin',
        'isExcused': false,
      });

      expect(absence.id, 501);
      expect(absence.isExcused, isFalse);
      expect(absence.excuseStatus, '');
      expect(absence.reason, 'Krankheit');
      expect(absence.deadline, isNull);
    });

    test('parses excused absence with status map and deadline', () {
      final absence = UntisAbsence.fromJson({
        'id': 502,
        'startDate': 20261118,
        'endDate': 20261118,
        'startTime': 800,
        'endTime': 1300,
        'isExcused': true,
        'excuseStatus': {'name': 'entschuldigt'},
        'deadline': '2026-11-25T00:00:00.000',
      });

      expect(absence.id, 502);
      expect(absence.isExcused, isTrue);
      expect(absence.excuseStatus, 'entschuldigt');
      expect(absence.deadline, DateTime(2026, 11, 25));
    });
  });

  group('MasterData JSON round-trip', () {
    test('serializes and deserializes teachers, klassen, rooms, subjects, timegrid', () {
      const original = MasterData(
        teachers: [
          UntisEntity(id: 1, name: 'MUE', longName: 'Müller', type: 2),
        ],
        klassen: [
          UntisEntity(id: 2, name: '10A', longName: 'Klasse 10A', type: 1),
        ],
        rooms: [
          UntisEntity(id: 3, name: 'A101', longName: 'Raum A101', type: 4),
        ],
        subjects: [
          UntisEntity(id: 4, name: 'MAT', longName: 'Mathematik', type: 3),
        ],
        timegrid: [TimegridSlot(name: '1', startTime: 800, endTime: 845)],
      );

      final decoded = MasterData.fromJson(
        jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>,
      );

      expect(decoded.teachers.single.name, 'MUE');
      expect(decoded.teachers.single.longName, 'Müller');
      expect(decoded.klassen.single.name, '10A');
      expect(decoded.rooms.single.name, 'A101');
      expect(decoded.subjects.single.name, 'MAT');
      expect(decoded.timegrid.single.name, '1');
      expect(decoded.timegrid.single.startTime, 800);
      expect(decoded.timegrid.single.endTime, 845);
    });
  });

  group('UserSettings JSON round-trip', () {
    test('preserves defaults when empty JSON provided', () {
      final defaults = UserSettings.fromJson(const {});
      expect(defaults.themeMode, 'system');
      expect(defaults.excuseDeadlineDays, 7);
      expect(defaults.languageCode, 'system');
      expect(defaults.absenceThresholdHours, 32);
      expect(defaults.mergeDoubleLessons, isTrue);
      expect(defaults.dimPastLessons, isTrue);
      expect(defaults.defaultTimetableView, 'week');
      expect(defaults.backgroundSyncEnabled, isTrue);
      expect(defaults.syncIntervalMinutes, 30);
      expect(defaults.corsProxyUrl, '');
    });

    test('round-trips custom settings', () {
      const settings = UserSettings(
        themeMode: 'dark',
        excuseDeadlineDays: 10,
        languageCode: 'en',
        absenceThresholdHours: 40,
        mergeDoubleLessons: false,
        notifyRoomChanges: false,
        backgroundSyncEnabled: false,
        syncIntervalMinutes: 60,
        corsProxyUrl: 'https://proxy.example.com/',
      );

      final decoded = UserSettings.fromJson(
        jsonDecode(jsonEncode(settings.toJson())) as Map<String, dynamic>,
      );

      expect(decoded.themeMode, 'dark');
      expect(decoded.excuseDeadlineDays, 10);
      expect(decoded.languageCode, 'en');
      expect(decoded.absenceThresholdHours, 40);
      expect(decoded.mergeDoubleLessons, isFalse);
      expect(decoded.notifyRoomChanges, isFalse);
      expect(decoded.backgroundSyncEnabled, isFalse);
      expect(decoded.syncIntervalMinutes, 60);
      expect(decoded.corsProxyUrl, 'https://proxy.example.com/');
    });
  });

  group('Additional models round-trip', () {
    test(
      'UntisSession, SavedCredentials, Exam, Homework, ClassRegEvent, Message',
      () {
        const session = UntisSession(
          server: 'mese.webuntis.com',
          school: 'demo',
          username: 'alice',
          sessionId: 'sid-1',
          personId: 42,
          personType: 5,
          klasseId: 7,
          jwtToken: 'jwt-123',
          cookies: {'JSESSIONID': 'abc'},
        );
        final s2 = UntisSession.fromJson(session.toJson());
        expect(s2.server, 'mese.webuntis.com');
        expect(s2.cookies['JSESSIONID'], 'abc');
        expect(s2.jwtToken, 'jwt-123');

        const creds = SavedCredentials(
          server: 'mese.webuntis.com',
          school: 'demo',
          username: 'alice',
          password: 'secret',
        );
        expect(SavedCredentials.fromJson(creds.toJson()).password, 'secret');

        final exam = UntisExam.fromJson({
          'id': 9,
          'name': 'Mathe LK',
          'examType': 'Klausur',
          'examDate': 20261201,
          'startTime': 900,
          'endTime': 1030,
          'subject': {'name': 'MAT'},
          'teachers': [
            {'name': 'MUE'},
          ],
          'rooms': ['B202'],
          'text': 'Analysis',
        });
        expect(exam.date, 20261201);
        expect(exam.subject, 'MAT');
        expect(exam.teachers, ['MUE']);
        expect(exam.rooms, ['B202']);

        final hw = UntisHomework.fromJson({
          'id': 11,
          'date': 20261125,
          'dueDate': 20261127,
          'subject': 'ENG',
          'text': 'Essay',
          'completed': true,
        });
        expect(UntisHomework.fromJson(hw.toJson()).completed, isTrue);

        final event = UntisClassRegEvent.fromJson({
          'id': 12,
          'date': 20261125,
          'subject': 'PHY',
          'category': {'name': 'Lob'},
          'text': 'Great lab work',
        });
        expect(event.category, 'Lob');

        final msg = UntisMessage.fromJson({
          'id': 13,
          'subject': 'Exkursion',
          'sender': {'displayName': 'Sekretariat'},
          'sentDateTime': '2026-11-25T08:00:00.000Z',
          'contentPreview': 'Bitte mitbringen',
          'isRead': false,
        });
        expect(msg.sender, 'Sekretariat');
        expect(msg.body, 'Bitte mitbringen');
        expect(msg.sentDateTime?.toUtc().year, 2026);
      },
    );
  });

  group('AppTheme and AppColors', () {
    test('provides exact light and dark tokens and tabular figures helper', () {
      final lightColors = AppTheme.light.extension<AppColors>()!;
      final darkColors = AppTheme.dark.extension<AppColors>()!;

      expect(lightColors.canvas, const Color(0xFFF5F6FA));
      expect(lightColors.accent, const Color(0xFF4F46E5));
      expect(darkColors.canvas, const Color(0xFF0B0D14));
      expect(darkColors.accent, const Color(0xFF818CF8));

      // Selectable accent colors.
      final teal = AppTheme.build(
        Brightness.light,
        accent: 'teal',
      ).extension<AppColors>()!;
      expect(teal.accent, const Color(0xFF0D9488));

      final lerped = lightColors.lerp(darkColors, 0.0);
      expect(lerped.canvas, lightColors.canvas);

      final copied = lightColors.copyWith(accent: const Color(0xFF000000));
      expect(copied.accent, const Color(0xFF000000));

      final style = tabularStyle(const TextStyle(fontSize: 14));
      expect(style.fontFeatures, contains(const FontFeature.tabularFigures()));
    });
  });
}
