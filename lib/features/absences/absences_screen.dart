import 'dart:async';
import 'dart:typed_data';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/absence_stats.dart';
import 'package:units/core/services/excuse_pdf_service.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/features/absences/absence_gauge.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/state/app_scope.dart';

typedef PdfPrinter = Future<void> Function(Uint8List bytes);

enum _Filter { open, excused, all }

/// Reasons offered in the quick print sheet. The PDF text stays German.
enum _Reason {
  illness('Krankheit'),
  doctor('Arzttermin'),
  private('Privater Grund'),
  blank('');

  const _Reason(this.pdfText);
  final String pdfText;

  String label(AppLocalizations l10n) => switch (this) {
        _Reason.illness => l10n.absencesReasonIllness,
        _Reason.doctor => l10n.absencesReasonDoctor,
        _Reason.private => l10n.absencesReasonPrivate,
        _Reason.blank => l10n.absencesReasonBlank,
      };
}

/// Unexcused hours with a severity gauge, the absence list, excuse printing
/// and self-reporting.
class AbsencesScreen extends StatefulWidget {
  const AbsencesScreen({super.key, this.onPrintOverride});

  /// Replaces the system print dialog (tests).
  final PdfPrinter? onPrintOverride;

  @override
  State<AbsencesScreen> createState() => _AbsencesScreenState();
}

class _AbsencesScreenState extends State<AbsencesScreen> {
  _Filter _filter = _Filter.open;
  bool _handlingAction = false;

  void _handlePendingAction(AppController controller) {
    final action = controller.pendingAction;
    if (_handlingAction || (action != 'quickprint' && action != 'report')) return;
    _handlingAction = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final consumed = controller.consumePendingAction();
      if (!mounted) return;
      if (consumed == 'quickprint') {
        await showQuickPrintExcuseSheet(
          context,
          absences: controller.openAbsences,
          onPrintOverride: widget.onPrintOverride,
        );
      } else if (consumed == 'report') {
        await _openReport(controller);
      }
      _handlingAction = false;
      if (mounted) GoRouter.maybeOf(context)?.go('/absences');
    });
  }

  Future<void> _openReport(AppController controller) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        constraints: const BoxConstraints(maxWidth: 560),
        builder: (_) => _ReportSheet(onPrintOverride: widget.onPrintOverride),
      );

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    _handlePendingAction(controller);
    final l10n = context.l10n;
    final summary = controller.absenceSummary;
    final issue = controller.issueFor(AppModules.absences);
    final grid = controller.masterData.timegrid;
    final year = controller.schoolYear;
    final inYear = controller.absences.where((a) => a.startDate >= year.startDate).toList();
    final filtered = switch (_filter) {
      _Filter.open => inYear.where((a) => !a.isExcused).toList(),
      _Filter.excused => inYear.where((a) => a.isExcused).toList(),
      _Filter.all => inYear,
    };
    final groups = TimetableAnalyzer.groupAbsencesByDay(filtered).reversed.toList();
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;
    // Big windows: one table instead of a card per day.
    final table = width >= 1500;
    final profile = controller.activeProfile;
    final missingTeacher = profile != null && !profile.isDemo && profile.effectiveClassTeacher.isEmpty;

    final hero = _HeroCard(
      summary: summary,
      yearLabel: year.name.isNotEmpty ? year.name : '${year.start.year}/${year.end.year % 100}',
      onExcuse: () => showQuickPrintExcuseSheet(
        context,
        absences: controller.openAbsences,
        onPrintOverride: widget.onPrintOverride,
      ),
    );

    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<_Filter>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: _Filter.open, label: Text(l10n.absencesFilterOpen)),
            ButtonSegment(value: _Filter.excused, label: Text(l10n.absencesFilterExcused)),
            ButtonSegment(value: _Filter.all, label: Text(l10n.absencesFilterAll)),
          ],
          selected: {_filter},
          onSelectionChanged: (s) => setState(() => _filter = s.first),
        ),
        const SizedBox(height: 12),
        if (groups.isEmpty)
          EmptyState(
            icon: Icons.event_available_outlined,
            title: _filter == _Filter.open ? l10n.absencesEmptyOpen : l10n.absencesEmpty,
            message: _filter == _Filter.open ? null : l10n.absencesEmptyHint,
            compact: true,
          )
        else if (table)
          SectionCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _TableHeader(),
                for (final group in groups) ...[
                  const Divider(height: 1),
                  _DayTile(
                    table: true,
                    group: group,
                    hours: grid.isEmpty
                        ? group.schoolHours
                        : group.items.fold<int>(0, (s, a) => s + AbsenceStats.lessonUnits(a, grid)),
                    deadlineDays: controller.settings.excuseDeadlineDays,
                    now: controller.now,
                    onPrint: () => showQuickPrintExcuseSheet(
                      context,
                      absences: group.items,
                      onPrintOverride: widget.onPrintOverride,
                    ),
                  ),
                ],
              ],
            ),
          )
        else
          for (final group in groups)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _DayTile(
                group: group,
                hours: grid.isEmpty
                    ? group.schoolHours
                    : group.items.fold<int>(0, (s, a) => s + AbsenceStats.lessonUnits(a, grid)),
                deadlineDays: controller.settings.excuseDeadlineDays,
                now: controller.now,
                onPrint: () => showQuickPrintExcuseSheet(
                  context,
                  absences: group.items,
                  onPrintOverride: widget.onPrintOverride,
                ),
              ),
            ),
      ],
    );

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: controller.refreshAll,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            ContentWidth(
              maxWidth: table ? 1500 : 1100,
              child: PageHeader(
                title: l10n.absencesTitle,
                subtitle: l10n.absencesSchoolYear(
                  year.name.isNotEmpty ? year.name : '${year.start.year}/${year.end.year}',
                ),
                actions: [
                  if (issue?.kind != ModuleIssueKind.forbidden)
                    IconButton(
                      tooltip: l10n.absencesReport,
                      icon: const Icon(Icons.edit_calendar_outlined),
                      onPressed: () => _openReport(controller),
                    ),
                  IconButton(
                    tooltip: l10n.absencesPrint,
                    icon: const Icon(Icons.print_outlined),
                    onPressed: () => showQuickPrintExcuseSheet(
                      context,
                      absences: controller.openAbsences,
                      onPrintOverride: widget.onPrintOverride,
                    ),
                  ),
                ],
              ),
            ),
            ContentWidth(
              maxWidth: table ? 1500 : 1100,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (issue != null) ...[
                      ModuleIssueNotice(issue: issue, onRetry: controller.refreshAll),
                      const SizedBox(height: 12),
                    ],
                    if (summary.severity.isWarning) ...[
                      AbsenceWarningBanner(
                        summary: summary,
                        onExcuse: () => showQuickPrintExcuseSheet(
                          context,
                          absences: controller.openAbsences,
                          onPrintOverride: widget.onPrintOverride,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (missingTeacher) ...[
                      _MissingTeacherCard(onTap: () => context.go('/settings')),
                      const SizedBox(height: 12),
                    ],
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: 360, child: hero),
                          const SizedBox(width: 16),
                          Expanded(child: list),
                        ],
                      )
                    else ...[
                      hero,
                      const SizedBox(height: 16),
                      list,
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.summary, required this.yearLabel, required this.onExcuse});

  final AbsenceSummary summary;
  final String yearLabel;
  final VoidCallback onExcuse;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final severity = summary.severity;

    Widget stat(String value, String label) => Expanded(
          child: Column(
            children: [
              Text(
                value,
                style: tabularStyle(TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                )),
              ),
              Text(label, style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
            ],
          ),
        );

    return SectionCard(
      borderColor: severity.isWarning ? severity.color : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: AbsenceGauge(summary: summary, size: 168)),
          const SizedBox(height: 8),
          Text(
            l10n.absencesUnexcusedTitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            absenceLevelText(l10n, summary),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: severity.isWarning ? severity.color : colors.textSecondary,
              fontWeight: severity.isWarning ? FontWeight.w700 : null,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              stat('${summary.unexcusedHours}', l10n.absencesUnexcusedTitle),
              stat('${summary.excusedHours}', l10n.absencesExcused),
              stat('${summary.openEntries}', l10n.absencesFilterOpen),
            ],
          ),
          if (summary.unexcusedHours > 0) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              style: severity.isWarning
                  ? FilledButton.styleFrom(backgroundColor: severity.color)
                  : null,
              onPressed: onExcuse,
              icon: const Icon(Icons.print_outlined),
              label: Text(l10n.absencesExcuseNow),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            l10n.absencesSettingsHint,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: colors.textTertiary),
          ),
        ],
      ),
    );
  }
}

class _MissingTeacherCard extends StatelessWidget {
  const _MissingTeacherCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      color: colors.signalChange.withValues(alpha: 0.08),
      borderColor: colors.signalChange.withValues(alpha: 0.4),
      child: Row(
        children: [
          Icon(Icons.person_search_outlined, color: colors.signalChange),
          const SizedBox(width: 10),
          Expanded(child: Text(l10n.absencesMissingTeacher, style: const TextStyle(fontSize: 13))),
          TextButton(onPressed: onTap, child: Text(l10n.absencesMissingTeacherAction)),
        ],
      ),
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({
    required this.group,
    required this.hours,
    required this.deadlineDays,
    required this.now,
    required this.onPrint,
    this.table = false,
  });

  /// A row of the wide-window table instead of a card.
  final bool table;
  final DailyAbsenceGroup group;
  final int hours;
  final int deadlineDays;
  final DateTime now;
  final VoidCallback onPrint;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final dates = Dates.of(context);
    final open = group.anyOpen;
    final today = DateTime(now.year, now.month, now.day);
    final deadline = group.openDeadline(defaultDays: deadlineDays);
    final daysLeft = deadline == null ? 0 : deadline.difference(today).inDays;
    final overdue = open && daysLeft < 0;
    final statusColor = open ? (overdue ? colors.signalDanger : colors.signalChange) : colors.signalSuccess;
    final times = group.items
        .map((a) => '${formatUntisTime(a.startTime)}–${formatUntisTime(a.endTime)}')
        .toSet()
        .join(', ');

    if (table) {
      final deadlineText = !open
          ? null
          : overdue
              ? l10n.absencesDeadlinePassed(dates.medium(deadline!))
              : l10n.absencesDeadlineIn(daysLeft);
      final reason = [
        if (group.combinedReason.isNotEmpty) group.combinedReason,
        if (group.excuseStatuses.isNotEmpty) group.excuseStatuses,
      ].join(' · ');
      return _TableRow(
        date: Row(
          children: [
            Container(
              width: 4,
              height: 28,
              decoration: BoxDecoration(color: statusColor, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(width: 10),
            Flexible(child: Text(dates.medium(group.date), style: theme.textTheme.titleSmall)),
          ],
        ),
        lessons: Text(l10n.absencesHoursUnit(hours), style: tabularStyle(theme.textTheme.bodyMedium!)),
        time: Text(times, style: tabularStyle(theme.textTheme.bodyMedium!)),
        reason: Text(reason, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
        status: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Pill(
              label: open ? l10n.absencesStatusOpen : l10n.absencesStatusExcused,
              color: statusColor,
              dense: true,
            ),
            if (deadlineText != null)
              Text(
                deadlineText,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: overdue ? colors.signalDanger : colors.textTertiary,
                ),
              ),
          ],
        ),
        action: open
            ? IconButton(tooltip: l10n.absencesPrintDay, onPressed: onPrint, icon: const Icon(Icons.print_outlined))
            : null,
      );
    }

    return SectionCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      child: Row(
        children: [
          DateBadge(date: group.date, color: statusColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        dates.medium(group.date),
                        style: theme.textTheme.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Pill(
                      label: open ? l10n.absencesStatusOpen : l10n.absencesStatusExcused,
                      color: statusColor,
                      dense: true,
                    ),
                  ],
                ),
                Text(
                  [
                    l10n.absencesHoursUnit(hours),
                    times,
                    if (group.combinedReason.isNotEmpty) group.combinedReason,
                    if (group.excuseStatuses.isNotEmpty) group.excuseStatuses,
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
                if (open)
                  Text(
                    overdue
                        ? l10n.absencesDeadlinePassed(dates.medium(deadline!))
                        : l10n.absencesDeadlineIn(daysLeft),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: overdue ? colors.signalDanger : colors.textTertiary,
                    ),
                  ),
              ],
            ),
          ),
          if (open)
            IconButton(
              tooltip: l10n.absencesPrintDay,
              onPressed: onPrint,
              icon: const Icon(Icons.print_outlined),
            ),
        ],
      ),
    );
  }
}

/// Column layout shared by the table header and its rows.
class _TableRow extends StatelessWidget {
  const _TableRow({
    required this.date,
    required this.lessons,
    required this.time,
    required this.reason,
    required this.status,
    this.action,
  });

  final Widget date;
  final Widget lessons;
  final Widget time;
  final Widget reason;
  final Widget status;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      child: Row(
        children: [
          SizedBox(width: 170, child: date),
          SizedBox(width: 80, child: lessons),
          Expanded(flex: 2, child: time),
          const SizedBox(width: 12),
          Expanded(flex: 3, child: reason),
          const SizedBox(width: 12),
          SizedBox(width: 190, child: status),
          SizedBox(width: 48, child: action),
        ],
      ),
    );
  }
}

class _TableHeader extends StatelessWidget {
  const _TableHeader();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(color: context.colors.textTertiary);
    Widget label(String text) => Text(text, style: style);
    return _TableRow(
      date: Padding(padding: const EdgeInsets.only(left: 14), child: label(l10n.absencesColDate)),
      lessons: label(l10n.absencesColLessons),
      time: label(l10n.absencesColTime),
      reason: label(l10n.absencesColReason),
      status: label(l10n.absencesColStatus),
    );
  }
}

// -----------------------------------------------------------------------------
// Quick print
// -----------------------------------------------------------------------------

/// One-tap excuse note: pick a reason and print. A dialog on wide windows,
/// a bottom sheet on phones.
Future<void> showQuickPrintExcuseSheet(
  BuildContext context, {
  required List<UntisAbsence> absences,
  PdfPrinter? onPrintOverride,
  String? presetReason,
}) {
  final content = _QuickPrintContent(
    absences: absences,
    onPrintOverride: onPrintOverride,
    presetReason: presetReason,
  );
  return showAdaptiveSheet<void>(
    context: context,
    breakpoint: 700,
    maxWidth: 480,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: content,
      ),
    ),
  );
}

class _QuickPrintContent extends StatefulWidget {
  const _QuickPrintContent({required this.absences, this.onPrintOverride, this.presetReason});

  final List<UntisAbsence> absences;
  final PdfPrinter? onPrintOverride;
  final String? presetReason;

  @override
  State<_QuickPrintContent> createState() => _QuickPrintContentState();
}

class _QuickPrintContentState extends State<_QuickPrintContent> {
  late List<UntisAbsence> _absences = List.of(widget.absences);
  _Reason _reason = _Reason.blank;
  late final TextEditingController _custom = TextEditingController(text: widget.presetReason ?? '');
  bool _printing = false;
  Object? _error;

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  Future<void> _print() async {
    final controller = AppScope.read(context);
    final profile = controller.activeProfile;
    if (profile == null || _printing) return;
    setState(() {
      _printing = true;
      _error = null;
    });
    try {
      final custom = _custom.text.trim();
      final reason = custom.isNotEmpty ? custom : _reason.pdfText;
      final now = controller.now;
      final bytes = await ExcusePdfService.buildExcusePdf(
        profile: profile,
        className: controller.classDisplayName.isNotEmpty ? controller.classDisplayName : '-',
        absences: _absences,
        timegrid: controller.masterData.timegrid,
        schoolYear: controller.schoolYear,
        customReason: reason.isEmpty ? null : reason,
        issueDate: now,
      );
      if (widget.onPrintOverride != null) {
        await widget.onPrintOverride!(bytes);
      } else {
        await ExcusePdfService.printOrShareExcusePdf(
          bytes,
          filename: ExcusePdfService.fileNameFor(profile, now),
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _printing = false;
          _error = e;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final grid = controller.masterData.timegrid;
    final groups = TimetableAnalyzer.groupAbsencesByDay(_absences);
    final hours = grid.isEmpty
        ? groups.fold<int>(0, (s, g) => s + g.schoolHours)
        : _absences.fold<int>(0, (s, a) => s + AbsenceStats.lessonUnits(a, grid));
    final customActive = _custom.text.trim().isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.print_outlined, color: colors.accent),
            const SizedBox(width: 10),
            Expanded(child: Text(l10n.absencesPrint, style: theme.textTheme.titleLarge)),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: colors.surfaceNested,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            groups.isEmpty ? l10n.absencesPrintEmptyForm : l10n.absencesPrintSummary(groups.length, hours),
            style: tabularStyle(TextStyle(fontWeight: FontWeight.w600, color: colors.textSecondary)),
          ),
        ),
        if (_absences.isEmpty && controller.absences.isNotEmpty) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _printing ? null : () => setState(() => _absences = List.of(controller.absences)),
            icon: const Icon(Icons.list_alt_outlined, size: 18),
            label: Text(l10n.absencesPrintAll),
          ),
        ],
        const SizedBox(height: 16),
        Text(l10n.absencesPrintReasonTitle, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final reason in _Reason.values)
              ChoiceChip(
                label: Text(reason.label(l10n)),
                selected: !customActive && _reason == reason,
                showCheckmark: false,
                onSelected: _printing
                    ? null
                    : (_) => setState(() {
                          _reason = reason;
                          _custom.clear();
                        }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _custom,
          enabled: !_printing,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: l10n.absencesReasonCustom,
            hintText: l10n.absencesReasonCustomHint,
          ),
        ),
        if (context.localeTag != 'de') ...[
          const SizedBox(height: 8),
          Text(l10n.absencesPrintPdfNote, style: TextStyle(fontSize: 12, color: colors.textTertiary)),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          ErrorNotice(error: _error!, prefix: l10n.absencesPrintFailedShort),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _printing ? null : () => unawaited(_print()),
          icon: _printing
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.print_outlined),
          label: Text(l10n.absencesPrint),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Report
// -----------------------------------------------------------------------------

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({this.onPrintOverride});

  final PdfPrinter? onPrintOverride;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  late DateTime _start;
  late DateTime _end;
  _Reason _reason = _Reason.illness;
  final _note = TextEditingController();
  bool _wholeDay = true;
  TimeOfDay _from = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _to = const TimeOfDay(hour: 12, minute: 0);
  bool _submitting = false;
  bool _forbidden = false;
  Object? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final now = AppScope.read(context).now;
    _start = DateTime(now.year, now.month, now.day);
    _end = _start;
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  String get _reasonText {
    final base = _reason == _Reason.blank ? '' : _reason.pdfText;
    final note = _note.text.trim();
    if (base.isEmpty) return note;
    return note.isEmpty ? base : '$base – $note';
  }

  Future<void> _pick({required bool start}) async {
    final now = AppScope.read(context).now;
    final first = start ? now.subtract(const Duration(days: 60)) : _start;
    final picked = await showDatePicker(
      context: context,
      initialDate: (start ? _start : _end).isBefore(first) ? first : (start ? _start : _end),
      firstDate: first,
      lastDate: now.add(const Duration(days: 60)),
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _start = picked;
        if (_end.isBefore(_start)) _end = _start;
      } else {
        _end = picked;
      }
    });
  }

  Future<void> _submit() async {
    final controller = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    setState(() {
      _submitting = true;
      _error = null;
      _forbidden = false;
    });
    try {
      await controller.reportAbsence(
        start: _at(_start, _from),
        end: _at(_end, _to),
        reason: _reason == _Reason.blank ? _Reason.illness.pdfText : _reason.pdfText,
        note: _note.text.trim(),
        wholeDay: _wholeDay,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text(l10n.absencesReportSent)));
    } on UntisPermissionException {
      if (mounted) setState(() => _forbidden = true);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  static DateTime _at(DateTime day, TimeOfDay time) =>
      DateTime(day.year, day.month, day.day, time.hour, time.minute);

  Future<void> _pickTime({required bool from}) async {
    final picked = await showTimePicker(context: context, initialTime: from ? _from : _to);
    if (picked == null) return;
    setState(() {
      if (from) {
        _from = picked;
        if (_to.hour * 60 + _to.minute <= picked.hour * 60 + picked.minute) {
          _to = TimeOfDay(hour: (picked.hour + 1).clamp(0, 23), minute: picked.minute);
        }
      } else {
        _to = picked;
      }
    });
  }

  Future<void> _printInstead() async {
    final synthetic = UntisAbsence(
      id: 0,
      startDate: formatUntisDate(_start),
      endDate: formatUntisDate(_end),
      startTime: _wholeDay ? 800 : _from.hour * 100 + _from.minute,
      endTime: _wholeDay ? 1600 : _to.hour * 100 + _to.minute,
      reason: _reasonText,
      text: _note.text.trim(),
      isExcused: false,
    );
    final reason = _reasonText;
    final navigator = Navigator.of(context);
    final parent = navigator.context;
    navigator.pop();
    if (!parent.mounted) return;
    await showQuickPrintExcuseSheet(
      parent,
      absences: [synthetic],
      onPrintOverride: widget.onPrintOverride,
      presetReason: reason,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final dates = Dates.of(context);

    Widget dateButton(String label, DateTime date, bool start) => Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              alignment: Alignment.centerLeft,
            ),
            onPressed: _submitting ? null : () => _pick(start: start),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 11, color: colors.textTertiary)),
                Text(dates.medium(date), style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.absencesReport, style: theme.textTheme.titleLarge),
            const SizedBox(height: 14),
            Row(
              children: [
                dateButton(l10n.absencesReportFrom, _start, true),
                const SizedBox(width: 10),
                dateButton(l10n.absencesReportTo, _end, false),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.absencesReportWholeDay),
              value: _wholeDay,
              onChanged: _submitting ? null : (v) => setState(() => _wholeDay = v),
            ),
            if (!_wholeDay)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _submitting ? null : () => _pickTime(from: true),
                      icon: const Icon(Icons.schedule, size: 18),
                      label: Text('${l10n.absencesReportFromTime} ${_from.format(context)}'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _submitting ? null : () => _pickTime(from: false),
                      icon: const Icon(Icons.schedule, size: 18),
                      label: Text('${l10n.absencesReportToTime} ${_to.format(context)}'),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 14),
            Text(l10n.absencesReportReason, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final reason in _Reason.values.where((r) => r != _Reason.blank))
                  ChoiceChip(
                    label: Text(reason.label(l10n)),
                    selected: _reason == reason,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _reason = reason),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              decoration: InputDecoration(labelText: l10n.absencesReportNote),
            ),
            if (_forbidden) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.signalChange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(l10n.absencesReportForbidden),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              ErrorNotice(error: _error!),
            ],
            const SizedBox(height: 16),
            if (!_forbidden)
              FilledButton.icon(
                onPressed: _submitting ? null : _submit,
                icon: _submitting
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send_outlined),
                label: Text(l10n.absencesReportSubmit),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _submitting ? null : _printInstead,
              icon: const Icon(Icons.print_outlined),
              label: Text(l10n.absencesReportPrintInstead),
            ),
          ],
        ),
      ),
    );
  }
}
