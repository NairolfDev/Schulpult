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

const List<String> _quickPrintReasons = <String>[
  'Krankheit',
  'Arzttermin',
  'Privater Grund',
  'Leer (gestrichelte Linie)',
];
const String _blankReasonChoice = 'Leer (gestrichelte Linie)';

/// Opens the 1-click reason quick-print sheet (or centered dialog on >= 700 px).
Future<void> showQuickPrintExcuseSheet({
  required BuildContext context,
  required AppController controller,
  required List<UntisAbsence> absences,
  Future<void> Function(Uint8List)? onPrintOverride,
  DateTime? issueDate,
}) {
  final isWide = MediaQuery.sizeOf(context).width >= 700;
  if (isWide) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: _QuickPrintExcuseContent(
                controller: controller,
                absences: absences,
                onPrintOverride: onPrintOverride,
                issueDate: issueDate,
                onClose: () => Navigator.of(dialogContext).pop(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final bottomInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
      return SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
          child: SingleChildScrollView(
            child: _QuickPrintExcuseContent(
              controller: controller,
              absences: absences,
              onPrintOverride: onPrintOverride,
              issueDate: issueDate,
              onClose: () => Navigator.of(sheetContext).pop(),
            ),
          ),
        ),
      );
    },
  );
}

class _QuickPrintExcuseContent extends StatefulWidget {
  const _QuickPrintExcuseContent({
    required this.controller,
    required this.absences,
    required this.onClose,
    this.onPrintOverride,
    this.issueDate,
  });

  final AppController controller;
  final List<UntisAbsence> absences;
  final Future<void> Function(Uint8List)? onPrintOverride;
  final DateTime? issueDate;
  final VoidCallback onClose;

  @override
  State<_QuickPrintExcuseContent> createState() =>
      _QuickPrintExcuseContentState();
}

class _QuickPrintExcuseContentState extends State<_QuickPrintExcuseContent> {
  late List<UntisAbsence> _activeAbsences;
  String _selectedChip = _blankReasonChoice;
  final TextEditingController _customReasonController = TextEditingController();
  bool _isPrinting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _activeAbsences = List<UntisAbsence>.from(widget.absences);
  }

  @override
  void dispose() {
    _customReasonController.dispose();
    super.dispose();
  }

  String? _resolveReason() {
    final custom = _customReasonController.text.trim();
    if (custom.isNotEmpty) return custom;
    if (_selectedChip == _blankReasonChoice) return null;
    return _selectedChip;
  }

  Future<void> _handlePrint() async {
    if (_isPrinting) return;
    setState(() {
      _isPrinting = true;
      _errorText = null;
    });

    try {
      final controller = widget.controller;
      final studentName = controller.studentDisplayName.trim().isNotEmpty
          ? controller.studentDisplayName.trim()
          : 'Schüler/in';
      final className = controller.classDisplayName.trim().isNotEmpty
          ? controller.classDisplayName.trim()
          : '-';

      final bytes = await ExcusePdfService.buildExcusePdf(
        studentName: studentName,
        className: className,
        absences: _activeAbsences,
        settings: controller.settings,
        customReason: _resolveReason(),
        issueDate: widget.issueDate,
        username: controller.session?.username,
      );

      if (widget.onPrintOverride != null) {
        await widget.onPrintOverride!(bytes);
      } else {
        await ExcusePdfService.printOrShareExcusePdf(bytes);
      }

      if (mounted) {
        widget.onClose();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorText = 'PDF konnte nicht erstellt werden: $e';
          _isPrinting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final groups = TimetableAnalyzer.groupAbsencesByDay(_activeAbsences);
    final totalHours = groups.fold<int>(0, (sum, g) => sum + g.schoolHours);
    final totalMinutes = groups.fold<int>(0, (sum, g) => sum + g.totalMinutes);
    final formattedDuration =
        '${totalMinutes ~/ 60}:${(totalMinutes % 60).toString().padLeft(2, '0')}';

    final summaryText = groups.isEmpty
        ? 'Leeres Formular · 0 Schulstd. · 0:00'
        : '${groups.length} ${groups.length == 1 ? 'Tag' : 'Tage'} · $totalHours Schulstd. · $formattedDuration';

    final hasAllFallback =
        _activeAbsences.isEmpty && widget.controller.absences.isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Entschuldigung drucken',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.35,
                  color: colors.textPrimary,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Schließen',
              visualDensity: VisualDensity.compact,
              onPressed: _isPrinting ? null : widget.onClose,
              icon: const Icon(Icons.close, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: colors.surfaceNested,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colors.border),
          ),
          child: Text(
            summaryText,
            style: tabularStyle(
              TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: colors.textSecondary,
              ),
            ),
          ),
        ),
        if (hasAllFallback) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _isPrinting
                ? null
                : () {
                    setState(() {
                      _activeAbsences =
                          List<UntisAbsence>.from(widget.controller.absences);
                    });
                  },
            icon: const Icon(Icons.list_alt_outlined, size: 17),
            label: const Text('Alle Abwesenheiten drucken'),
          ),
        ],
        const SizedBox(height: 14),
        Text(
          'ABWESENHEITSGRUND',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final reason in _quickPrintReasons)
              ChoiceChip(
                label: Text(reason),
                selected: _customReasonController.text.trim().isEmpty &&
                    _selectedChip == reason,
                selectedColor: colors.accent.withValues(alpha: 0.14),
                side: BorderSide(
                  color: _customReasonController.text.trim().isEmpty &&
                          _selectedChip == reason
                      ? colors.accent.withValues(alpha: 0.45)
                      : colors.border,
                ),
                labelStyle: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _customReasonController.text.trim().isEmpty &&
                          _selectedChip == reason
                      ? colors.accent
                      : colors.textPrimary,
                ),
                showCheckmark: false,
                onSelected: _isPrinting
                    ? null
                    : (_) {
                        setState(() {
                          _selectedChip = reason;
                          _customReasonController.clear();
                        });
                      },
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _customReasonController,
          enabled: !_isPrinting,
          maxLines: 1,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(
            labelText: 'Eigener Grund (optional)',
            hintText: 'z. B. Facharzttermin',
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (_errorText != null) ...[
          const SizedBox(height: 10),
          Text(
            _errorText!,
            style: TextStyle(fontSize: 12.5, color: colors.signalDanger),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _isPrinting ? null : () => unawaited(_handlePrint()),
          style: FilledButton.styleFrom(
            backgroundColor: colors.accent,
            minimumSize: const Size.fromHeight(46),
          ),
          icon: _isPrinting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.print_outlined, size: 18),
          label: const Text('Entschuldigung drucken'),
        ),
      ],
    );
  }
}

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

    await showQuickPrintExcuseSheet(
      context: context,
      controller: controller,
      absences: targets,
      onPrintOverride: widget.onPrintOverride,
      issueDate: _now,
    );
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
    final openAbsences = absences.where((a) => !a.isExcused).toList(growable: false);
    final openGroups = TimetableAnalyzer.groupAbsencesByDay(openAbsences);
    final openDaysCount = openGroups.length;
    final openSchoolHours =
        openGroups.fold<int>(0, (sum, g) => sum + g.schoolHours);
    final openMinutes =
        openGroups.fold<int>(0, (sum, g) => sum + g.totalMinutes);
    final openDurationText =
        '${openMinutes ~/ 60}:${(openMinutes % 60).toString().padLeft(2, '0')}';

    final filtered = absences.where((a) {
      switch (_filter) {
        case _AbsenceFilter.open:
          return !a.isExcused;
        case _AbsenceFilter.excused:
          return a.isExcused;
        case _AbsenceFilter.all:
          return true;
      }
    }).toList(growable: false);

    final dailyGroups = TimetableAnalyzer.groupAbsencesByDay(filtered)
        .reversed
        .toList(growable: false);
    final selectedDayCount = TimetableAnalyzer.groupAbsencesByDay(
      absences.where((a) => _selectedIds.contains(a.id)).toList(growable: false),
    ).length;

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
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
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
                        value: openDaysCount == 1 ? '1 Tag' : '$openDaysCount Tage',
                        color: openDaysCount > 0
                            ? colors.signalDanger
                            : colors.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      _SummaryCounter(
                        label: 'Schulstd.',
                        value: '$openSchoolHours',
                        color: colors.textPrimary,
                      ),
                      const SizedBox(width: 8),
                      _SummaryCounter(
                        label: 'Fehlstd.',
                        value: openDurationText,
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
                          ),
                          icon: const Icon(Icons.print_outlined, size: 18),
                          label: Text(
                            selectedDayCount > 0
                                ? 'Schnelldruck ($selectedDayCount)'
                                : 'Schnelldruck',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              unawaited(_openReportModal(controller)),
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
                  '$selectedDayCount ${selectedDayCount == 1 ? 'Tag' : 'Tage'} ausgewählt',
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
          if (dailyGroups.isEmpty)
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
                  for (var i = 0; i < dailyGroups.length; i++) ...[
                    if (i > 0)
                      Divider(height: 1, thickness: 1, color: colors.border),
                    _DailyAbsenceTile(
                      group: dailyGroups[i],
                      selected: dailyGroups[i]
                          .items
                          .every((a) => _selectedIds.contains(a.id)),
                      deadline: _earliestOpenDeadline(
                        dailyGroups[i].items,
                        defaultDays: controller.settings.excuseDeadlineDays,
                      ),
                      today: today,
                      onToggle: () {
                        setState(() {
                          final ids = dailyGroups[i]
                              .items
                              .map((a) => a.id)
                              .toList(growable: false);
                          final allSelected =
                              ids.every((id) => _selectedIds.contains(id));
                          if (allSelected) {
                            _selectedIds.removeAll(ids);
                          } else {
                            _selectedIds.addAll(ids);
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

  DateTime? _earliestOpenDeadline(
    List<UntisAbsence> items, {
    required int defaultDays,
  }) {
    DateTime? earliest;
    for (final item in items) {
      if (item.isExcused) continue;
      final dl = TimetableAnalyzer.computeAbsenceDeadline(
        item,
        defaultDays: defaultDays,
      );
      if (earliest == null || dl.isBefore(earliest)) {
        earliest = dl;
      }
    }
    return earliest;
  }
}

class _SummaryCounter extends StatelessWidget {
  const _SummaryCounter({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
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
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tabularStyle(
                TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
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

class _DailyAbsenceTile extends StatelessWidget {
  const _DailyAbsenceTile({
    required this.group,
    required this.selected,
    required this.deadline,
    required this.today,
    required this.onToggle,
  });

  final DailyAbsenceGroup group;
  final bool selected;
  final DateTime? deadline;
  final DateTime today;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dateLabel = _formatFullDate(group.date);
    final durationLabel =
        '${group.schoolHours} Schulstd. · ${group.formattedDuration}';
    final hasReason = group.combinedReason.isNotEmpty;
    final reasonLabel = hasReason ? group.combinedReason : 'Kein Grund';

    String? deadlineLabel;
    Color deadlineColor = colors.textSecondary;
    var deadlineBold = false;
    if (group.anyOpen && deadline != null) {
      final deadlineDay =
          DateTime(deadline!.year, deadline!.month, deadline!.day);
      final isOverdue = deadlineDay.isBefore(today);
      final isSoon = !isOverdue && deadlineDay.difference(today).inDays <= 2;
      deadlineColor = isOverdue
          ? colors.signalDanger
          : (isSoon ? colors.signalChange : colors.textSecondary);
      deadlineBold = isOverdue || isSoon;
      deadlineLabel =
          'Frist: ${_formatFullDate(deadlineDay)}${isOverdue ? ' (überfällig)' : ''}';
    }

    return InkWell(
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 12, 14, 12),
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
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              dateLabel,
                              style: tabularStyle(
                                TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surfaceNested,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: colors.border),
                              ),
                              child: Text(
                                durationLabel,
                                style: tabularStyle(
                                  TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _AbsenceStatusBadge(isExcused: !group.anyOpen),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    reasonLabel,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: hasReason ? FontWeight.w500 : FontWeight.w400,
                      color:
                          hasReason ? colors.textPrimary : colors.textSecondary,
                    ),
                  ),
                  if (deadlineLabel != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      deadlineLabel,
                      style: tabularStyle(
                        TextStyle(
                          fontSize: 12,
                          fontWeight:
                              deadlineBold ? FontWeight.w600 : FontWeight.w500,
                          color: deadlineColor,
                        ),
                      ),
                    ),
                  ],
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
