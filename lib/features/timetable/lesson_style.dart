import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/l10n/l10n.dart';

/// What makes a lesson special (drives color, icon and legend).
enum LessonKind {
  regular,
  cancelled,
  exam,
  substitution,
  roomChange,
  additional,
  special,
}

LessonKind lessonKindOf(UntisLesson lesson) {
  if (lesson.isCancelled) return LessonKind.cancelled;
  if (lesson.isExam) return LessonKind.exam;
  if (lesson.isTeacherSubstituted ||
      (lesson.isIrregular && (lesson.substText ?? '').isNotEmpty)) {
    return LessonKind.substitution;
  }
  if (lesson.isRoomChanged) return LessonKind.roomChange;
  if (lesson.isIrregular) return LessonKind.additional;
  if (lesson.isSpecialType) return LessonKind.special;
  return LessonKind.regular;
}

extension LessonKindStyle on LessonKind {
  Color color(AppColors colors) => switch (this) {
        LessonKind.cancelled => colors.statusCancelled,
        LessonKind.exam => colors.statusExam,
        LessonKind.substitution => colors.statusSubstitution,
        LessonKind.roomChange => colors.statusRoomChange,
        LessonKind.additional => colors.statusSpecial,
        LessonKind.special => colors.statusSpecial,
        LessonKind.regular => colors.textSecondary,
      };

  IconData get icon => switch (this) {
        LessonKind.cancelled => Icons.block,
        LessonKind.exam => Icons.star_rounded,
        LessonKind.substitution => Icons.swap_horiz_rounded,
        LessonKind.roomChange => Icons.meeting_room_outlined,
        LessonKind.additional => Icons.add_circle_outline,
        LessonKind.special => Icons.event_outlined,
        LessonKind.regular => Icons.circle_outlined,
      };

  String label(AppLocalizations l10n) => switch (this) {
        LessonKind.cancelled => l10n.statusCancelled,
        LessonKind.exam => l10n.statusExam,
        LessonKind.substitution => l10n.statusSubstitution,
        LessonKind.roomChange => l10n.statusRoomChange,
        LessonKind.additional => l10n.statusAdditional,
        LessonKind.special => l10n.statusSpecial,
        LessonKind.regular => l10n.statusRegular,
      };

  bool get isNotable => this != LessonKind.regular;
}

/// Where a lesson is relative to now.
enum LessonTiming { past, current, upcoming }

LessonTiming lessonTimingOf(UntisLesson lesson, DateTime now) {
  if (!lesson.endDateTime.isAfter(now)) return LessonTiming.past;
  if (!lesson.startDateTime.isAfter(now)) return LessonTiming.current;
  return LessonTiming.upcoming;
}

/// Color for a subject block, honoring the "WebUntis colors" setting.
/// [webUntisColors] maps upper-case subject short names to `RRGGBB` (only
/// passed when the user chose WebUntis colors).
SubjectTint lessonTint(
  UntisLesson lesson,
  Brightness brightness, {
  Map<String, String>? webUntisColors,
}) {
  String? back;
  if (webUntisColors != null) {
    final own = lesson.subjects.isNotEmpty ? lesson.subjects.first.backColor : '';
    back = own.isNotEmpty ? own : webUntisColors[lesson.subjectKey];
  }
  return subjectTintFor(
    lesson.subjectKey,
    brightness,
    webUntisBackColor: back,
  );
}
