import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/planner.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';

/// Opens the editor for a new ([todo] null) or existing personal task.
Future<void> showTodoEditor(
  BuildContext context,
  AppController controller, {
  TodoItem? todo,
  String subject = '',
  DateTime? due,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _TodoEditor(
      controller: controller,
      todo: todo,
      initialSubject: subject,
      initialDue: due,
    ),
  );
}

class _TodoEditor extends StatefulWidget {
  const _TodoEditor({
    required this.controller,
    required this.todo,
    required this.initialSubject,
    required this.initialDue,
  });

  final AppController controller;
  final TodoItem? todo;
  final String initialSubject;
  final DateTime? initialDue;

  @override
  State<_TodoEditor> createState() => _TodoEditorState();
}

class _TodoEditorState extends State<_TodoEditor> {
  late final TextEditingController _title;
  late final TextEditingController _note;
  final _step = TextEditingController();
  late String _subject;
  DateTime? _due;
  DateTime? _remindAt;
  late List<ChecklistItem> _checklist;

  @override
  void initState() {
    super.initState();
    final todo = widget.todo;
    _title = TextEditingController(text: todo?.title ?? '');
    _note = TextEditingController(text: todo?.note ?? '');
    _subject = todo?.subject ?? widget.initialSubject;
    _due = todo?.due ?? widget.initialDue;
    _remindAt = todo?.remindAt;
    _checklist = [...?todo?.checklist];
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    _step.dispose();
    super.dispose();
  }

  bool get _canSave => _title.text.trim().isNotEmpty;

  Future<void> _pickDue() async {
    final now = widget.controller.now;
    final picked = await showDatePicker(
      context: context,
      initialDate: _due ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
    );
    if (picked != null) setState(() => _due = picked);
  }

  Future<void> _pickRemind() async {
    final now = widget.controller.now;
    final base = _remindAt ?? _due?.add(const Duration(hours: -6)) ?? now.add(const Duration(hours: 1));
    final day = await showDatePicker(
      context: context,
      initialDate: base.isBefore(now) ? now : base,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_remindAt ?? DateTime(now.year, now.month, now.day, 17)),
    );
    if (time == null) return;
    setState(() => _remindAt = DateTime(day.year, day.month, day.day, time.hour, time.minute));
  }

  void _addStep() {
    final text = _step.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _checklist = [..._checklist, ChecklistItem(text: text)];
      _step.clear();
    });
  }

  Future<void> _save() async {
    if (!_canSave) return;
    final planner = widget.controller.planner;
    final existing = widget.todo;
    final todo = existing == null
        ? TodoItem(
            id: planner.newId(),
            title: _title.text.trim(),
            subject: _subject,
            due: _due,
            remindAt: _remindAt,
            note: _note.text.trim(),
            checklist: _checklist,
            createdAt: widget.controller.now,
          )
        : existing.copyWith(
            title: _title.text.trim(),
            subject: _subject,
            due: _due,
            clearDue: _due == null,
            remindAt: _remindAt,
            clearRemind: _remindAt == null,
            note: _note.text.trim(),
            checklist: _checklist,
          );
    await planner.upsertTodo(todo);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final todo = widget.todo;
    if (todo == null) return;
    await widget.controller.planner.deleteTodo(todo.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final dates = Dates.of(context);
    final colors = context.colors;
    final theme = Theme.of(context);
    final subjects = [...widget.controller.masterData.subjects]
      ..sort((a, b) => a.name.compareTo(b.name));
    final hasSubject = subjects.any((s) => s.name.toUpperCase() == _subject.toUpperCase());

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.todo == null ? l10n.todoAdd : l10n.todoEdit,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              autofocus: widget.todo == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l10n.todoTitle, hintText: l10n.todoTitleHint),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: hasSubject ? _subject.toUpperCase() : '',
              decoration: InputDecoration(labelText: l10n.todoSubject),
              items: [
                DropdownMenuItem(value: '', child: Text(l10n.todoNoSubject)),
                for (final s in subjects)
                  DropdownMenuItem(
                    value: s.name.toUpperCase(),
                    child: Text(
                      s.longName.isNotEmpty && s.longName != s.name ? '${s.longName} (${s.name})' : s.name,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                if (!hasSubject && _subject.isNotEmpty)
                  DropdownMenuItem(value: _subject.toUpperCase(), child: Text(_subject)),
              ],
              onChanged: (v) => setState(() => _subject = v ?? ''),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                InputChip(
                  avatar: const Icon(Icons.event_outlined, size: 18),
                  label: Text(_due == null ? l10n.todoNoDue : '${l10n.todoDue}: ${dates.medium(_due!)}'),
                  onPressed: _pickDue,
                  onDeleted: _due == null ? null : () => setState(() => _due = null),
                ),
                InputChip(
                  avatar: const Icon(Icons.notifications_outlined, size: 18),
                  label: Text(
                    _remindAt == null
                        ? l10n.todoNoRemind
                        : '${l10n.todoRemind}: ${dates.dayMonthShort(_remindAt!)} ${dates.time(_remindAt!)}',
                  ),
                  onPressed: _pickRemind,
                  onDeleted: _remindAt == null ? null : () => setState(() => _remindAt = null),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(l10n.todoChecklist, style: theme.textTheme.titleSmall),
            for (var i = 0; i < _checklist.length; i++)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                value: _checklist[i].done,
                title: Text(_checklist[i].text),
                onChanged: (v) => setState(() {
                  _checklist = [..._checklist]..[i] = _checklist[i].copyWith(done: v ?? false);
                }),
                secondary: IconButton(
                  tooltip: l10n.commonDelete,
                  icon: Icon(Icons.close, size: 18, color: colors.textTertiary),
                  onPressed: () => setState(() => _checklist = [..._checklist]..removeAt(i)),
                ),
              ),
            TextField(
              controller: _step,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: l10n.todoChecklistAdd,
                prefixIcon: const Icon(Icons.add),
                suffixIcon: IconButton(
                  tooltip: l10n.commonAdd,
                  icon: const Icon(Icons.keyboard_return),
                  onPressed: _addStep,
                ),
              ),
              onSubmitted: (_) => _addStep(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              minLines: 2,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l10n.todoNote),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                if (widget.todo != null)
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: colors.signalDanger),
                    onPressed: _delete,
                    icon: const Icon(Icons.delete_outline),
                    label: Text(l10n.commonDelete),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.commonCancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _canSave ? _save : null,
                  child: Text(l10n.commonSave),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
