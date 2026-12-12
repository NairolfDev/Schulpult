import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/absence_stats.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/core/services/widget_sync_service.dart';
import 'package:units/features/timetable/lesson_style.dart';
import 'package:units/features/timetable/week_grid.dart';
import 'package:units/state/app_controller.dart';
import 'package:units_watch_payload/units_watch_payload.dart';
import 'package:watch_connectivity/watch_connectivity.dart';

/// Everything the watch payload is built from (pure input, for tests).
class WatchInput {
  const WatchInput({
    required this.now,
    required this.lessons,
    required this.absences,
    required this.settings,
    this.language = 'en',
    this.profile = '',
    this.exams = const [],
    this.webUntisColors,
    this.deadline,
  });

  final DateTime now;

  /// Cached lessons of this and the next week (raw, unmerged).
  final List<UntisLesson> lessons;
  final AbsenceSummary absences;
  final UserSettings settings;
  final String language;
  final String profile;
  final List<UntisExam> exams;
  final Map<String, String>? webUntisColors;

  /// Next open Eduvidual assignment with a deadline.
  final EduvidualAssignment? deadline;
}

/// Sends a compact timetable to a paired Wear OS watch or Apple Watch.
///
/// The format lives in `packages/units_watch_payload` (shared with the Wear OS
/// app and mirrored in the watchOS app).
class WatchSyncService {
  const WatchSyncService._();

  /// School days sent to the watch (today included).
  static const maxDays = 5;

  static bool get isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static String? _lastSent;

  static const _channel = MethodChannel('schulpult/watch');

  /// Connected Wear OS watches without the watch app (Android; else 0).
  static Future<int> missingWatchApps() => _watch('missing');

  /// Opens the watch app's Play Store page on those watches; how many.
  static Future<int> installOnWatch() => _watch('install');

  static Future<int> _watch(String method) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return 0;
    try {
      return await _channel.invokeMethod<int>(method) ?? 0;
    } on MissingPluginException {
      return 0;
    } on PlatformException {
      return 0;
    }
  }

  /// Builds the payload from the active profile and sends it, if a watch is
  /// paired and the user has not switched watch sync off.
  static Future<void> syncFromController(AppController controller) async {
    if (!isSupportedPlatform || !controller.settings.syncToWatch) return;
    final profile = controller.activeProfile;
    if (profile == null) return;
    final now = controller.now;
    final monday = AppController.currentSchoolWeek(now);
    final thisWeekMonday = AppController.mondayOf(now);
    final lessons = <UntisLesson>[
      ...controller.lessonsForWeek(thisWeekMonday),
      if (monday != thisWeekMonday) ...controller.lessonsForWeek(monday),
      ...controller.lessonsForWeek(monday.add(const Duration(days: 7))),
    ];
    final l10n = WidgetSyncService.localizationsFor(controller.settings);
    final payload = buildPayload(
      WatchInput(
        now: now,
        lessons: lessons,
        absences: controller.absenceSummary,
        settings: controller.settings,
        language: l10n.localeName.startsWith('de') ? 'de' : 'en',
        profile: [
          profile.schoolDisplayName,
          profile.className,
        ].where((s) => s.trim().isNotEmpty).join(' · '),
        exams: controller.exams,
        webUntisColors: controller.webUntisSubjectColors,
        deadline: controller.eduvidual.open.firstOrNull,
      ),
    );
    await send(payload);
  }

  /// Hands [payload] to the platform; quiet when no watch is paired.
  static Future<void> send(WatchPayload payload) async {
    if (!isSupportedPlatform) return;
    final encoded = payload.encode();
    // The timestamp changes every time; compare without it.
    final fingerprint = encoded.replaceFirst(RegExp(r'"at":"[^"]*",'), '');
    if (fingerprint == _lastSent) return;
    try {
      final watch = WatchConnectivity();
      if (!await watch.isSupported || !await watch.isPaired) return;
      await watch.updateApplicationContext(payload.toContext());
      _lastSent = fingerprint;
    } catch (e) {
      // No Play services / Wearable API, no WatchConnectivity session, …
      debugPrint('Watch sync skipped: $e');
    }
  }

  /// Pure: the payload for [input]. Exposed for tests.
  static WatchPayload buildPayload(WatchInput input) {
    final now = input.now;
    final todayInt = formatUntisDate(now);
    final byDay = <int, List<UntisLesson>>{};
    final seen = <String>{};
    for (final lesson in input.lessons) {
      if (lesson.date < todayInt) continue;
      // The same week may be passed twice (weekend: this and next week).
      if (!seen.add('${lesson.id}|${lesson.date}|${lesson.startTime}')) {
        continue;
      }
      byDay.putIfAbsent(lesson.date, () => []).add(lesson);
    }
    final examKeys = {
      for (final e in input.exams)
        TimetableDisplayOptions.keyOf(e.date, e.subject.toUpperCase()),
    };

    final days = <WatchDay>[];
    for (final date in byDay.keys.toList()..sort()) {
      if (days.length >= maxDays) break;
      var lessons = byDay[date]!;
      lessons = input.settings.mergeDoubleLessons
          ? TimetableAnalyzer.mergeConsecutiveLessons(lessons)
          : (List.of(lessons)
              ..sort((a, b) => a.startTime.compareTo(b.startTime)));
      final unique = <UntisLesson>[];
      final slots = <String>{};
      for (final lesson in lessons) {
        // Parallel group lessons with the same subject collapse into one row.
        if (slots.add(
          '${lesson.startTime}|${lesson.subjectKey}|${lesson.isCancelled}',
        )) {
          unique.add(lesson);
        }
      }
      days.add(
        WatchDay(
          date: parseUntisDate(date),
          lessons: [
            for (final l in unique) _lesson(l, examKeys, input.webUntisColors),
          ],
        ),
      );
    }

    final upcomingExams =
        [
          for (final e in input.exams)
            if (e.date >= todayInt) e,
        ]..sort((a, b) {
          final d = a.date.compareTo(b.date);
          return d != 0 ? d : a.startTime.compareTo(b.startTime);
        });
    final exam = upcomingExams.isEmpty ? null : upcomingExams.first;

    return WatchPayload(
      generatedAt: now,
      language: input.language,
      profile: input.profile,
      days: days,
      absence: WatchAbsence(
        hours: input.absences.unexcusedHours,
        limit: input.absences.threshold,
      ),
      nextExam: exam == null
          ? null
          : WatchExam(
              date: parseUntisDate(exam.date),
              subject: exam.subject,
              title: exam.name.isNotEmpty ? exam.name : exam.examType,
            ),
      nextDeadline: switch (input.deadline) {
        EduvidualAssignment(:final due?, :final courseName, :final name) =>
          WatchExam(date: due, subject: courseName, title: name),
        _ => null,
      },
    );
  }

  static WatchLesson _lesson(
    UntisLesson lesson,
    Set<String> examKeys,
    Map<String, String>? webUntisColors,
  ) {
    final kind = lessonKindOf(lesson);
    final state = switch (kind) {
      LessonKind.cancelled => WatchLessonState.cancelled,
      _
          when kind == LessonKind.exam ||
              examKeys.contains(
                TimetableDisplayOptions.keyOf(lesson.date, lesson.subjectKey),
              ) =>
        WatchLessonState.exam,
      LessonKind.substitution ||
      LessonKind.roomChange => WatchLessonState.changed,
      LessonKind.additional || LessonKind.special => WatchLessonState.extra,
      _ => WatchLessonState.normal,
    };
    String names(List<UntisEntity> list) =>
        list.map((e) => e.displayName).where((s) => s.isNotEmpty).join(', ');
    final subjectLong = lesson.subjects
        .map((s) => s.longName)
        .where((s) => s.isNotEmpty)
        .join('/');
    final note = [lesson.substText, lesson.info]
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .join(' · ');
    return WatchLesson(
      start: lesson.startDateTime,
      end: lesson.endDateTime,
      subject: lesson.subjectLabel.isNotEmpty ? lesson.subjectLabel : '–',
      subjectName: subjectLong,
      room: names(lesson.rooms),
      teacher: names(lesson.teachers),
      state: state,
      // Dark tint: watch faces are black.
      color: lessonTint(
        lesson,
        Brightness.dark,
        webUntisColors: webUntisColors,
      ).stripe.toARGB32(),
      note: note.length > 120 ? '${note.substring(0, 119)}…' : note,
    );
  }
}
