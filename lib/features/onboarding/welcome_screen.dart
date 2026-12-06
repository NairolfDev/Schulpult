import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/units_logo.dart';
import 'package:units/features/auth/qr_login_sheet.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_scope.dart';

/// First screen without any profile: logo, language, start.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final settings = controller.settings;

    Widget feature(IconData icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: colors.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: colors.accent, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: theme.textTheme.bodyLarge)),
        ],
      ),
    );

    return Scaffold(
      body: Stack(
        children: [
          Positioned(
            top: -160,
            right: -120,
            child: Container(
              width: 380,
              height: 380,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    BrandColors.violet.withValues(alpha: 0.22),
                    BrandColors.violet.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: UnitsLogo(size: 96)),
                      const SizedBox(height: 28),
                      Text(
                        l10n.welcomeTitle,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.welcomeSubtitle,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 28),
                      feature(
                        Icons.calendar_view_week_rounded,
                        l10n.welcomeFeature1,
                      ),
                      feature(Icons.school_outlined, l10n.welcomeFeature2),
                      feature(
                        Icons.switch_account_outlined,
                        l10n.welcomeFeature3,
                      ),
                      const SizedBox(height: 24),
                      Text(
                        l10n.welcomeLanguage,
                        style: theme.textTheme.labelMedium,
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(
                            value: 'system',
                            label: Text(l10n.languageSystemShort),
                            tooltip: l10n.languageSystem,
                          ),
                          const ButtonSegment(
                            value: 'de',
                            label: Text('Deutsch'),
                          ),
                          const ButtonSegment(
                            value: 'en',
                            label: Text('English'),
                          ),
                        ],
                        selected: {settings.languageCode},
                        onSelectionChanged: (value) =>
                            controller.updateSettings(
                              settings.copyWith(languageCode: value.first),
                            ),
                      ),
                      const SizedBox(height: 28),
                      FilledButton.icon(
                        onPressed: () => context.go('/school'),
                        icon: const Icon(Icons.search),
                        label: Text(l10n.welcomeChooseSchool),
                      ),
                      const SizedBox(height: 10),
                      const QrLoginButton(),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: controller.startDemo,
                        icon: const Icon(Icons.auto_awesome_outlined),
                        label: Text(l10n.welcomeTryDemo),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.lock_outline,
                            size: 14,
                            color: colors.textTertiary,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              l10n.welcomePrivacy,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
