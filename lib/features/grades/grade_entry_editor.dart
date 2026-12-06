import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/grades.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/features/grades/grade_widgets.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/state/app_scope.dart';

/// Subjects the user can pick: timetable subjects plus grade book subjects.
Map<String, String> knownSubjects(AppController controller) {
  final result = <String, String>{...controller.subjectLongNames};
  for (final entry in controller.gradeBook.entries) {
    result.putIfAbsent(entry.subject, () => entry.subjectLongName);
  }
  return result;
}

/// Creates or edits a grade entry.
Future<void> showGradeEntryEditor(
  BuildContext context, {
  GradeEntry? entry,
  String? subject,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) => _GradeEntryEditor(entry: entry, subject: subject),
  );
}

class _GradeEntryEditor extends StatefulWidget {
  const _GradeEntryEditor({this.entry, this.subject});

  final GradeEntry? entry;
  final String? subject;

  @override
  State<_GradeEntryEditor> createState() => _GradeEntryEditorState();
}

class _GradeEntryEditorState extends State<_GradeEntryEditor> {
  late final TextEditingController _subject =
      TextEditingController(text: widget.entry?.subject ?? widget.subject ?? '');
  late final TextEditingController _title =
      TextEditingController(text: widget.entry?.title ?? '');
  late GradeCategory _category = widget.entry?.category ?? GradeCategory.test;
  late DateTime _date = widget.entry?.date ?? DateTime.now();
  late double? _estimateGrade = widget.entry?.estimateGrade;
  late double? _estimatePercent = widget.entry?.estimatePercent;
  late double? _actualGrade = widget.entry?.actualGrade;
  late double? _actualPercent = widget.entry?.actualPercent;
  late bool _showEstimate = widget.entry?.hasEstimate ?? false;
  String? _error;

  @override
  void dispose() {
    _subject.dispose();
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(_date.year - 2),
      lastDate: DateTime(DateTime.now().year + 1, 12, 31),
    );
    if (picked != null) {
      setState(() => _date = DateTime(picked.year, picked.month, picked.day, _date.hour, _date.minute));
    }
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final controller = AppScope.read(context);
    final subject = _subject.text.trim().toUpperCase();
    if (subject.isEmpty) {
      setState(() => _error = l10n.loginRequired);
      return;
    }
    final hasResult = _actualGrade != null || _actualPercent != null;
    final hasEstimate = _showEstimate && (_estimateGrade != null || _estimatePercent != null);
    if (!hasResult && !hasEstimate) {
      setState(() => _error = l10n.gradesNeedValue);
      return;
    }
    final old = widget.entry;
    final status = hasResult
        ? GradeEntryStatus.done
        : GradeEntryStatus.awaitingResult;
    final next = GradeEntry(
      id: old?.id ?? 'manual-${DateTime.now().microsecondsSinceEpoch}',
      subject: subject,
      subjectLongName: knownSubjects(controller)[subject] ?? old?.subjectLongName ?? '',
      category: _category,
      title: _title.text.trim(),
      date: _date,
      examId: old?.examId,
      estimateGrade: hasEstimate ? _estimateGrade : null,
      estimatePercent: hasEstimate ? _estimatePercent : null,
      actualGrade: _actualGrade,
      actualPercent: _actualPercent,
      status: status,
      source: old?.source ?? 'manual',
      lastResultPromptDate: old?.lastResultPromptDate,
      note: old?.note ?? '',
    );
    await controller.saveGradeEntry(next);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.gradesDeleteConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.commonCancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.colors.signalDanger),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await AppScope.read(context).deleteGradeEntry(widget.entry!.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = context.colors;
    final controller = AppScope.of(context);
    final subjects = knownSubjects(controller);
    final key = controller.gradeBook.keyFor(_subject.text.trim().toUpperCase());
    final editing = widget.entry != null;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 150),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    editing ? l10n.gradesEdit : l10n.gradesAdd,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                if (editing)
                  IconButton(
                    tooltip: l10n.commonDelete,
                    onPressed: _delete,
                    icon: Icon(Icons.delete_outline, color: colors.signalDanger),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Autocomplete<String>(
              initialValue: TextEditingValue(text: _subject.text),
              optionsBuilder: (value) {
                final q = value.text.trim().toLowerCase();
                final all = subjects.keys.toList()..sort();
                if (q.isEmpty) return all;
                return all.where((s) =>
                    s.toLowerCase().contains(q) ||
                    (subjects[s] ?? '').toLowerCase().contains(q));
              },
              displayStringForOption: (s) => s,
              onSelected: (s) => setState(() => _subject.text = s),
              fieldViewBuilder: (context, controller, focusNode, onSubmit) {
                return TextField(
                  controller: controller,
                  focusNode: focusNode,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (v) => setState(() => _subject.text = v),
                  decoration: InputDecoration(
                    labelText: l10n.gradesSubject,
                    prefixIcon: const Icon(Icons.menu_book_outlined),
                    helperText: subjects[_subject.text.trim().toUpperCase()],
                  ),
                );
              },
              optionsViewBuilder: (context, onSelected, options) => Align(
                alignment: Alignment.topLeft,
                child: Material(
                  elevation: 4,
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 240, maxWidth: 480),
                    child: ListView(
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      children: [
                        for (final option in options)
                          ListTile(
                            dense: true,
                            title: Text(option),
                            subtitle: (subjects[option] ?? '').isEmpty ? null : Text(subjects[option]!),
                            onTap: () => onSelected(option),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<GradeCategory>(
                    initialValue: _category,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l10n.gradesCategory),
                    items: [
                      for (final c in GradeCategory.values)
                        DropdownMenuItem(
                          value: c,
                          child: Row(
                            children: [
                              Icon(categoryIcon(c), size: 18),
                              const SizedBox(width: 8),
                              Flexible(child: Text(categoryLabel(l10n, c), overflow: TextOverflow.ellipsis)),
                            ],
                          ),
                        ),
                    ],
                    onChanged: (c) => setState(() => _category = c ?? _category),
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.event_outlined, size: 18),
                  label: Text(Dates.of(context).medium(_date)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              decoration: InputDecoration(
                labelText: l10n.gradesTitleField,
                prefixIcon: const Icon(Icons.title),
              ),
            ),
            const SizedBox(height: 18),
            Text(l10n.gradesResult, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            GradeValueInput(
              initialGrade: _actualGrade,
              initialPercent: _actualPercent,
              gradeKey: key,
              onChanged: (g, p) => setState(() {
                _actualGrade = g;
                _actualPercent = p;
                _error = null;
              }),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.gradesEstimateOptional),
              value: _showEstimate,
              onChanged: (v) => setState(() => _showEstimate = v),
            ),
            if (_showEstimate)
              GradeValueInput(
                initialGrade: _estimateGrade,
                initialPercent: _estimatePercent,
                gradeKey: key,
                onChanged: (g, p) => setState(() {
                  _estimateGrade = g;
                  _estimatePercent = p;
                  _error = null;
                }),
              ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: colors.signalDanger)),
            ],
            const SizedBox(height: 18),
            FilledButton(onPressed: _save, child: Text(l10n.commonSave)),
          ],
        ),
      ),
    );
  }
}

/// Edits the percent → grade thresholds (global or per subject).
Future<GradeKey?> showGradeKeyDialog(BuildContext context, GradeKey initial) {
  return showDialog<GradeKey>(
    context: context,
    builder: (context) => _GradeKeyDialog(initial: initial),
  );
}

class _GradeKeyDialog extends StatefulWidget {
  const _GradeKeyDialog({required this.initial});

  final GradeKey initial;

  @override
  State<_GradeKeyDialog> createState() => _GradeKeyDialogState();
}

class _GradeKeyDialogState extends State<_GradeKeyDialog> {
  late final List<TextEditingController> _fields = [
    for (final t in widget.initial.thresholds)
      TextEditingController(text: t.toStringAsFixed(t == t.roundToDouble() ? 0 : 1)),
  ];
  String? _error;

  @override
  void dispose() {
    for (final f in _fields) {
      f.dispose();
    }
    super.dispose();
  }

  void _save() {
    final values = [
      for (final f in _fields) double.tryParse(f.text.trim().replaceAll(',', '.')),
    ];
    var valid = values.every((v) => v != null && v > 0 && v <= 100);
    for (var i = 1; valid && i < values.length; i++) {
      if (values[i]! >= values[i - 1]!) valid = false;
    }
    if (!valid) {
      setState(() => _error = context.l10n.gradesInvalidKey);
      return;
    }
    Navigator.of(context).pop(GradeKey(thresholds: values.cast<double>()));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.gradesKey),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.gradesKeyHint, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            for (var i = 0; i < _fields.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    GradeBadge(grade: (i + 1).toDouble(), size: 34),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _fields[i],
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                        decoration: InputDecoration(
                          labelText: l10n.gradesKeyFrom(i + 1),
                          suffixText: '%',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (_error != null)
              Text(_error!, style: TextStyle(color: context.colors.signalDanger, fontSize: 13)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => setState(() {
            for (var i = 0; i < _fields.length; i++) {
              final t = GradeKey.defaultThresholds[i];
              _fields[i].text = t.toStringAsFixed(t == t.roundToDouble() ? 0 : 1);
            }
          }),
          child: Text(l10n.commonReset),
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.commonCancel)),
        FilledButton(onPressed: _save, child: Text(l10n.commonSave)),
      ],
    );
  }
}
