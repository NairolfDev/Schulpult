import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/excuse_pdf_service.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/features/shell/app_shell.dart';
import 'package:units/state/app_controller.dart';

enum _AbsenceFilter { open, excused, all }

/// Absences overview, quick HTL excuse PDF printing, and self-report modal.
class AbsencesScreen extends StatefulWidget {
  const AbsencesScreen({
    super.key,
    this.onPrintOverride,
    this.controller,
    this.nowOverride,
  });

  final Future<void> Function(Uint8List pdfBytes)? onPrintOverride;
  final AppController? controller;
  final DateTime? nowOverride;

  @override
  State<AbsencesScreen> createState() => _AbsencesScreenState();
}

class _AbsencesScreenState extends State<AbsencesScreen> {
  static const _reportReasons = <String>[
    'Krankheit',
    'Arzttermin',
    'Familiärer Grund',
    'Behördentermin',
    'Sonstiges',
  ];

  _AbsenceFilter _filter = _AbsenceFilter.open;
  final Set<int> _selectedIds = <int>{};
  bool _isPrinting = false;
  bool _showEmptyPrintPrompt = false;
  String? _printError;

  DateTime get _now => widget.nowOverride ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_onInjectedControllerChanged);
  }

  @override
  void didUpdateWidget(covariant AbsencesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onInjectedControllerChanged);
      widget.controller?.addListener(_onInjectedControllerChanged);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = widget.controller ?? AppScope.maybeOf(context);
    if (controller != null) {
      _consumeAndSchedulePendingAction(controller);
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onInjectedControllerChanged);
    super.dispose();
  }

  void _onInjectedControllerChanged() {
    final controller = widget.controller;
    if (controller != null && mounted) {
      _consumeAndSchedulePendingAction(controller);
    }
  }

  void _consumeAndSchedulePendingAction(AppController controller) {
    final action = controller.consumePendingAction();
    if (action == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (action == 'quickprint') {
        unawaited(_triggerQuickPrint(controller));
      } else if (action == 'report') {
        unawaited(_openReportModal(controller));
      }
    });
  }

  Future<void> _printAbsences(
    AppController controller,
    List<UntisAbsence> absences, {
    String? customReason,
  }) async {
    setState(() {
      _isPrinting = true;
      _printError = null;
      _showEmptyPrintPrompt = false;
    });

    try {
      final studentName = controller.studentDisplayName.trim().isNotEmpty
          ? controller.studentDisplayName.trim()
          : 'Schüler/in';
      final className = controller.classDisplayName.trim().isNotEmpty
          ? controller.classDisplayName.trim()
          : '-';

      final bytes = await ExcusePdfService.buildExcusePdf(
        studentName: studentName,
        className: className,
        absences: absences,
        settings: controller.settings,
        customReason: customReason,
        issueDate: _now,
      );

      if (widget.onPrintOverride != null) {
        await widget.onPrintOverride!(bytes);
      } else {
        await ExcusePdfService.printOrShareExcusePdf(bytes);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _printError = 'PDF konnte nicht erstellt werden: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isPrinting = false;
        });
      }
    }
  }

  Future<void> _triggerQuickPrint(AppController controller) async {
    final targets = _selectedIds.isNotEmpty
        ? controller.absences
            .where((a) => _selectedIds.contains(a.id))
            .toList(growable: false)
        : controller.openAbsences;

    if (targets.isEmpty) {
      setState(() {
        _showEmptyPrintPrompt = true;
        _printError = null;
      });
      return;
    }

    await _printAbsences(controller, targets);
  }

  Future<void> _openReportModal(AppController controller) async {
    var startDate = DateTime(_now.year, _now.month, _now.day);
    var endDate = startDate;
    var selectedReason = _reportReasons.first;
    final noteController = TextEditingController();
    var isSubmitting = false;
    var permissionBlocked = false;
    String? submitError;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final colors = sheetContext.colors;
            final bottomInset = MediaQuery.viewInsetsOf(sheetContext).bottom;

            Future<void> pickDate({required bool isStart}) async {
              final initial = isStart ? startDate : endDate;
              final first = isStart
                  ? _now.subtract(const Duration(days: 60))
                  : startDate;
              final last = _now.add(const Duration(days: 60));
              final picked = await showDatePicker(
                context: sheetContext,
                initialDate: initial.isBefore(first) ? first : initial,
                firstDate: first,
                lastDate: last,
              );
              if (picked == null) return;
              setSheetState(() {
                if (isStart) {
                  startDate = picked;
                  if (endDate.isBefore(startDate)) {
                    endDate = startDate;
                  }
                } else {
                  endDate = picked;
                }
              });
            }

            Future<void> submit() async {
              if (isSubmitting) return;
              setSheetState(() {
                isSubmitting = true;
                permissionBlocked = false;
                submitError = null;
              });

              try {
                await controller.reportAbsence(
                  start: startDate,
                  end: endDate,
                  reason: selectedReason,
                  note: noteController.text.trim(),
                );
                if (!sheetContext.mounted) return;
                Navigator.of(sheetContext).pop();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Abwesenheit gemeldet')),
                  );
                }
              } on UntisPermissionException {
                if (!sheetContext.mounted) return;
                setSheetState(() {
                  isSubmitting = false;
                  permissionBlocked = true;
                });
              } catch (e) {
                if (!sheetContext.mounted) return;
                setSheetState(() {
                  isSubmitting = false;
                  submitError = e.toString();
                });
              }
            }

            Future<void> printAsExcuse() async {
              final note = noteController.text.trim();
              final synthetic = UntisAbsence(
                id: 0,
                startDate: formatUntisDate(startDate),
                endDate: formatUntisDate(endDate),
                startTime: 800,
                endTime: 1600,
                reason: selectedReason,
                text: note,
                isExcused: false,
              );
              final combinedReason =
                  note.isNotEmpty ? '$selectedReason – $note' : selectedReason;
              if (sheetContext.mounted) {
                Navigator.of(sheetContext).pop();
              }
              await _printAbsences(
                controller,
                [synthetic],
                customReason: combinedReason,
              );
            }

            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Abwesenheit melden',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _DatePickTile(
                              label: 'Von',
                              date: startDate,
                              onTap: () => unawaited(pickDate(isStart: true)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _DatePickTile(
                              label: 'Bis',
                              date: endDate,
                              onTap: () => unawaited(pickDate(isStart: false)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: selectedReason,
                        decoration: const InputDecoration(
                          labelText: 'Grund',
                        ),
                        items: [
                          for (final reason in _reportReasons)
                            DropdownMenuItem<String>(
                              value: reason,
                              child: Text(reason),
                            ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          setSheetState(() {
                            selectedReason = value;
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: noteController,
                        minLines: 2,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Anmerkung (optional)',
                          hintText: 'z. B. Ärztliches Attest folgt',
                        ),
                      ),
                      if (permissionBlocked) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colors.signalChange.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color:
                                  colors.signalChange.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.info_outline,
                                    size: 18,
                                    color: colors.signalChange,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Selbst-Krankmeldung ist an dieser Schule deaktiviert',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: colors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              FilledButton.icon(
                                onPressed: () => unawaited(printAsExcuse()),
                                style: FilledButton.styleFrom(
                                  backgroundColor: colors.accent,
                                ),
                                icon: const Icon(Icons.picture_as_pdf_outlined,
                                    size: 18),
                                label: const Text('Als Entschuldigung drucken'),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (submitError != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          submitError!,
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.signalDanger,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: isSubmitting ? null : () => unawaited(submit()),
                        child: isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Meldung absenden'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    noteController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final injected = widget.controller;
    if (injected != null) {
      return ListenableBuilder(
        listenable: injected,
        builder: (context, _) => _buildContent(context, injected),
      );
    }
    return _buildContent(context, AppScope.of(context));
  }

  Widget _buildContent(BuildContext context, AppController controller) {
    final colors = context.colors;
    final absences = controller.absences;
    final openCount = absences.where((a) => !a.isExcused).length;
    final excusedCount = absences.where((a) => a.isExcused).length;
    final totalCount = absences.length;

    final filtered = absences.where((a) {
      switch (_filter) {
        case _AbsenceFilter.open:
          return !a.isExcused;
        case _AbsenceFilter.excused:
          return a.isExcused;
        case _AbsenceFilter.all:
          return true;
      }
    }).toList()
      ..sort((a, b) {
        final d = b.startDate.compareTo(a.startDate);
        if (d != 0) return d;
        return b.startTime.compareTo(a.startTime);
      });

    final permissionNotice = controller.permissionNotices['absences'];
    final today = DateTime(_now.year, _now.month, _now.day);

    return Scaffold(
      backgroundColor: colors.canvas,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Text(
            'Abwesenheiten',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: colors.textPrimary,
            ),
          ),
          if (permissionNotice != null && permissionNotice.isNotEmpty) ...[
            const SizedBox(height: 12),
            _InlineBanner(
              icon: Icons.lock_outline,
              color: colors.signalChange,
              message: permissionNotice,
            ),
          ],
          if (_printError != null) ...[
            const SizedBox(height: 12),
            _InlineBanner(
              icon: Icons.error_outline,
              color: colors.signalDanger,
              message: _printError!,
            ),
          ],
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _SummaryCounter(
                        label: 'Offen',
                        count: openCount,
                        color: openCount > 0
                            ? colors.signalDanger
                            : colors.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      _SummaryCounter(
                        label: 'Entschuldigt',
                        count: excusedCount,
                        color: colors.signalSuccess,
                      ),
                      const SizedBox(width: 8),
                      _SummaryCounter(
                        label: 'Gesamt',
                        count: totalCount,
                        color: colors.textPrimary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _isPrinting
                              ? null
                              : () => unawaited(_triggerQuickPrint(controller)),
                          style: FilledButton.styleFrom(
                            backgroundColor: colors.accent,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          icon: const Icon(Icons.print_outlined, size: 18),
                          label: Text(
                            _selectedIds.isNotEmpty
                                ? 'Schnelldruck (${_selectedIds.length})'
                                : 'Schnelldruck',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              unawaited(_openReportModal(controller)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          icon: const Icon(Icons.edit_calendar_outlined,
                              size: 18),
                          label: const Text('Melden'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_showEmptyPrintPrompt) ...[
            const SizedBox(height: 12),
            _EmptyPrintPromptCard(
              hasAnyAbsences: absences.isNotEmpty,
              onPrintAll: absences.isEmpty
                  ? null
                  : () => unawaited(_printAbsences(controller, absences)),
              onPrintBlank: () =>
                  unawaited(_printAbsences(controller, const [])),
              onDismiss: () {
                setState(() {
                  _showEmptyPrintPrompt = false;
                });
              },
            ),
          ],
          const SizedBox(height: 12),
          _AbsenceSegmentedBar(
            selected: _filter,
            onChanged: (next) {
              setState(() {
                _filter = next;
              });
            },
          ),
          if (_selectedIds.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  '${_selectedIds.length} ausgewählt',
                  style: tabularStyle(
                    TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _selectedIds.clear();
                    });
                  },
                  child: const Text('Auswahl aufheben'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 28,
                      color: colors.signalSuccess,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      switch (_filter) {
                        _AbsenceFilter.open => 'Keine offenen Abwesenheiten',
                        _AbsenceFilter.excused =>
                          'Keine entschuldigten Abwesenheiten',
                        _AbsenceFilter.all => 'Keine Abwesenheiten vorhanden',
                      },
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Card(
              child: Column(
                children: [
                  for (var i = 0; i < filtered.length; i++) ...[
                    if (i > 0)
                      Divider(height: 1, thickness: 1, color: colors.border),
                    _AbsenceListTile(
                      absence: filtered[i],
                      selected: _selectedIds.contains(filtered[i].id),
                      deadline: TimetableAnalyzer.computeAbsenceDeadline(
                        filtered[i],
                        defaultDays: controller.settings.excuseDeadlineDays,
                      ),
                      today: today,
                      onToggle: () {
                        setState(() {
                          final id = filtered[i].id;
                          if (_selectedIds.contains(id)) {
                            _selectedIds.remove(id);
                          } else {
                            _selectedIds.add(id);
                          }
                          _showEmptyPrintPrompt = false;
                        });
                      },
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SummaryCounter extends StatelessWidget {
  const _SummaryCounter({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: colors.surfaceNested,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$count',
              style: tabularStyle(
                TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyPrintPromptCard extends StatelessWidget {
  const _EmptyPrintPromptCard({
    required this.hasAnyAbsences,
    required this.onPrintAll,
    required this.onPrintBlank,
    required this.onDismiss,
  });

  final bool hasAnyAbsences;
  final VoidCallback? onPrintAll;
  final VoidCallback onPrintBlank;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.signalChange.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, size: 18, color: colors.signalChange),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Keine offenen Abwesenheiten vorhanden',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Schließen',
                visualDensity: VisualDensity.compact,
                onPressed: onDismiss,
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            hasAnyAbsences
                ? 'Wähle einzelne Einträge aus oder drucke alle bzw. ein leeres Formular.'
                : 'Es liegen keine Fehlstunden vor. Du kannst ein leeres Formular drucken.',
            style: TextStyle(
              fontSize: 13,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (hasAnyAbsences)
                OutlinedButton(
                  onPressed: onPrintAll,
                  child: const Text('Alle Abwesenheiten drucken'),
                ),
              FilledButton(
                onPressed: onPrintBlank,
                style: FilledButton.styleFrom(backgroundColor: colors.accent),
                child: const Text('Leeres Formular drucken'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AbsenceSegmentedBar extends StatelessWidget {
  const _AbsenceSegmentedBar({
    required this.selected,
    required this.onChanged,
  });

  final _AbsenceFilter selected;
  final ValueChanged<_AbsenceFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    Widget segment(_AbsenceFilter mode, String label) {
      final isSelected = selected == mode;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => onChanged(mode),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            decoration: BoxDecoration(
              color: isSelected ? colors.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: isSelected
                  ? Border.all(color: colors.border)
                  : Border.all(color: Colors.transparent),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                color: isSelected ? colors.accent : colors.textSecondary,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceNested,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          segment(_AbsenceFilter.open, 'Offen'),
          segment(_AbsenceFilter.excused, 'Entschuldigt'),
          segment(_AbsenceFilter.all, 'Alle'),
        ],
      ),
    );
  }
}

class _AbsenceListTile extends StatelessWidget {
  const _AbsenceListTile({
    required this.absence,
    required this.selected,
    required this.deadline,
    required this.today,
    required this.onToggle,
  });

  final UntisAbsence absence;
  final bool selected;
  final DateTime deadline;
  final DateTime today;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dateText = _formatAbsenceDateRange(absence);
    final timeText =
        '${formatUntisTime(absence.startTime)}–${formatUntisTime(absence.endTime)}';
    final title = absence.reason.trim().isNotEmpty
        ? absence.reason.trim()
        : (absence.text.trim().isNotEmpty
            ? absence.text.trim()
            : 'Abwesenheit');
    final note = absence.text.trim();
    final showNote = note.isNotEmpty && note != title;

    final deadlineDay = DateTime(deadline.year, deadline.month, deadline.day);
    final isOverdue = !absence.isExcused && deadlineDay.isBefore(today);
    final isSoon =
        !absence.isExcused && !isOverdue && deadlineDay.difference(today).inDays <= 2;
    final deadlineColor = isOverdue
        ? colors.signalDanger
        : (isSoon ? colors.signalChange : colors.textSecondary);
    final deadlineLabel =
        'Frist: ${_formatFullDate(deadlineDay)}${isOverdue ? ' (überfällig)' : ''}';

    return InkWell(
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 10, 14, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: selected,
              onChanged: (_) => onToggle(),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _AbsenceStatusBadge(isExcused: absence.isExcused),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$dateText · $timeText',
                    style: tabularStyle(
                      TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                  if (showNote) ...[
                    const SizedBox(height: 2),
                    Text(
                      note,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    deadlineLabel,
                    style: tabularStyle(
                      TextStyle(
                        fontSize: 12,
                        fontWeight: isOverdue || isSoon
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: deadlineColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AbsenceStatusBadge extends StatelessWidget {
  const _AbsenceStatusBadge({required this.isExcused});

  final bool isExcused;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = isExcused ? colors.signalSuccess : colors.signalDanger;
    final label = isExcused ? '✓ Entschuldigt' : '× Offen';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _DatePickTile extends StatelessWidget {
  const _DatePickTile({
    required this.label,
    required this.date,
    required this.onTap,
  });

  final String label;
  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colors.surfaceNested,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              _formatFullDate(date),
              style: tabularStyle(
                TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineBanner extends StatelessWidget {
  const _InlineBanner({
    required this.icon,
    required this.color,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: colors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatFullDate(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day.$month.${date.year}';
}

String _formatAbsenceDateRange(UntisAbsence absence) {
  final start = parseUntisDate(absence.startDate);
  final end =
      parseUntisDate(absence.endDate > 0 ? absence.endDate : absence.startDate);
  final s = _formatFullDate(start);
  final e = _formatFullDate(end);
  return s == e ? s : '$s – $e';
}
