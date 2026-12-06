import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/ics_export_service.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';

enum _ExportRange { thisWeek, fourWeeks, examsOnly }

/// Asks what to export and shares an `.ics` file.
Future<void> exportCalendar(BuildContext context, AppController controller) async {
  final l10n = context.l10n;
  var range = _ExportRange.thisWeek;
  var includeExams = true;
  var skipCancelled = true;

  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.exportTitle, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(l10n.exportHint, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            RadioGroup<_ExportRange>(
              groupValue: range,
              onChanged: (v) => setState(() => range = v ?? range),
              child: Column(
                children: [
                  RadioListTile(value: _ExportRange.thisWeek, title: Text(l10n.exportThisWeek)),
                  RadioListTile(value: _ExportRange.fourWeeks, title: Text(l10n.exportFourWeeks)),
                  RadioListTile(value: _ExportRange.examsOnly, title: Text(l10n.exportExamsOnly)),
                ],
              ),
            ),
            if (range != _ExportRange.examsOnly) ...[
              SwitchListTile(
                value: includeExams,
                onChanged: (v) => setState(() => includeExams = v),
                title: Text(l10n.exportIncludeExams),
              ),
              SwitchListTile(
                value: skipCancelled,
                onChanged: (v) => setState(() => skipCancelled = v),
                title: Text(l10n.exportSkipCancelled),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(true),
              icon: const Icon(Icons.ios_share),
              label: Text(l10n.exportButton),
            ),
          ],
        ),
      ),
    ),
  );
  if (confirmed != true || !context.mounted) return;

  final lessons = <UntisLesson>[];
  if (range != _ExportRange.examsOnly) {
    final start = controller.selectedWeekStart;
    final weeks = range == _ExportRange.fourWeeks ? 4 : 1;
    for (var i = 0; i < weeks; i++) {
      final monday = DateTime(start.year, start.month, start.day + 7 * i);
      if (!controller.isWeekCached(monday)) await controller.prefetchWeek(monday);
      lessons.addAll(controller.displayLessons(controller.lessonsForWeek(monday)));
    }
  }
  final exams = range == _ExportRange.examsOnly || includeExams
      ? controller.upcomingExams
      : const <UntisExam>[];
  final ics = IcsExportService.build(
    lessons: lessons,
    exams: exams,
    skipCancelled: skipCancelled,
    calendarName: 'Schulpult – ${controller.activeProfile?.schoolLabel ?? ''}'.trim(),
    subjectLongNames: controller.subjectLongNames,
  );
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            utf8.encode(ics),
            mimeType: 'text/calendar',
            name: 'units.ics',
          ),
        ],
        fileNameOverrides: const ['units.ics'],
        subject: l10n.exportTitle,
        downloadFallbackEnabled: true,
      ),
    );
  } catch (e) {
    messenger?.showSnackBar(SnackBar(content: Text(l10n.exportFailed)));
  }
}
