import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/services/watch_sync_service.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/l10n/l10n.dart';

/// Offers the Wear OS app while a connected watch does not have it yet;
/// closing it hides it for good.
class WatchInstallCard extends StatefulWidget {
  const WatchInstallCard({super.key});

  static const dismissedKey = 'watch_install_dismissed';

  @override
  State<WatchInstallCard> createState() => _WatchInstallCardState();
}

class _WatchInstallCardState extends State<WatchInstallCard> {
  var _show = false;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(WatchInstallCard.dismissedKey) ?? false) return;
    final missing = await WatchSyncService.missingWatchApps();
    if (mounted && missing > 0) setState(() => _show = true);
  }

  Future<void> _dismiss() async {
    setState(() => _show = false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(WatchInstallCard.dismissedKey, true);
  }

  Future<void> _install() async {
    final messenger = ScaffoldMessenger.of(context);
    final text = context.l10n.homeWatchOpened;
    if (await WatchSyncService.installOnWatch() > 0) {
      messenger.showSnackBar(SnackBar(content: Text(text)));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    final l10n = context.l10n;
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SectionCard(
        color: colors.accent.withValues(alpha: 0.08),
        borderColor: colors.accent.withValues(alpha: 0.4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.watch_outlined, color: colors.accent),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.homeWatchTitle, style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(l10n.homeWatchText),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () => unawaited(_install()),
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: Text(l10n.homeWatchInstall),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: l10n.commonClose,
              onPressed: () => unawaited(_dismiss()),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }
}
