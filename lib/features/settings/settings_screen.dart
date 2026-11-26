import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/features/shell/app_shell.dart';
import 'package:units/state/app_controller.dart';

/// Application settings screen organized in calm Apple-style grouped sections.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    this.controller,
  });

  final AppController? controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const int _minDeadlineDays = 3;
  static const int _maxDeadlineDays = 30;
  static const List<int> _syncIntervals = [15, 30, 60];

  final _fullNameController = TextEditingController();
  final _fullNameFocusNode = FocusNode();
  final _teacherController = TextEditingController();
  final _teacherFocusNode = FocusNode();
  final _proxyController = TextEditingController();
  final _proxyFocusNode = FocusNode();

  bool _initializedFields = false;

  AppController _resolveController(BuildContext context) {
    return widget.controller ?? AppScope.of(context);
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _fullNameFocusNode.dispose();
    _teacherController.dispose();
    _teacherFocusNode.dispose();
    _proxyController.dispose();
    _proxyFocusNode.dispose();
    super.dispose();
  }

  void _syncTextFields(UserSettings settings) {
    if (!_initializedFields) {
      _fullNameController.text = settings.studentFullName;
      _teacherController.text = settings.classTeacherName;
      _proxyController.text = settings.corsProxyUrl;
      _initializedFields = true;
      return;
    }
    if (!_fullNameFocusNode.hasFocus &&
        _fullNameController.text != settings.studentFullName) {
      _fullNameController.text = settings.studentFullName;
    }
    if (!_teacherFocusNode.hasFocus &&
        _teacherController.text != settings.classTeacherName) {
      _teacherController.text = settings.classTeacherName;
    }
    if (!_proxyFocusNode.hasFocus &&
        _proxyController.text != settings.corsProxyUrl) {
      _proxyController.text = settings.corsProxyUrl;
    }
  }

  Future<void> _confirmLogout(
    BuildContext context,
    AppController controller,
  ) async {
    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Abmelden?'),
        content: const Text(
          'Gespeicherte Zugangsdaten und lokale Cache-Daten werden entfernt.',
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              backgroundColor: colors.signalDanger,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Abmelden'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await controller.logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _resolveController(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _buildContent(context, controller),
    );
  }

  Widget _buildContent(BuildContext context, AppController controller) {
    final colors = context.colors;
    final settings = controller.settings;
    _syncTextFields(settings);

    final session = controller.session;
    final serverText = (session?.server.isNotEmpty ?? false)
        ? session!.server
        : 'Nicht verbunden';
    final schoolText = (session?.school.isNotEmpty ?? false)
        ? session!.school
        : 'Nicht verbunden';
    final userDisplay = controller.studentDisplayName.isNotEmpty
        ? controller.studentDisplayName
        : 'Nicht angemeldet';
    final classDisplay = controller.classDisplayName;
    final selectedInterval = _syncIntervals.contains(settings.syncIntervalMinutes)
        ? settings.syncIntervalMinutes
        : 30;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Text(
            'Einstellungen',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
              color: colors.textPrimary,
            ),
          ),
        ),
        Divider(height: 1, thickness: 1, color: colors.border),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _SectionHeader(title: 'Darstellung'),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Erscheinungsbild',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            SegmentedButton<String>(
                              showSelectedIcon: false,
                              style: _segmentedStyle(colors),
                              segments: const [
                                ButtonSegment<String>(
                                  value: 'system',
                                  label: Text('System'),
                                ),
                                ButtonSegment<String>(
                                  value: 'light',
                                  label: Text('Hell'),
                                ),
                                ButtonSegment<String>(
                                  value: 'dark',
                                  label: Text('Dunkel'),
                                ),
                              ],
                              selected: {settings.themeMode},
                              onSelectionChanged: (selection) {
                                if (selection.isEmpty) return;
                                unawaited(
                                  controller.updateSettings(
                                    settings.copyWith(
                                      themeMode: selection.first,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    const _SectionHeader(
                      title: 'Entschuldigung & Schnelldruck (HTL)',
                    ),
                    Card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                            child: Column(
                              children: [
                                TextField(
                                  controller: _fullNameController,
                                  focusNode: _fullNameFocusNode,
                                  textInputAction: TextInputAction.next,
                                  decoration: const InputDecoration(
                                    labelText: 'Vollständiger Name (PDF)',
                                    hintText: 'z. B. Max Mustermann',
                                  ),
                                  onChanged: (value) {
                                    unawaited(
                                      controller.updateSettings(
                                        controller.settings.copyWith(
                                          studentFullName: value.trim(),
                                        ),
                                      ),
                                    );
                                  },
                                  onSubmitted: (value) {
                                    unawaited(
                                      controller.updateSettings(
                                        controller.settings.copyWith(
                                          studentFullName: value.trim(),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _teacherController,
                                  focusNode: _teacherFocusNode,
                                  textInputAction: TextInputAction.done,
                                  decoration: const InputDecoration(
                                    labelText: 'Klassenlehrkraft (PDF)',
                                    hintText: 'z. B. Mag. Muster',
                                  ),
                                  onChanged: (value) {
                                    unawaited(
                                      controller.updateSettings(
                                        controller.settings.copyWith(
                                          classTeacherName: value.trim(),
                                        ),
                                      ),
                                    );
                                  },
                                  onSubmitted: (value) {
                                    unawaited(
                                      controller.updateSettings(
                                        controller.settings.copyWith(
                                          classTeacherName: value.trim(),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                          Divider(height: 1, thickness: 1, color: colors.border),
                          SwitchListTile.adaptive(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 4,
                            ),
                            title: Text(
                              'Eigenberechtigt',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: colors.textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              settings.isSelfAuthorized
                                  ? 'PDF-Unterschrift: Eigenberechtigte/r'
                                  : 'PDF-Unterschrift: Erziehungsberechtigte/r',
                              style: TextStyle(
                                fontSize: 13,
                                color: colors.textSecondary,
                              ),
                            ),
                            value: settings.isSelfAuthorized,
                            onChanged: (value) {
                              unawaited(
                                controller.updateSettings(
                                  settings.copyWith(isSelfAuthorized: value),
                                ),
                              );
                            },
                          ),
                          Divider(height: 1, thickness: 1, color: colors.border),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Entschuldigungsfrist (Tage)',
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w500,
                                          color: colors.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Abgabefrist ab Abwesenheitsende',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                _DeadlineStepper(
                                  value: settings.excuseDeadlineDays,
                                  min: _minDeadlineDays,
                                  max: _maxDeadlineDays,
                                  onChanged: (next) {
                                    unawaited(
                                      controller.updateSettings(
                                        settings.copyWith(
                                          excuseDeadlineDays: next,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    const _SectionHeader(
                      title: 'Synchronisation & Benachrichtigungen',
                    ),
                    Card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SwitchListTile.adaptive(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 4,
                            ),
                            title: Text(
                              'Hintergrund-Sync (Android)',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: colors.textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              'Aktualisiert Stundenplan und Vertretungen im Hintergrund',
                              style: TextStyle(
                                fontSize: 13,
                                color: colors.textSecondary,
                              ),
                            ),
                            value: settings.backgroundSyncEnabled,
                            onChanged: (value) {
                              unawaited(
                                controller.updateSettings(
                                  settings.copyWith(
                                    backgroundSyncEnabled: value,
                                  ),
                                ),
                              );
                            },
                          ),
                          Divider(height: 1, thickness: 1, color: colors.border),
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Sync-Intervall',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                SegmentedButton<int>(
                                  showSelectedIcon: false,
                                  style: _segmentedStyle(colors),
                                  segments: [
                                    for (final minutes in _syncIntervals)
                                      ButtonSegment<int>(
                                        value: minutes,
                                        label: Text(
                                          '$minutes Min.',
                                          style: tabularStyle(const TextStyle()),
                                        ),
                                      ),
                                  ],
                                  selected: {selectedInterval},
                                  onSelectionChanged: (selection) {
                                    if (selection.isEmpty) return;
                                    unawaited(
                                      controller.updateSettings(
                                        settings.copyWith(
                                          syncIntervalMinutes: selection.first,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    const _SectionHeader(title: 'Verbindung & Web'),
                    Card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _InfoRow(label: 'Server', value: serverText),
                          Divider(height: 1, thickness: 1, color: colors.border),
                          _InfoRow(label: 'Schule', value: schoolText),
                          Divider(height: 1, thickness: 1, color: colors.border),
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: TextField(
                              controller: _proxyController,
                              focusNode: _proxyFocusNode,
                              keyboardType: TextInputType.url,
                              textInputAction: TextInputAction.done,
                              decoration: const InputDecoration(
                                labelText: 'Web CORS-Proxy URL',
                                hintText: 'https://proxy.example.com',
                                helperText:
                                    'Nur für Flutter Web zur Umgehung von CORS-Beschränkungen',
                                helperMaxLines: 2,
                              ),
                              onChanged: (value) {
                                unawaited(
                                  controller.updateSettings(
                                    settings.copyWith(
                                      corsProxyUrl: value.trim(),
                                    ),
                                  ),
                                );
                              },
                              onSubmitted: (value) {
                                unawaited(
                                  controller.updateSettings(
                                    settings.copyWith(
                                      corsProxyUrl: value.trim(),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    const _SectionHeader(title: 'Konto'),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: colors.surfaceNested,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: colors.border),
                                  ),
                                  child: Icon(
                                    Icons.person_outline,
                                    color: colors.textSecondary,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        userDisplay,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                          color: colors.textPrimary,
                                        ),
                                      ),
                                      if (classDisplay.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          'Klasse $classDisplay',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: colors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            OutlinedButton.icon(
                              onPressed: controller.isAuthenticated
                                  ? () => _confirmLogout(context, controller)
                                  : null,
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                                foregroundColor: colors.signalDanger,
                                side: BorderSide(
                                  color: controller.isAuthenticated
                                      ? colors.signalDanger.withValues(
                                          alpha: 0.45,
                                        )
                                      : colors.border,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: const Icon(Icons.logout, size: 18),
                              label: const Text(
                                'Abmelden',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  ButtonStyle _segmentedStyle(AppColors colors) {
    return ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
      tapTargetSize: MaterialTapTargetSize.padded,
      side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return colors.accent.withValues(alpha: 0.12);
        }
        return colors.surface;
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return colors.accent;
        }
        return colors.textSecondary;
      }),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.6,
          color: colors.textSecondary,
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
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

class _DeadlineStepper extends StatelessWidget {
  const _DeadlineStepper({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final canDecrement = value > min;
    final canIncrement = value < max;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceNested,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Frist verringern',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: canDecrement
                ? () => onChanged((value - 1).clamp(min, max))
                : null,
            icon: const Icon(Icons.remove, size: 18),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '$value Tage',
              style: tabularStyle(
                TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Frist erhöhen',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: canIncrement
                ? () => onChanged((value + 1).clamp(min, max))
                : null,
            icon: const Icon(Icons.add, size: 18),
          ),
        ],
      ),
    );
  }
}
