import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/features/shell/app_shell.dart';
import 'package:units/state/app_controller.dart';

enum _TasksTab {
  exams,
  homeworks,
  classReg,
}

/// Displays exams, homeworks, and class register events in a segmented view.
class TasksScreen extends StatefulWidget {
  const TasksScreen({
    super.key,
    this.controller,
  });

  final AppController? controller;

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  _TasksTab _selectedTab = _TasksTab.exams;

  AppController _resolveController(BuildContext context) {
    return widget.controller ?? AppScope.of(context);
  }

  @override
  Widget build(BuildContext context) {
    final controller = _resolveController(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _buildContent(context, controller),
    );
  }

  Widget _buildContent(BuildContext context, AppController controller) {
    final colors = context.colors;
    final permissionKey = switch (_selectedTab) {
      _TasksTab.exams => 'exams',
      _TasksTab.homeworks => 'homeworks',
      _TasksTab.classReg => 'classreg',
    };
    final permissionNotice = controller.permissionNotices[permissionKey];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Aufgaben',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  if (controller.isLoading)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.accent,
                        ),
                      ),
                    ),
                  IconButton(
                    tooltip: 'Aktualisieren',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed:
                        controller.isLoading ? null : controller.refreshAll,
                    icon: Icon(
                      Icons.refresh,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SegmentedButton<_TasksTab>(
                showSelectedIcon: false,
                style: ButtonStyle(
                  minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
                  tapTargetSize: MaterialTapTargetSize.padded,
                  side: WidgetStatePropertyAll(
                    BorderSide(color: colors.border),
                  ),
                  backgroundColor: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.selected)) {
                      return colors.accent.withValues(alpha: 0.12);
                    }
                    return colors.surface;
                  }),
                  foregroundColor: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.selected)) {
                      return colors.accent;
                    }
                    return colors.textSecondary;
                  }),
                ),
                segments: const [
                  ButtonSegment<_TasksTab>(
                    value: _TasksTab.exams,
                    label: Text('Prüfungen'),
                  ),
                  ButtonSegment<_TasksTab>(
                    value: _TasksTab.homeworks,
                    label: Text('Hausübungen'),
                  ),
                  ButtonSegment<_TasksTab>(
                    value: _TasksTab.classReg,
                    label: Text('Klassenbuch'),
                  ),
                ],
                selected: {_selectedTab},
                onSelectionChanged: (selection) {
                  if (selection.isEmpty) return;
                  setState(() {
                    _selectedTab = selection.first;
                  });
                },
              ),
            ],
          ),
        ),
        Divider(height: 1, thickness: 1, color: colors.border),
        Expanded(
          child: RefreshIndicator(
            onRefresh: controller.refreshAll,
            child: _buildTabBody(context, controller, permissionNotice),
          ),
        ),
      ],
    );
  }

  Widget _buildTabBody(
    BuildContext context,
    AppController controller,
    String? permissionNotice,
  ) {
    final items = switch (_selectedTab) {
      _TasksTab.exams => _sortedExams(controller.exams)
          .map<Widget>((exam) => _ExamCard(exam: exam))
          .toList(growable: false),
      _TasksTab.homeworks => _sortedHomeworks(controller.homeworks)
          .map<Widget>((hw) => _HomeworkCard(homework: hw))
          .toList(growable: false),
      _TasksTab.classReg => _sortedClassRegEvents(controller.classRegEvents)
          .map<Widget>((event) => _ClassRegCard(event: event))
          .toList(growable: false),
    };

    final hasNotice = permissionNotice != null && permissionNotice.isNotEmpty;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        if (hasNotice) ...[
          _PermissionNoticeBanner(message: permissionNotice),
          const SizedBox(height: 12),
        ],
        if (items.isEmpty && !hasNotice)
          _EmptyTasksState(tab: _selectedTab)
        else
          for (var i = 0; i < items.length; i++) ...[
            items[i],
            if (i < items.length - 1) const SizedBox(height: 10),
          ],
      ],
    );
  }
}

List<UntisExam> _sortedExams(List<UntisExam> source) {
  final copy = List<UntisExam>.from(source);
  copy.sort((a, b) {
    final dateCmp = a.date.compareTo(b.date);
    if (dateCmp != 0) return dateCmp;
    final timeCmp = a.startTime.compareTo(b.startTime);
    if (timeCmp != 0) return timeCmp;
    return a.id.compareTo(b.id);
  });
  return copy;
}

List<UntisHomework> _sortedHomeworks(List<UntisHomework> source) {
  final copy = List<UntisHomework>.from(source);
  copy.sort((a, b) {
    final dueCmp = a.dueDate.compareTo(b.dueDate);
    if (dueCmp != 0) return dueCmp;
    final dateCmp = a.date.compareTo(b.date);
    if (dateCmp != 0) return dateCmp;
    return a.id.compareTo(b.id);
  });
  return copy;
}

List<UntisClassRegEvent> _sortedClassRegEvents(
  List<UntisClassRegEvent> source,
) {
  final copy = List<UntisClassRegEvent>.from(source);
  copy.sort((a, b) {
    final dateCmp = a.date.compareTo(b.date);
    if (dateCmp != 0) return dateCmp;
    return a.id.compareTo(b.id);
  });
  return copy;
}

class _ExamCard extends StatelessWidget {
  const _ExamCard({required this.exam});

  final UntisExam exam;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final subjectLabel =
        exam.subject.isNotEmpty ? exam.subject : (exam.name.isNotEmpty ? exam.name : 'Prüfung');
    final dateText = _formatUntisDateDisplay(exam.date);
    final hasTime = exam.startTime > 0 || exam.endTime > 0;
    final timeRange = hasTime
        ? '${formatUntisTime(exam.startTime)}–${formatUntisTime(exam.endTime)}'
        : '';
    final roomsText = exam.rooms.join(', ');
    final teachersText = exam.teachers.join(', ');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _BadgePill(
                  label: subjectLabel,
                  foreground: colors.accent,
                  background: colors.accent.withValues(alpha: 0.12),
                  borderColor: colors.accent.withValues(alpha: 0.28),
                ),
                if (exam.examType.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  _BadgePill(
                    label: exam.examType,
                    foreground: colors.textSecondary,
                    background: colors.surfaceNested,
                    borderColor: colors.border,
                  ),
                ],
                const Spacer(),
                Text(
                  dateText,
                  style: tabularStyle(
                    TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            if (exam.name.isNotEmpty && exam.name != subjectLabel) ...[
              const SizedBox(height: 10),
              Text(
                exam.name,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
            ],
            if (timeRange.isNotEmpty ||
                roomsText.isNotEmpty ||
                teachersText.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  if (timeRange.isNotEmpty)
                    _MetaItem(
                      icon: Icons.schedule_outlined,
                      text: timeRange,
                      isTabular: true,
                    ),
                  if (roomsText.isNotEmpty)
                    _MetaItem(
                      icon: Icons.meeting_room_outlined,
                      text: roomsText,
                    ),
                  if (teachersText.isNotEmpty)
                    _MetaItem(
                      icon: Icons.person_outline,
                      text: teachersText,
                    ),
                ],
              ),
            ],
            if (exam.text.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                exam.text,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HomeworkCard extends StatelessWidget {
  const _HomeworkCard({required this.homework});

  final UntisHomework homework;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final subjectLabel =
        homework.subject.isNotEmpty ? homework.subject : 'Hausübung';
    final statusColor =
        homework.completed ? colors.signalSuccess : colors.signalChange;
    final statusLabel = homework.completed ? '✓ Erledigt' : 'Offen';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _BadgePill(
                  label: subjectLabel,
                  foreground: colors.accent,
                  background: colors.accent.withValues(alpha: 0.12),
                  borderColor: colors.accent.withValues(alpha: 0.28),
                ),
                const Spacer(),
                _BadgePill(
                  label: statusLabel,
                  foreground: statusColor,
                  background: statusColor.withValues(alpha: 0.12),
                  borderColor: statusColor.withValues(alpha: 0.3),
                ),
              ],
            ),
            if (homework.text.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                homework.text,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: colors.textPrimary,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                if (homework.dueDate > 0)
                  _MetaItem(
                    icon: Icons.event_available_outlined,
                    text: 'Fällig: ${_formatUntisDateDisplay(homework.dueDate)}',
                    isTabular: true,
                  ),
                if (homework.date > 0)
                  _MetaItem(
                    icon: Icons.edit_calendar_outlined,
                    text: 'Aufgegeben: ${_formatUntisDateDisplay(homework.date)}',
                    isTabular: true,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ClassRegCard extends StatelessWidget {
  const _ClassRegCard({required this.event});

  final UntisClassRegEvent event;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasCategory = event.category.isNotEmpty;
    final hasSubject = event.subject.isNotEmpty;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (hasSubject) ...[
                  _BadgePill(
                    label: event.subject,
                    foreground: colors.accent,
                    background: colors.accent.withValues(alpha: 0.12),
                    borderColor: colors.accent.withValues(alpha: 0.28),
                  ),
                  const SizedBox(width: 8),
                ],
                if (hasCategory)
                  _BadgePill(
                    label: event.category,
                    foreground: colors.textSecondary,
                    background: colors.surfaceNested,
                    borderColor: colors.border,
                  ),
                const Spacer(),
                if (event.date > 0)
                  Text(
                    _formatUntisDateDisplay(event.date),
                    style: tabularStyle(
                      TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
              ],
            ),
            if (event.text.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                event.text,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: colors.textPrimary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({
    required this.label,
    required this.foreground,
    required this.background,
    required this.borderColor,
  });

  final String label;
  final Color foreground;
  final Color background;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}

class _MetaItem extends StatelessWidget {
  const _MetaItem({
    required this.icon,
    required this.text,
    this.isTabular = false,
  });

  final IconData icon;
  final String text;
  final bool isTabular;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = TextStyle(
      fontSize: 13,
      color: colors.textSecondary,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: colors.textSecondary),
        const SizedBox(width: 5),
        Text(
          text,
          style: isTabular ? tabularStyle(style) : style,
        ),
      ],
    );
  }
}

class _PermissionNoticeBanner extends StatelessWidget {
  const _PermissionNoticeBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.signalChange.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.signalChange.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.lock_outline,
            size: 18,
            color: colors.signalChange,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: colors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyTasksState extends StatelessWidget {
  const _EmptyTasksState({required this.tab});

  final _TasksTab tab;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (icon, title, subtitle) = switch (tab) {
      _TasksTab.exams => (
          Icons.assignment_turned_in_outlined,
          'Keine Prüfungen eingetragen',
          'Für den gewählten Zeitraum liegen keine Prüfungstermine vor.',
        ),
      _TasksTab.homeworks => (
          Icons.checklist_outlined,
          'Keine Hausübungen vorhanden',
          'Aktuell sind keine Hausübungen in WebUntis eingetragen.',
        ),
      _TasksTab.classReg => (
          Icons.menu_book_outlined,
          'Keine Klassenbucheinträge',
          'Im gewählten Zeitraum wurden keine Einträge gefunden.',
        ),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: colors.surfaceNested,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.border),
            ),
            child: Icon(icon, size: 26, color: colors.textSecondary),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: colors.textSecondary,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

String _formatUntisDateDisplay(int yyyymmdd) {
  if (yyyymmdd <= 0) return '–';
  final date = parseUntisDate(yyyymmdd);
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  const weekdays = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
  final weekday = weekdays[date.weekday - 1];
  return '$weekday, $day.$month.${date.year}';
}
