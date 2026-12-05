import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/services/planner_logic.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/core/widgets/linkified_text.dart';
import 'package:units/features/planner/todo_editor.dart';
import 'package:units/features/planner/todos_tab.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';

/// Personal tasks due today (and overdue ones). Hidden when nothing is due.
class DueTodayCard extends StatelessWidget {
  const DueTodayCard({super.key, required this.controller, required this.now});

  final AppController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final planner = controller.planner;
    final overdue = planner.overdueTodos(now);
    final today = planner.todosDueOn(now);
    final items = [...overdue, ...today];
    if (items.isEmpty) return const SizedBox.shrink();
    return SectionCard(
      title: l10n.homeDueTitle,
      icon: Icons.checklist_rounded,
      trailing: overdue.isEmpty
          ? null
          : Pill(label: l10n.homeDueOverdue(overdue.length), color: colors.signalDanger, dense: true),
      onTap: () => context.go('/tasks?tab=mine'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final todo in items.take(4)) TodoTile(todo: todo, controller: controller, compact: true),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => showTodoEditor(context, controller, due: now),
              icon: const Icon(Icons.add, size: 18),
              label: Text(l10n.todoAdd),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Today at school": the school's news of the day.
class NewsCard extends StatelessWidget {
  const NewsCard({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final news = controller.todayNews;
    if (news.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return SectionCard(
      title: context.l10n.homeNewsTitle,
      icon: Icons.campaign_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, item) in news.indexed) ...[
            if (i > 0) const Divider(height: 20),
            if (item.subject.isNotEmpty && item.subject != context.l10n.homeNewsTitle)
              Text(item.subject, style: theme.textTheme.titleSmall),
            if (item.text.isNotEmpty)
              LinkifiedText(htmlToPlainText(item.text), style: theme.textTheme.bodyMedium),
          ],
        ],
      ),
    );
  }
}

/// Countdown to the next holidays, or the running holiday.
class HolidayCard extends StatelessWidget {
  const HolidayCard({super.key, required this.controller, required this.now});

  final AppController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final holiday = controller.nextHoliday;
    if (holiday == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final colors = context.colors;
    final dates = Dates.of(context);
    final theme = Theme.of(context);
    final running = holiday.contains(now);
    final days = PlannerLogic.schoolDaysBetween(now, holiday.start, controller.holidays);
    // Only interesting when it is coming up within ~2 months.
    if (!running && holiday.start.difference(now).inDays > 60) return const SizedBox.shrink();

    return SectionCard(
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: colors.statusSpecial.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(16),
            ),
            alignment: Alignment.center,
            child: running
                ? Icon(Icons.beach_access_rounded, color: colors.statusSpecial)
                : Text(
                    '$days',
                    style: tabularStyle(TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: colors.statusSpecial,
                    )),
                  ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(holiday.name, style: theme.textTheme.titleSmall),
                Text(
                  running
                      ? l10n.holidayNow(dates.medium(holiday.end))
                      : '${l10n.holidayCountdown(days)} · ${l10n.holidayFrom(dates.dayMonthShort(holiday.start), dates.dayMonthShort(holiday.end))}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
