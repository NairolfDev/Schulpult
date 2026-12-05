import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/user_settings.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';

String homeCardLabel(AppLocalizations l10n, String id) => switch (id) {
      'now' => l10n.homeCardNow,
      'day' => l10n.homeCardDay,
      'due' => l10n.homeCardDue,
      'news' => l10n.homeCardNews,
      'absences' => l10n.homeCardAbsences,
      'exams' => l10n.homeCardExams,
      'changes' => l10n.homeCardChanges,
      'homework' => l10n.homeCardHomework,
      'holidays' => l10n.homeCardHolidays,
      _ => l10n.homeCardMessages,
    };

IconData homeCardIcon(String id) => switch (id) {
      'now' => Icons.schedule_rounded,
      'day' => Icons.view_day_outlined,
      'due' => Icons.checklist_rounded,
      'news' => Icons.campaign_outlined,
      'absences' => Icons.event_busy_outlined,
      'exams' => Icons.star_outline_rounded,
      'changes' => Icons.swap_horiz_rounded,
      'homework' => Icons.edit_note_rounded,
      'holidays' => Icons.beach_access_outlined,
      _ => Icons.mail_outline_rounded,
    };

/// Reorder and hide home cards (saved immediately).
Future<void> showHomeCustomizer(BuildContext context, AppController controller) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _HomeCustomizer(controller: controller),
  );
}

class _HomeCustomizer extends StatefulWidget {
  const _HomeCustomizer({required this.controller});

  final AppController controller;

  @override
  State<_HomeCustomizer> createState() => _HomeCustomizerState();
}

class _HomeCustomizerState extends State<_HomeCustomizer> {
  late List<String> _order = [...widget.controller.settings.homeCardOrder];
  late Set<String> _hidden = {...widget.controller.settings.homeHiddenCards};

  void _save() {
    final settings = widget.controller.settings;
    unawaited(widget.controller.updateSettings(settings.copyWith(
      homeCardOrder: List.unmodifiable(_order),
      homeHiddenCards: List.unmodifiable(_hidden),
    )));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
            child: Row(
              children: [
                Expanded(child: Text(l10n.homeCustomize, style: theme.textTheme.titleLarge)),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _order = [...UserSettings.homeCardIds];
                      _hidden = {};
                    });
                    _save();
                  },
                  child: Text(l10n.commonReset),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(l10n.homeCustomizeHint, style: theme.textTheme.bodySmall),
          ),
          Expanded(
            child: ReorderableListView.builder(
              scrollController: scroll,
              buildDefaultDragHandles: false,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
              itemCount: _order.length,
              onReorder: (from, to) {
                setState(() {
                  final item = _order.removeAt(from);
                  _order.insert(to > from ? to - 1 : to, item);
                });
                _save();
              },
              itemBuilder: (context, i) {
                final id = _order[i];
                final visible = !_hidden.contains(id);
                return ListTile(
                  key: ValueKey(id),
                  leading: Icon(homeCardIcon(id), color: visible ? colors.accent : colors.textTertiary),
                  title: Text(
                    homeCardLabel(l10n, id),
                    style: TextStyle(color: visible ? null : colors.textTertiary),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Switch(
                        value: visible,
                        onChanged: (v) {
                          setState(() => v ? _hidden.remove(id) : _hidden.add(id));
                          _save();
                        },
                      ),
                      ReorderableDragStartListener(
                        index: i,
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(Icons.drag_handle_rounded),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
