import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/features/timetable/lesson_style.dart';
import 'package:units/l10n/l10n.dart';

/// One subject row in the legend.
class LegendSubject {
  const LegendSubject({
    required this.short,
    required this.long,
    required this.tint,
  });

  final String short;
  final String long;
  final SubjectTint tint;
}

/// Collects the subjects of [lessons] with their colors.
List<LegendSubject> legendSubjects(
  List<UntisLesson> lessons, {
  required Brightness brightness,
  required Map<String, String> longNames,
  Map<String, String>? webUntisColors,
}) {
  final seen = <String, LegendSubject>{};
  for (final lesson in lessons) {
    final key = lesson.subjectKey;
    if (key.isEmpty || seen.containsKey(key)) continue;
    final fromLesson = lesson.subjects.isNotEmpty ? lesson.subjects.first.longName : '';
    seen[key] = LegendSubject(
      short: lesson.subjectLabel,
      long: fromLesson.isNotEmpty ? fromLesson : (longNames[key] ?? ''),
      tint: lessonTint(lesson, brightness, webUntisColors: webUntisColors),
    );
  }
  final list = seen.values.toList()
    ..sort((a, b) => a.short.toLowerCase().compareTo(b.short.toLowerCase()));
  return list;
}

/// Explains every color and mark used in the timetable.
class TimetableLegend extends StatelessWidget {
  const TimetableLegend({
    super.key,
    required this.subjects,
    this.dense = false,
  });

  final List<LegendSubject> subjects;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final l10n = context.l10n;
    final theme = Theme.of(context);

    Widget statusItem(Widget swatch, String label) => Padding(
          padding: EdgeInsets.symmetric(vertical: dense ? 3 : 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 30, height: 20, child: Center(child: swatch)),
              const SizedBox(width: 10),
              Flexible(child: Text(label, style: theme.textTheme.bodyMedium)),
            ],
          ),
        );

    Widget kindSwatch(LessonKind kind) => _MiniBlock(
          stripe: kind.color(colors),
          fill: kind.color(colors).withValues(alpha: 0.12),
          badge: kind.icon,
          badgeColor: kind.color(colors),
          strike: kind == LessonKind.cancelled,
        );

    final statusItems = <Widget>[
      statusItem(kindSwatch(LessonKind.cancelled), l10n.statusCancelled),
      statusItem(kindSwatch(LessonKind.substitution), l10n.statusSubstitution),
      statusItem(kindSwatch(LessonKind.roomChange), l10n.statusRoomChange),
      statusItem(kindSwatch(LessonKind.exam), l10n.statusExam),
      statusItem(kindSwatch(LessonKind.additional),
          '${l10n.statusAdditional} / ${l10n.statusSpecial}'),
      statusItem(
        _MiniBlock(
          stripe: colors.textTertiary,
          fill: colors.surfaceNested,
          badge: Icons.edit_note_rounded,
          badgeColor: colors.statusHomework,
        ),
        l10n.legendHomework,
      ),
      statusItem(
        _MiniBlock(
          stripe: colors.accent,
          fill: colors.accent.withValues(alpha: 0.1),
          border: colors.accent,
        ),
        l10n.legendCurrent,
      ),
      statusItem(
        Opacity(
          opacity: colors.pastOpacity,
          child: _MiniBlock(
            stripe: colors.textSecondary,
            fill: colors.surfaceNested,
          ),
        ),
        l10n.legendPast,
      ),
      statusItem(
        _MiniBlock(
          stripe: colors.accent,
          fill: colors.accent.withValues(alpha: 0.1),
          tall: true,
        ),
        l10n.legendMerged,
      ),
      statusItem(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: colors.signalDanger,
                shape: BoxShape.circle,
              ),
            ),
            Container(width: 18, height: 2, color: colors.signalDanger),
          ],
        ),
        l10n.legendNowLine,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(l10n.legendStatusSection, style: theme.textTheme.labelMedium),
        const SizedBox(height: 4),
        if (dense)
          Wrap(spacing: 16, children: statusItems)
        else
          ...statusItems,
        if (subjects.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(l10n.legendSubjectsSection, style: theme.textTheme.labelMedium),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in subjects)
                Tooltip(
                  message: s.long,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
                    decoration: BoxDecoration(
                      color: s.tint.surface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 4,
                          height: 18,
                          decoration: BoxDecoration(
                            color: s.tint.stripe,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          s.short,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                            color: s.tint.text,
                          ),
                        ),
                        if (s.long.isNotEmpty && !dense) ...[
                          const SizedBox(width: 6),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 160),
                            child: Text(
                              s.long,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _MiniBlock extends StatelessWidget {
  const _MiniBlock({
    required this.stripe,
    required this.fill,
    this.badge,
    this.badgeColor,
    this.border,
    this.strike = false,
    this.tall = false,
  });

  final Color stripe;
  final Color fill;
  final IconData? badge;
  final Color? badgeColor;
  final Color? border;
  final bool strike;
  final bool tall;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 30,
      height: tall ? 20 : 16,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(4),
                border: border != null ? Border.all(color: border!, width: 1.5) : null,
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 3,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: stripe,
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(4)),
              ),
            ),
          ),
          if (strike)
            Positioned(
              left: 6,
              right: 10,
              top: 7,
              child: Container(height: 1.5, color: stripe),
            ),
          if (tall)
            Positioned(
              left: 6,
              right: 4,
              top: 9.5,
              child: Container(height: 1, color: stripe.withValues(alpha: 0.3)),
            ),
          if (badge != null)
            Positioned(
              right: -4,
              top: -4,
              child: Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(color: badgeColor, shape: BoxShape.circle),
                child: Icon(badge, size: 9, color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }
}

/// Shows the legend as a bottom sheet.
Future<void> showLegendSheet(BuildContext context, List<LegendSubject> subjects) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.legendTitle, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TimetableLegend(subjects: subjects),
        ],
      ),
    ),
  );
}
