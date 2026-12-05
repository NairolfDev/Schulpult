import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/grades.dart';
import 'package:units/core/services/grade_calculator.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/features/grades/grade_widgets.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_scope.dart';

/// Walks through pending grade questions ("How did it go?" / "Got it back?").
Future<void> showGradePromptSheet(
  BuildContext context,
  List<GradePrompt> prompts,
) async {
  if (prompts.isEmpty) return;
  AppScope.read(context).markGradePromptsShown();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) => _GradePromptFlow(prompts: List.of(prompts)),
  );
}

class _GradePromptFlow extends StatefulWidget {
  const _GradePromptFlow({required this.prompts});

  final List<GradePrompt> prompts;

  @override
  State<_GradePromptFlow> createState() => _GradePromptFlowState();
}

class _GradePromptFlowState extends State<_GradePromptFlow> {
  int _index = 0;
  double? _grade;
  double? _percent;
  bool _busy = false;
  String? _error;
  (GradeEntry, double?, double?)? _lastResult;

  GradePrompt get _prompt => widget.prompts[_index];

  void _advance() {
    if (!mounted) return;
    if (_index + 1 >= widget.prompts.length) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _index++;
      _grade = null;
      _percent = null;
      _error = null;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    _advance();
  }

  Future<void> _save() async {
    if (_grade == null && _percent == null) {
      setState(() => _error = context.l10n.gradesNeedValue);
      return;
    }
    final controller = AppScope.read(context);
    final entry = _prompt.entry;
    if (_prompt.isResult) {
      _lastResult = (entry, _grade, _percent);
      await _run(() => controller.answerResult(entry.id, grade: _grade, percent: _percent));
    } else {
      _lastResult = null;
      await _run(() => controller.answerEstimate(entry.id, grade: _grade, percent: _percent));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final controller = AppScope.of(context);
    final prompt = _prompt;
    final entry = prompt.entry;
    final key = controller.gradeBook.keyFor(entry.subject);
    final title = entry.title.isNotEmpty ? entry.title : entry.subject;
    final subject = entry.subjectLongName.isNotEmpty ? entry.subjectLongName : entry.subject;
    final estimate = entry.hasEstimate
        ? gradeValueText(context, entry.estimateGrade, entry.estimatePercent)
        : null;
    final last = _lastResult;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 150),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: Column(
            key: ValueKey(entry.id),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(
                    prompt.isResult ? Icons.assignment_turned_in_outlined : Icons.psychology_alt_outlined,
                    color: colors.accent,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      prompt.isResult ? l10n.promptResultTitle : l10n.promptEstimateTitle,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  if (widget.prompts.length > 1)
                    Text(
                      l10n.promptProgress(_index + 1, widget.prompts.length),
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
              if (widget.prompts.length > 1) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: _index / widget.prompts.length,
                    minHeight: 4,
                  ),
                ),
              ],
              if (last != null) ...[
                const SizedBox(height: 12),
                _ComparisonNote(entry: last.$1, grade: last.$2, percent: last.$3, gradeKey: key),
              ],
              const SizedBox(height: 16),
              SectionCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(categoryIcon(entry.category), color: colors.statusExam),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: theme.textTheme.titleMedium),
                          Text(
                            '$subject · ${categoryLabel(l10n, entry.category)} · '
                            '${Dates.of(context).medium(entry.date)}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                prompt.isResult
                    ? l10n.promptResultQuestion(title)
                    : l10n.promptEstimateQuestion(title),
                style: theme.textTheme.bodyLarge,
              ),
              if (prompt.isResult && estimate != null) ...[
                const SizedBox(height: 4),
                Text(
                  l10n.promptYourEstimate(estimate),
                  style: theme.textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 14),
              GradeValueInput(
                key: ValueKey('input-${entry.id}'),
                gradeKey: key,
                onChanged: (grade, percent) => setState(() {
                  _grade = grade;
                  _percent = percent;
                  _error = null;
                }),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: colors.signalDanger, fontSize: 13)),
              ],
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(l10n.commonSave),
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 4,
                children: [
                  if (prompt.isResult)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _run(() => controller.markNotReturned(entry.id)),
                      child: Text(l10n.promptNotYet),
                    ),
                  TextButton(
                    onPressed: _busy ? null : _advance,
                    child: Text(l10n.promptLater),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: colors.textSecondary),
                    onPressed: _busy
                        ? null
                        : () => _run(() => controller.skipGradeEntry(entry.id)),
                    child: Text(l10n.promptDontTrack),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// After entering a real result: "Estimated 3 · Actual 2".
class _ComparisonNote extends StatelessWidget {
  const _ComparisonNote({
    required this.entry,
    required this.grade,
    required this.percent,
    required this.gradeKey,
  });

  final GradeEntry entry;
  final double? grade;
  final double? percent;
  final GradeKey gradeKey;

  @override
  Widget build(BuildContext context) {
    final estimate = entry.estimatedGrade(gradeKey);
    final actual = grade ?? (percent != null ? gradeKey.gradeFor(percent!) : null);
    if (estimate == null || actual == null) return const SizedBox.shrink();
    final colors = context.colors;
    final diff = (estimate - actual).abs();
    final color = diff <= 0.5 ? colors.signalSuccess : colors.signalChange;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(diff <= 0.5 ? Icons.check_circle_outline : Icons.compare_arrows, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${entry.title}: ${context.l10n.promptCompare(gradeText(context, estimate), gradeText(context, actual))}',
              style: TextStyle(fontSize: 13, color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
