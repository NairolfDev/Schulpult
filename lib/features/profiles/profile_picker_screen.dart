import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/core/widgets/units_logo.dart';
import 'package:units/features/auth/login_screen.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_scope.dart';

/// "Which school?" – shown at start when more than one profile exists.
class ProfilePickerScreen extends StatelessWidget {
  const ProfilePickerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final profiles = controller.profiles.where((p) => !p.isDemo).toList();
    final canCancel = controller.activeProfile != null;

    return Scaffold(
      appBar: canCancel
          ? AppBar(
              leading: IconButton(
                tooltip: l10n.commonClose,
                icon: const Icon(Icons.close),
                onPressed: controller.cancelProfilePicker,
              ),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: UnitsLogo(size: 72)),
                  const SizedBox(height: 20),
                  Text(
                    l10n.profilesTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.profilesSubtitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: context.colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  for (final profile in profiles)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: ProfileCard(
                        profile: profile,
                        active: profile.id == controller.activeProfile?.id,
                        onTap: () => controller.activateProfile(profile.id),
                        onRemove: () async {
                          if (await confirmRemoveProfile(context, profile)) {
                            await controller.removeProfile(profile.id);
                          }
                        },
                      ),
                    ),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    onPressed: controller.beginAddProfile,
                    icon: const Icon(Icons.add),
                    label: Text(l10n.profilesAdd),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Card for one profile (picker and settings).
class ProfileCard extends StatelessWidget {
  const ProfileCard({
    super.key,
    required this.profile,
    this.active = false,
    this.onTap,
    this.onRemove,
  });

  final SchoolProfile profile;
  final bool active;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final dates = Dates.of(context);
    final details = [
      profile.effectiveStudentName,
      if (profile.className.isNotEmpty) profile.className,
    ].join(' · ');
    return SectionCard(
      onTap: onTap,
      borderColor: active ? colors.accent : null,
      padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
      child: Row(
        children: [
          ProfileAvatar(profile: profile, size: 46),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        profile.schoolLabel,
                        style: theme.textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (active) ...[
                      const SizedBox(width: 8),
                      Pill(label: l10n.profilesActive, color: colors.accent, dense: true),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(details, style: theme.textTheme.bodySmall, maxLines: 1),
                if (profile.lastUsedAt != null)
                  Text(
                    l10n.profilesLastUsed(dates.dayMonthShort(profile.lastUsedAt!)),
                    style: theme.textTheme.bodySmall?.copyWith(color: colors.textTertiary),
                  ),
              ],
            ),
          ),
          if (onRemove != null)
            PopupMenuButton<String>(
              tooltip: l10n.commonMore,
              onSelected: (_) => onRemove!(),
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'remove',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.delete_outline, color: colors.signalDanger),
                    title: Text(l10n.loginRemoveProfile),
                  ),
                ),
              ],
            )
          else
            Icon(Icons.chevron_right, color: colors.textTertiary),
        ],
      ),
    );
  }
}
