import 'dart:async';

import 'package:in_app_update/in_app_update.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/services/desktop_window.dart';
import 'package:units/core/services/update_service.dart';
import 'package:units/l10n/l10n.dart';
import 'package:url_launcher/url_launcher.dart';

/// Result of an update check, for the manual "check now" button.
enum UpdateCheckOutcome { updateShown, upToDate, unavailable, failed }

/// Runs the update check and, when a newer version exists, asks the user.
///
/// * GitHub builds: compares with the latest GitHub release and offers the
///   download for this platform (APK, setup, DMG, archive or release page).
/// * Google Play builds (`UNITS_CHANNEL=play`): Play's own in-app update flow.
class UpdatePrompter {
  UpdatePrompter({UpdateService? service, Future<SharedPreferences>? prefs})
    : _service = service ?? UpdateService(),
      _prefs = prefs ?? SharedPreferences.getInstance();

  static const lastCheckKey = 'units_update_last_check';
  static const skippedVersionKey = 'units_update_skipped_version';

  /// Automatic checks happen at most this often.
  static const interval = Duration(hours: 12);

  final UpdateService _service;
  final Future<SharedPreferences> _prefs;
  bool _running = false;

  /// Automatic check (start, every 30 minutes on desktops, window opened);
  /// quiet unless there is an update. Not while the window sits in the tray:
  /// nobody would see the dialog.
  Future<void> checkOnStart(
    BuildContext Function() context, {
    DateTime? now,
  }) async {
    if (!DesktopWindow.visible.value) return;
    final clock = now ?? DateTime.now();
    final prefs = await _prefs;
    final last = DateTime.tryParse(prefs.getString(lastCheckKey) ?? '');
    if (last != null && clock.difference(last) < interval) return;
    await prefs.setString(lastCheckKey, clock.toIso8601String());
    await _run(context, manual: false);
  }

  /// "Check for updates" in the settings: always checks, reports the result.
  Future<UpdateCheckOutcome> checkNow(BuildContext Function() context) =>
      _run(context, manual: true);

  Future<UpdateCheckOutcome> _run(
    BuildContext Function() context, {
    required bool manual,
  }) async {
    if (_running) return UpdateCheckOutcome.unavailable;
    _running = true;
    try {
      if (UpdateChannel.current == UpdateChannel.play) {
        return await _runPlay(manual: manual);
      }
      final installed = await UpdateService.installedVersion();
      final UpdateInfo? update;
      try {
        update = await _service.check(currentVersion: installed);
      } catch (_) {
        return UpdateCheckOutcome.failed;
      }
      if (update == null) return UpdateCheckOutcome.upToDate;

      final prefs = await _prefs;
      final skipped = prefs.getString(skippedVersionKey);
      if (!manual && skipped == update.release.version.toString()) {
        return UpdateCheckOutcome.upToDate;
      }
      final ctx = context();
      if (!ctx.mounted) return UpdateCheckOutcome.unavailable;
      final choice = await showUpdateDialog(ctx, update);
      switch (choice) {
        case UpdateChoice.update:
          await launchUrl(
            update.downloadUrl,
            mode: LaunchMode.externalApplication,
          );
        case UpdateChoice.skip:
          await prefs.setString(
            skippedVersionKey,
            update.release.version.toString(),
          );
        case UpdateChoice.later || null:
          break;
      }
      return UpdateCheckOutcome.updateShown;
    } finally {
      _running = false;
    }
  }

  Future<UpdateCheckOutcome> _runPlay({required bool manual}) async {
    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.updateAvailability != UpdateAvailability.updateAvailable) {
        return UpdateCheckOutcome.upToDate;
      }
      if (info.immediateUpdateAllowed) {
        await InAppUpdate.performImmediateUpdate();
      } else if (info.flexibleUpdateAllowed) {
        await InAppUpdate.startFlexibleUpdate();
        await InAppUpdate.completeFlexibleUpdate();
      }
      return UpdateCheckOutcome.updateShown;
    } catch (_) {
      // Not installed from Google Play (e.g. sideloaded test build).
      return manual
          ? UpdateCheckOutcome.failed
          : UpdateCheckOutcome.unavailable;
    }
  }
}

enum UpdateChoice { update, later, skip }

/// "Update available" dialog with release notes and a platform hint.
Future<UpdateChoice?> showUpdateDialog(
  BuildContext context,
  UpdateInfo update,
) {
  final l10n = context.l10n;
  final theme = Theme.of(context);
  final notes = UpdateService.shortNotes(update.release.notes);
  final hint = switch (UpdatePlatform.current) {
    UpdatePlatform.android => l10n.updateHintAndroid,
    UpdatePlatform.windows => l10n.updateHintWindows,
    UpdatePlatform.macos => l10n.updateHintMacos,
    UpdatePlatform.linux => l10n.updateHintLinux,
    UpdatePlatform.ios => l10n.updateHintIos,
    UpdatePlatform.unsupported => '',
  };

  return showDialog<UpdateChoice>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.system_update_rounded),
      title: Text(l10n.updateTitle),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 360),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.updateBody(
                  update.release.version.toString(),
                  update.current.toString(),
                ),
              ),
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(l10n.updateWhatsNew, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(notes, style: theme.textTheme.bodySmall),
              ],
              if (hint.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  hint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actionsOverflowButtonSpacing: 4,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(UpdateChoice.skip),
          child: Text(l10n.updateSkip),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(UpdateChoice.later),
          child: Text(l10n.updateLater),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(UpdateChoice.update),
          child: Text(l10n.updateNow),
        ),
      ],
    ),
  );
}
