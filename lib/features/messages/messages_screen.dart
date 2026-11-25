import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/features/shell/app_shell.dart';
import 'package:units/state/app_controller.dart';

/// Displays WebUntis inbox messages with responsive master-detail layout.
class MessagesScreen extends StatefulWidget {
  const MessagesScreen({
    super.key,
    this.controller,
  });

  final AppController? controller;

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  int? _selectedMessageId;

  AppController _resolveController(BuildContext context) {
    return widget.controller ?? AppScope.of(context);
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
    final messages = _sortedMessages(controller.messages);
    final notice = controller.permissionNotices['messages'];
    final unreadCount = controller.unreadMessageCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Text(
                      'Postfach',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                        color: colors.textPrimary,
                      ),
                    ),
                    if (unreadCount > 0) ...[
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: colors.accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: colors.accent.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Text(
                          '$unreadCount neu',
                          style: tabularStyle(
                            TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: colors.accent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (controller.isLoading)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.accent,
                    ),
                  ),
                ),
              IconButton(
                tooltip: 'Aktualisieren',
                constraints: const BoxConstraints(
                  minWidth: 48,
                  minHeight: 48,
                ),
                onPressed: controller.isLoading ? null : controller.refreshAll,
                icon: Icon(
                  Icons.refresh,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, thickness: 1, color: colors.border),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 700;
              if (!isWide) {
                return _buildInboxList(
                  context: context,
                  controller: controller,
                  messages: messages,
                  notice: notice,
                  selectedId: null,
                  onSelect: (message) => _openDetailModal(context, message),
                );
              }

              final selectedMessage = _resolveSelectedMessage(messages);
              final listWidth = (constraints.maxWidth * 0.38).clamp(300.0, 400.0);

              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: listWidth,
                    child: _buildInboxList(
                      context: context,
                      controller: controller,
                      messages: messages,
                      notice: notice,
                      selectedId: selectedMessage?.id,
                      onSelect: (message) {
                        setState(() {
                          _selectedMessageId = message.id;
                        });
                      },
                    ),
                  ),
                  VerticalDivider(width: 1, thickness: 1, color: colors.border),
                  Expanded(
                    child: selectedMessage == null
                        ? _EmptyDetailPane(hasMessages: messages.isNotEmpty)
                        : _MessageDetailPane(message: selectedMessage),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  UntisMessage? _resolveSelectedMessage(List<UntisMessage> messages) {
    if (messages.isEmpty) return null;
    if (_selectedMessageId != null) {
      for (final message in messages) {
        if (message.id == _selectedMessageId) return message;
      }
    }
    return messages.first;
  }

  Future<void> _openDetailModal(BuildContext context, UntisMessage message) {
    setState(() {
      _selectedMessageId = message.id;
    });
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => _MessageDetailScreen(message: message),
      ),
    );
  }

  Widget _buildInboxList({
    required BuildContext context,
    required AppController controller,
    required List<UntisMessage> messages,
    required String? notice,
    required int? selectedId,
    required ValueChanged<UntisMessage> onSelect,
  }) {
    final hasNotice = notice != null && notice.isNotEmpty;

    return RefreshIndicator(
      onRefresh: controller.refreshAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          if (hasNotice) ...[
            _PermissionNoticeCard(message: notice),
            const SizedBox(height: 12),
          ],
          if (messages.isEmpty && !hasNotice)
            const _EmptyInboxState()
          else
            for (var i = 0; i < messages.length; i++) ...[
              _MessageRowTile(
                message: messages[i],
                isSelected: selectedId == messages[i].id,
                onTap: () => onSelect(messages[i]),
              ),
              if (i < messages.length - 1) const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

List<UntisMessage> _sortedMessages(List<UntisMessage> source) {
  if (source.length <= 1) return source;
  final indexed = source.asMap().entries.toList(growable: false);
  indexed.sort((a, b) {
    final aTime = a.value.sentDateTime;
    final bTime = b.value.sentDateTime;
    if (aTime != null && bTime != null) {
      final cmp = bTime.compareTo(aTime);
      if (cmp != 0) return cmp;
    } else if (aTime != null) {
      return -1;
    } else if (bTime != null) {
      return 1;
    }
    return a.key.compareTo(b.key);
  });
  return indexed.map((entry) => entry.value).toList(growable: false);
}

class _MessageRowTile extends StatelessWidget {
  const _MessageRowTile({
    required this.message,
    required this.isSelected,
    required this.onTap,
  });

  final UntisMessage message;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isUnread = !message.isRead;
    final subjectText =
        message.subject.isNotEmpty ? message.subject : '(Kein Betreff)';
    final senderText =
        message.sender.isNotEmpty ? message.sender : 'Unbekannter Absender';
    final dateLabel = _formatDateTimeCompact(message.sentDateTime);

    return Material(
      color: isSelected
          ? colors.accent.withValues(alpha: 0.08)
          : colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isSelected
              ? colors.accent.withValues(alpha: 0.45)
              : colors.border,
          width: 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 68),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (isUnread) ...[
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: colors.accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                    Expanded(
                      child: Text(
                        senderText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              isUnread ? FontWeight.w600 : FontWeight.w500,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                    if (isUnread) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: colors.accent.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          'Neu',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: colors.accent,
                          ),
                        ),
                      ),
                    ],
                    if (dateLabel.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(
                        dateLabel,
                        style: tabularStyle(
                          TextStyle(
                            fontSize: 12,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  subjectText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: isUnread ? FontWeight.w700 : FontWeight.w500,
                    color: colors.textPrimary,
                  ),
                ),
                if (message.body.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    message.body.replaceAll(RegExp(r'\s+'), ' ').trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageDetailPane extends StatelessWidget {
  const _MessageDetailPane({required this.message});

  final UntisMessage message;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final subjectText =
        message.subject.isNotEmpty ? message.subject : '(Kein Betreff)';
    final senderText =
        message.sender.isNotEmpty ? message.sender : 'Unbekannter Absender';
    final dateFull = _formatDateTimeFull(message.sentDateTime);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      subjectText,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  if (!message.isRead) ...[
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: colors.accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: colors.accent.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        'Neu',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.accent,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.person_outline,
                        size: 16,
                        color: colors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        senderText,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  if (dateFull.isNotEmpty)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.schedule_outlined,
                          size: 16,
                          color: colors.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          dateFull,
                          style: tabularStyle(
                            TextStyle(
                              fontSize: 13,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Divider(height: 1, thickness: 1, color: colors.border),
              const SizedBox(height: 18),
              SelectableText(
                message.body.isNotEmpty
                    ? message.body
                    : 'Diese Nachricht enthält keinen Text.',
                style: TextStyle(
                  fontSize: 15,
                  height: 1.55,
                  color: message.body.isNotEmpty
                      ? colors.textPrimary
                      : colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageDetailScreen extends StatelessWidget {
  const _MessageDetailScreen({required this.message});

  final UntisMessage message;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nachricht'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: colors.border),
        ),
      ),
      body: SafeArea(
        child: _MessageDetailPane(message: message),
      ),
    );
  }
}

class _EmptyDetailPane extends StatelessWidget {
  const _EmptyDetailPane({required this.hasMessages});

  final bool hasMessages;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.mail_outline,
              size: 36,
              color: colors.textSecondary,
            ),
            const SizedBox(height: 12),
            Text(
              hasMessages
                  ? 'Nachricht auswählen'
                  : 'Keine Nachricht zum Anzeigen',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyInboxState extends StatelessWidget {
  const _EmptyInboxState();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: colors.surfaceNested,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.border),
            ),
            child: Icon(
              Icons.inbox_outlined,
              size: 26,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Postfach ist leer',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Aktuell liegen keine WebUntis-Nachrichten vor.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: colors.textSecondary,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionNoticeCard extends StatelessWidget {
  const _PermissionNoticeCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.signalChange.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.signalChange.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.lock_outline,
            size: 18,
            color: colors.signalChange,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: colors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatDateTimeCompact(DateTime? dt) {
  if (dt == null) return '';
  final local = dt.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  return '$day.$month.${local.year}';
}

String _formatDateTimeFull(DateTime? dt) {
  if (dt == null) return '';
  final local = dt.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$day.$month.${local.year}, $hour:$minute';
}
