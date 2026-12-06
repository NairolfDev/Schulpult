import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/planner_logic.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';

/// Button for an upcoming exam: creates or removes its study plan.
class StudyPlanButton extends StatelessWidget {
  const StudyPlanButton({super.key, required this.exam, required this.controller});

  final UntisExam exam;
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (controller.planner.hasStudyPlan(exam.id)) {
      return TextButton.icon(
        onPressed: () => controller.planner.deleteStudyPlan(exam.id),
        icon: const Icon(Icons.check_circle_outline, size: 18),
        label: Text(l10n.studyPlanRemove),
      );
    }
    return TextButton.icon(
      onPressed: () => showStudyPlanDialog(context, controller, exam),
      icon: const Icon(Icons.auto_awesome_outlined, size: 18),
      label: Text(l10n.studyPlanCreate),
    );
  }
}

/// Lets the user pick a number of sessions and adds the plan to "Mine".
Future<void> showStudyPlanDialog(BuildContext context, AppController controller, UntisExam exam) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final today = controller.now;
  final maxSessions = PlannerLogic.studyDays(today, parseUntisDate(exam.date), sessions: 8).length;
  if (maxSessions == 0) {
    messenger?.showSnackBar(SnackBar(content: Text(l10n.studyPlanTooLate)));
    return;
  }
  var sessions = maxSessions.clamp(1, 4);
  final subject = controller.subjectLongName(exam.subject).isNotEmpty
      ? controller.subjectLongName(exam.subject)
      : exam.subject;

  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final dates = Dates.of(context);
        final days = PlannerLogic.studyDays(today, parseUntisDate(exam.date), sessions: sessions);
        return AlertDialog(
          title: Text(l10n.studyPlanCreate),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.studyPlanHint),
              const SizedBox(height: 12),
              Text(l10n.studyPlanSessions(sessions), style: Theme.of(context).textTheme.titleSmall),
              if (maxSessions > 1)
                Slider(
                  value: sessions.toDouble(),
                  min: 1,
                  max: maxSessions.toDouble(),
                  divisions: maxSessions - 1,
                  label: '$sessions',
                  onChanged: (v) => setState(() => sessions = v.round()),
                ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final d in days) Chip(label: Text(dates.medium(d)))],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.commonCancel)),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.studyPlanCreate)),
          ],
        );
      },
    ),
  );
  if (ok != true) return;
  final todos = PlannerLogic.studyPlan(
    exam: exam,
    today: today,
    sessions: sessions,
    newId: controller.planner.newId,
    title: (step, total) =>
        step == total && total > 1 ? l10n.studyPlanFinal(subject) : l10n.studyPlanStep(subject, step, total),
  );
  await controller.planner.addTodos(todos);
  messenger?.showSnackBar(SnackBar(content: Text(l10n.studyPlanCreated(todos.length))));
}
