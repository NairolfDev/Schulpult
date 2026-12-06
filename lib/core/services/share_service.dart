import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/l10n/l10n.dart';

/// Thin wrapper around share_plus (download fallback on web/desktop).
abstract final class ShareService {
  static Future<void> text(String text, {String? subject}) =>
      SharePlus.instance.share(ShareParams(text: text, subject: subject));

  static Future<void> bytes(
    Uint8List data, {
    required String name,
    required String mimeType,
    String? subject,
  }) =>
      SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(data, mimeType: mimeType, name: name)],
          fileNameOverrides: [name],
          subject: subject,
          downloadFallbackEnabled: true,
        ),
      );
}

/// Text for sharing an exam (used by the planner and the search).
String examShareText(AppLocalizations l10n, Dates dates, UntisExam exam, String subject) => [
      [subject, if (exam.name.isNotEmpty) exam.name].join(' · '),
      [
        dates.full(parseUntisDate(exam.date)),
        if (exam.startTime > 0) '${formatUntisTime(exam.startTime)}–${formatUntisTime(exam.endTime)}',
        if (exam.rooms.isNotEmpty) l10n.shareRoom(exam.rooms.join(', ')),
      ].join(' · '),
      if (exam.text.isNotEmpty) exam.text,
    ].join('\n');
