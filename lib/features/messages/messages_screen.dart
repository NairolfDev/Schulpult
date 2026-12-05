import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/core/widgets/linkified_text.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/state/app_scope.dart';
import 'package:url_launcher/url_launcher.dart';

/// WebUntis inbox: list + detail side by side on wide windows.
class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  int? _selectedId;
  String? _handledLink;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    String? raw;
    try {
      raw = GoRouterState.of(context).uri.queryParameters['id'];
    } catch (_) {}
    final id = int.tryParse(raw ?? '');
    if (id == null || raw == _handledLink) return;
    _handledLink = raw;
    _selectedId = id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.sizeOf(context).width < 900) _openDetail(id);
      GoRouter.maybeOf(context)?.go('/messages');
    });
  }

  void _openDetail(int id) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(),
        body: _MessageDetail(messageId: id),
      ),
    ));
  }

  static List<UntisMessage> _sorted(List<UntisMessage> source) {
    final list = List.of(source);
    list.sort((a, b) {
      final at = a.sentDateTime;
      final bt = b.sentDateTime;
      if (at != null && bt != null) return bt.compareTo(at);
      if (at != null) return -1;
      if (bt != null) return 1;
      return 0;
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final l10n = context.l10n;
    final messages = _sorted(controller.messages);
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final issue = controller.issueFor(AppModules.messages);
    final selected = messages.where((m) => m.id == _selectedId).firstOrNull ??
        (wide && messages.isNotEmpty ? messages.first : null);

    final list = RefreshIndicator(
      onRefresh: controller.refreshAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          if (issue != null) ...[
            ModuleIssueNotice(issue: issue, onRetry: controller.refreshAll),
            const SizedBox(height: 12),
          ],
          if (messages.isEmpty)
            EmptyState(
              icon: Icons.mark_email_read_outlined,
              title: l10n.messagesEmpty,
              message: l10n.messagesEmptyHint,
            )
          else
            for (final message in messages)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _MessageTile(
                  message: message,
                  selected: wide && message.id == selected?.id,
                  onTap: () {
                    setState(() => _selectedId = message.id);
                    if (!wide) _openDetail(message.id);
                  },
                ),
              ),
        ],
      ),
    );

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ContentWidth(
            maxWidth: 1200,
            child: PageHeader(
              title: l10n.messagesTitle,
              subtitle: l10n.messagesUnread(controller.unreadMessageCount),
            ),
          ),
          Expanded(
            child: ContentWidth(
              maxWidth: 1200,
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(width: 400, child: list),
                        VerticalDivider(width: 1, color: context.colors.border),
                        Expanded(
                          child: selected == null
                              ? EmptyState(icon: Icons.mail_outline, title: l10n.messagesSelect)
                              : _MessageDetail(messageId: selected.id),
                        ),
                      ],
                    )
                  : list,
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageTile extends StatelessWidget {
  const _MessageTile({required this.message, required this.selected, required this.onTap});

  final UntisMessage message;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final sent = message.sentDateTime;
    final unread = !message.isRead;
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      onTap: onTap,
      color: selected ? colors.accent.withValues(alpha: 0.08) : null,
      borderColor: selected ? colors.accent.withValues(alpha: 0.5) : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Container(
              key: unread ? const ValueKey('unread-dot') : null,
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: unread ? colors.accent : Colors.transparent,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        message.subject.isNotEmpty ? message.subject : '–',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: unread ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                    ),
                    if (message.hasAttachments)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Icon(Icons.attach_file, size: 16, color: colors.textTertiary,
                            semanticLabel: l10n.messagesAttachments),
                      ),
                  ],
                ),
                Text(
                  [
                    if (message.sender.isNotEmpty) l10n.messagesFrom(message.sender),
                    if (sent != null) Dates.of(context).medium(sent),
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
                if (message.body.isNotEmpty)
                  Text(
                    htmlToPlainText(message.body),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: colors.textSecondary),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageDetail extends StatefulWidget {
  const _MessageDetail({required this.messageId});

  final int messageId;

  @override
  State<_MessageDetail> createState() => _MessageDetailState();
}

class _MessageDetailState extends State<_MessageDetail> {
  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void didUpdateWidget(_MessageDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.messageId != widget.messageId) _open();
  }

  void _open() {
    final controller = AppScope.read(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) controller.openMessage(widget.messageId);
    });
  }

  Future<void> _openAttachment(UntisAttachment attachment) async {
    final controller = AppScope.read(context);
    final target = attachment.url.isNotEmpty
        ? Uri.tryParse(attachment.url)
        : controller.webAppUri('/messages');
    if (target != null) await launchUrl(target, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final message = controller.messages.where((m) => m.id == widget.messageId).firstOrNull;
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final colors = context.colors;
    if (message == null) {
      return EmptyState(icon: Icons.mail_outline, title: l10n.messagesSelect);
    }
    final sent = message.sentDateTime;
    final dates = Dates.of(context);
    final body = htmlToPlainText(message.body);
    final web = controller.webAppUri('/messages');
    return SelectionArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        children: [
          Text(message.subject, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(
            [
              if (message.sender.isNotEmpty) l10n.messagesFrom(message.sender),
              if (sent != null) '${dates.full(sent)}, ${dates.time(sent)}',
            ].join(' · '),
            style: theme.textTheme.bodySmall,
          ),
          const Divider(height: 32),
          LinkifiedText(
            body.isNotEmpty ? body : l10n.messagesNoBody,
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
          ),
          if (!message.fullLoaded && body.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(l10n.messagesPreviewOnly,
                style: TextStyle(fontSize: 12, color: colors.textTertiary)),
          ],
          if (message.attachments.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text(l10n.messagesAttachments, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            for (final a in message.attachments)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft),
                  onPressed: () => _openAttachment(a),
                  icon: const Icon(Icons.attach_file, size: 18),
                  label: Text(a.name.isNotEmpty ? a.name : l10n.messagesAttachment,
                      overflow: TextOverflow.ellipsis),
                ),
              ),
          ] else if (message.hasAttachments && web != null) ...[
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: () => launchUrl(web, mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: Text(l10n.messagesOpenInWebUntis),
            ),
          ],
        ],
      ),
    );
  }
}
