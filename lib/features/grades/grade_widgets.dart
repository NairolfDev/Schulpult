import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/grades.dart';
import 'package:units/core/services/grade_calculator.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/l10n/l10n.dart';

/// Green (1) → red (5) for Austrian grades.
Color gradeColor(double grade) {
  const stops = [
    Color(0xFF16A34A),
    Color(0xFF65A30D),
    Color(0xFFCA8A04),
    Color(0xFFEA580C),
    Color(0xFFDC2626),
  ];
  final g = grade.clamp(1.0, 5.0) - 1;
  final i = g.floor().clamp(0, 3);
  return Color.lerp(stops[i], stops[i + 1], g - i)!;
}

String categoryLabel(AppLocalizations l10n, GradeCategory category) =>
    switch (category) {
      GradeCategory.schoolwork => l10n.gradesCategorySchoolwork,
      GradeCategory.test => l10n.gradesCategoryTest,
      GradeCategory.oral => l10n.gradesCategoryOral,
      GradeCategory.participation => l10n.gradesCategoryParticipation,
      GradeCategory.homework => l10n.gradesCategoryHomework,
      GradeCategory.project => l10n.gradesCategoryProject,
      GradeCategory.other => l10n.gradesCategoryOther,
    };

IconData categoryIcon(GradeCategory category) => switch (category) {
      GradeCategory.schoolwork => Icons.assignment_outlined,
      GradeCategory.test => Icons.quiz_outlined,
      GradeCategory.oral => Icons.record_voice_over_outlined,
      GradeCategory.participation => Icons.front_hand_outlined,
      GradeCategory.homework => Icons.edit_note_rounded,
      GradeCategory.project => Icons.lightbulb_outline,
      GradeCategory.other => Icons.more_horiz,
    };

String statusLabel(AppLocalizations l10n, GradeEntryStatus status) =>
    switch (status) {
      GradeEntryStatus.awaitingEstimate => l10n.gradesStatusAwaitingEstimate,
      GradeEntryStatus.awaitingResult => l10n.gradesStatusAwaitingResult,
      GradeEntryStatus.done => l10n.gradesStatusDone,
      GradeEntryStatus.skipped => l10n.gradesStatusSkipped,
    };

/// "2" / "2,35" / "87 %" for display.
String gradeText(BuildContext context, double value) =>
    formatGradeValue(value, context.localeTag);

String percentText(BuildContext context, double value) {
  final fixed = value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1);
  return context.localeTag.startsWith('de') ? fixed.replaceAll('.', ',') : fixed;
}

/// "2 · 81 %" – whatever is known.
String gradeValueText(BuildContext context, double? grade, double? percent) {
  return [
    if (grade != null) gradeText(context, grade),
    if (percent != null) '${percentText(context, percent)} %',
  ].join(' · ');
}

/// Round colored badge with a grade (or a dash).
class GradeBadge extends StatelessWidget {
  const GradeBadge({super.key, this.grade, this.size = 40});

  final double? grade;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final value = grade;
    final color = value == null ? colors.textTertiary : gradeColor(value);
    final label = value == null ? '–' : gradeText(context, value);
    final long = label.length > 2;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.32),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: FittedBox(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            label,
            style: tabularStyle(TextStyle(
              fontSize: size * (long ? 0.34 : 0.46),
              fontWeight: FontWeight.w800,
              color: color,
            )),
          ),
        ),
      ),
    );
  }
}

/// Grade (1–5 chips) and/or percent input.
class GradeValueInput extends StatefulWidget {
  const GradeValueInput({
    super.key,
    this.initialGrade,
    this.initialPercent,
    this.gradeKey = const GradeKey(),
    required this.onChanged,
  });

  final double? initialGrade;
  final double? initialPercent;
  final GradeKey gradeKey;
  final void Function(double? grade, double? percent) onChanged;

  @override
  State<GradeValueInput> createState() => _GradeValueInputState();
}

class _GradeValueInputState extends State<GradeValueInput> {
  late double? _grade = widget.initialGrade;
  late final TextEditingController _percent = TextEditingController(
    text: widget.initialPercent == null
        ? ''
        : widget.initialPercent!.toStringAsFixed(
            widget.initialPercent! == widget.initialPercent!.roundToDouble() ? 0 : 1),
  );

  double? get _percentValue {
    final raw = _percent.text.trim().replaceAll(',', '.');
    if (raw.isEmpty) return null;
    final value = double.tryParse(raw);
    if (value == null) return null;
    return value.clamp(0, 100).toDouble();
  }

  void _emit() => widget.onChanged(_grade, _percentValue);

  @override
  void dispose() {
    _percent.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final percent = _percentValue;
    final derived = percent == null ? null : widget.gradeKey.gradeFor(percent);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            for (var g = 1; g <= 5; g++) ...[
              if (g > 1) const SizedBox(width: 8),
              Expanded(child: _gradeButton(context, g)),
            ],
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _percent,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          onChanged: (_) => setState(_emit),
          decoration: InputDecoration(
            labelText: l10n.gradesPercent,
            suffixText: '%',
            prefixIcon: const Icon(Icons.percent_rounded),
            helperText: derived == null
                ? null
                : l10n.gradesPercentMeans(gradeText(context, derived)),
            helperStyle: TextStyle(color: derived == null ? null : gradeColor(derived)),
            isDense: true,
          ),
        ),
        if (percent != null && _grade != null && derived != _grade)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '${l10n.gradesGrade}: ${gradeText(context, _grade!)}',
              style: TextStyle(fontSize: 12, color: colors.textTertiary),
            ),
          ),
      ],
    );
  }

  Widget _gradeButton(BuildContext context, int grade) {
    final selected = _grade == grade.toDouble();
    final color = gradeColor(grade.toDouble());
    final colors = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: '${context.l10n.gradesGrade} $grade',
      child: Material(
        color: selected ? color : colors.surfaceNested,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() {
            _grade = selected ? null : grade.toDouble();
            _emit();
          }),
          child: Container(
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: selected ? color : colors.border),
            ),
            child: Text(
              '$grade',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: selected ? Colors.white : color,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
