import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/planner.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/attachment_chip.dart';
import 'package:units/core/widgets/linkified_text.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';

/// Topic from WebUntis plus the private notes for one lesson (lesson note
/// and subject note). Notes are saved shortly after typing stops.
class LessonPlannerSection extends StatefulWidget {
  const LessonPlannerSection({super.key, required this.lesson, required this.controller});

  final UntisLesson lesson;
  final AppController controller;

  @override
  State<LessonPlannerSection> createState() => _LessonPlannerSectionState();
}

class _LessonPlannerSectionState extends State<LessonPlannerSection> {
  late final Future<LessonExtraInfo?> _info;
  late final TextEditingController _lessonNote;
  late final TextEditingController _subjectNote;
  late final String _lessonKey;
  late final String _subjectKey;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    final planner = widget.controller.planner;
    _lessonKey = NoteKeys.lesson(widget.lesson);
    _subjectKey = NoteKeys.subject(widget.lesson.subjectKey);
    _lessonNote = TextEditingController(text: planner.note(_lessonKey));
    _subjectNote = TextEditingController(text: planner.note(_subjectKey));
    _info = widget.lesson.isCancelled
        ? Future.value(null)
        : widget.controller.lessonExtraInfo(widget.lesson);
  }

  @override
  void dispose() {
    // Saving notifies listeners, which must not happen while the tree is
    // being torn down: save right after this frame instead.
    if (_debounce != null) {
      final lessonText = _lessonNote.text;
      final subjectText = _subjectNote.text;
      _debounce!.cancel();
      scheduleMicrotask(() => _save(lessonText, subjectText));
    }
    _lessonNote.dispose();
    _subjectNote.dispose();
    super.dispose();
  }

  void _changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _flush);
  }

  void _flush() {
    _debounce?.cancel();
    _debounce = null;
    _save(_lessonNote.text, _subjectNote.text);
  }

  void _save(String lessonText, String subjectText) {
    final planner = widget.controller.planner;
    if (planner.note(_lessonKey) != lessonText.trim()) {
      unawaited(planner.setNote(_lessonKey, lessonText));
    }
    if (widget.lesson.subjectKey.isNotEmpty && planner.note(_subjectKey) != subjectText.trim()) {
      unawaited(planner.setNote(_subjectKey, subjectText));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FutureBuilder<LessonExtraInfo?>(
          future: _info,
          builder: (context, snapshot) {
            final info = snapshot.data;
            if (snapshot.connectionState != ConnectionState.done) {
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                    const SizedBox(width: 8),
                    Text(l10n.detailsLoadingTopic, style: theme.textTheme.bodySmall),
                  ],
                ),
              );
            }
            if (info == null || info.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surfaceNested,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (info.topic.isNotEmpty) ...[
                      Text(l10n.detailsTopic, style: theme.textTheme.labelMedium),
                      const SizedBox(height: 2),
                      LinkifiedText(htmlToPlainText(info.topic), style: theme.textTheme.bodyMedium),
                    ],
                    if (info.homework.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(l10n.detailsHomework, style: theme.textTheme.labelMedium),
                      for (final hw in info.homework)
                        LinkifiedText('• ${htmlToPlainText(hw)}', style: theme.textTheme.bodyMedium),
                    ],
                    if (info.notes.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(l10n.detailsLessonNotes, style: theme.textTheme.labelMedium),
                      LinkifiedText(htmlToPlainText(info.notes), style: theme.textTheme.bodyMedium),
                    ],
                    if (info.attachments.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final a in info.attachments)
                            AttachmentChip(attachment: a, fallback: widget.controller.webAppUri()),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _lessonNote,
          minLines: 1,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => _changed(),
          onEditingComplete: _flush,
          decoration: InputDecoration(
            labelText: l10n.notesLesson,
            helperText: l10n.notesHint,
            prefixIcon: const Icon(Icons.sticky_note_2_outlined),
            isDense: true,
          ),
        ),
        if (widget.lesson.subjectKey.isNotEmpty) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _subjectNote,
            minLines: 1,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => _changed(),
            onEditingComplete: _flush,
            decoration: InputDecoration(
              labelText: l10n.notesSubject,
              prefixIcon: const Icon(Icons.bookmark_border),
              isDense: true,
            ),
          ),
        ],
      ],
    );
  }
}
