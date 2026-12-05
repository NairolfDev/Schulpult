import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/planner.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/features/planner/todo_editor.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';

/// "Mine": personal tasks with checklist, due date and reminder.
class TodosTab extends StatelessWidget {
  const TodosTab({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final todos = controller.planner.todos;
    final open = todos.where((t) => !t.done).toList();
    final done = todos.where((t) => t.done).toList();

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            ContentWidth(
              maxWidth: 760,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (todos.isEmpty)
                    EmptyState(
                      icon: Icons.checklist_rounded,
                      title: l10n.todoEmpty,
                      message: l10n.todoEmptyHint,
                      action: FilledButton.icon(
                        onPressed: () => showTodoEditor(context, controller),
                        icon: const Icon(Icons.add),
                        label: Text(l10n.todoAdd),
                      ),
                    ),
                  if (open.isNotEmpty) ...[
                    Text(l10n.todoSectionOpen, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 8),
                    for (final todo in open) TodoTile(todo: todo, controller: controller),
                  ],
                  if (done.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: Text(l10n.todoSectionDone, style: theme.textTheme.titleSmall)),
                        TextButton(
                          onPressed: controller.planner.clearDone,
                          child: Text(l10n.todoClearDone),
                        ),
                      ],
                    ),
                    for (final todo in done.take(30)) TodoTile(todo: todo, controller: controller),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (todos.isNotEmpty)
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
              heroTag: 'todo-add',
              onPressed: () => showTodoEditor(context, controller),
              icon: const Icon(Icons.add),
              label: Text(l10n.todoAdd),
            ),
          ),
      ],
    );
  }
}

/// One personal task; tap to edit, swipe to delete (with undo).
class TodoTile extends StatelessWidget {
  const TodoTile({super.key, required this.todo, required this.controller, this.compact = false});

  final TodoItem todo;
  final AppController controller;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final dates = Dates.of(context);
    final now = NowScope.of(context);
    final overdue = todo.isOverdue(now);
    final progress = todo.progress;
    final subject = todo.subject.isEmpty ? '' : controller.subjectLongName(todo.subject);

    String? dueLabel() {
      final due = todo.due;
      if (due == null) return null;
      if (todo.isDueOn(now)) return l10n.commonToday;
      if (todo.isDueOn(now.add(const Duration(days: 1)))) return l10n.commonTomorrow;
      return dates.medium(due);
    }

    final meta = [
      if (subject.isNotEmpty) subject else if (todo.subject.isNotEmpty) todo.subject,
      ?dueLabel(),
      if (overdue) l10n.tasksOverdue,
      if (progress != null) '${progress.$1}/${progress.$2}',
      if (todo.remindAt != null && !todo.done) '⏰ ${dates.time(todo.remindAt!)}',
    ];

    Widget tile = SectionCard(
      padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
      onTap: () => showTodoEditor(context, controller, todo: todo),
      child: Row(
        children: [
          Semantics(
            label: l10n.todoToggleDone,
            checked: todo.done,
            child: Checkbox(
              value: todo.done,
              shape: const CircleBorder(),
              onChanged: (_) {
                HapticFeedback.lightImpact();
                controller.planner.toggleTodo(todo.id);
              },
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    todo.title,
                    maxLines: compact ? 1 : 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      decoration: todo.done ? TextDecoration.lineThrough : null,
                      color: todo.done ? colors.textTertiary : null,
                    ),
                  ),
                  if (meta.isNotEmpty)
                    Text(
                      meta.join(' · '),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: overdue ? FontWeight.w700 : FontWeight.w500,
                        color: overdue ? colors.signalDanger : colors.textSecondary,
                      ),
                    ),
                  if (!compact && progress != null) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: progress.$2 == 0 ? 0 : progress.$1 / progress.$2,
                        minHeight: 4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (todo.examId != null) Icon(Icons.auto_awesome_outlined, size: 18, color: colors.statusExam),
        ],
      ),
    );
    if (todo.done) tile = Opacity(opacity: 0.7, child: tile);
    if (compact) return Padding(padding: const EdgeInsets.only(bottom: 6), child: tile);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Dismissible(
        key: ValueKey('todo-${todo.id}'),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          decoration: BoxDecoration(
            color: colors.signalDanger.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(Icons.delete_outline, color: colors.signalDanger),
        ),
        onDismissed: (_) {
          final removed = todo;
          controller.planner.deleteTodo(todo.id);
          ScaffoldMessenger.maybeOf(context)
            ?..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(
              content: Text(l10n.todoDeleted),
              action: SnackBarAction(
                label: l10n.todoUndo,
                onPressed: () => controller.planner.upsertTodo(removed),
              ),
            ));
        },
        child: tile,
      ),
    );
  }
}
