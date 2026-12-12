import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:units/core/api/eduvidual_client.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/files_bridge.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/search_launcher.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';

/// Colors for profile avatars (by `SchoolProfile.colorIndex`).
const List<Color> profileColors = [
  Color(0xFF4F46E5),
  Color(0xFF0891B2),
  Color(0xFF059669),
  Color(0xFFDB2777),
  Color(0xFFEA580C),
  Color(0xFF7C3AED),
  Color(0xFF2563EB),
  Color(0xFF65A30D),
];

Color profileColor(SchoolProfile profile) =>
    profileColors[profile.colorIndex.abs() % profileColors.length];

/// Round avatar with the profile's initials.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.profile, this.size = 36});

  final SchoolProfile profile;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = profileColor(profile);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, Color.lerp(color, Colors.black, 0.25)!],
        ),
      ),
      child: Text(
        profile.initials,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.38,
          letterSpacing: -0.3,
        ),
      ),
    );
  }
}

/// Rounded surface card with an optional header row.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.icon,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.borderColor,
    this.onTap,
  });

  final String? title;
  final IconData? icon;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final theme = Theme.of(context);
    final content = Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: colors.textSecondary),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    title!,
                    style: theme.textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
    return Material(
      color: color ?? colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
        side: BorderSide(color: borderColor ?? colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}

/// Small colored pill (status labels, counters).
class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.filled = false,
    this.dense = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool filled;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? Colors.white : color;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 6 : 8,
        vertical: dense ? 1 : 3,
      ),
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 11 : 13, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: dense ? 10.5 : 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Friendly empty state.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 24,
        vertical: compact ? 16 : 40,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 44 : 64,
            height: compact ? 44 : 64,
            decoration: BoxDecoration(
              color: colors.accent.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(compact ? 14 : 20),
            ),
            child: Icon(icon, color: colors.accent, size: compact ? 22 : 30),
          ),
          SizedBox(height: compact ? 10 : 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: compact ? theme.textTheme.titleSmall : theme.textTheme.titleMedium,
          ),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: 16),
            action!,
          ],
        ],
      ),
    );
  }
}

/// Inline notice for a module that could not be loaded.
class ModuleIssueNotice extends StatelessWidget {
  const ModuleIssueNotice({super.key, required this.issue, this.onRetry});

  final ModuleIssue issue;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final (IconData icon, String text, Color color) = switch (issue.kind) {
      ModuleIssueKind.forbidden => (
          Icons.lock_outline,
          l10n.issueForbidden,
          colors.textSecondary,
        ),
      ModuleIssueKind.unavailable => (
          Icons.extension_off_outlined,
          l10n.issueUnavailable,
          colors.textSecondary,
        ),
      ModuleIssueKind.offline => (
          Icons.cloud_off_outlined,
          l10n.issueOffline,
          colors.signalChange,
        ),
      ModuleIssueKind.failed => (
          Icons.error_outline,
          l10n.issueFailed,
          colors.signalDanger,
        ),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13, color: colors.textPrimary),
            ),
          ),
          if (issue.detail.isNotEmpty)
            IconButton(
              tooltip: l10n.commonDetails,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.info_outline, size: 18),
              onPressed: () => showErrorDetails(context, issue.detail),
            ),
          if (onRetry != null)
            IconButton(
              tooltip: l10n.commonRetry,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.refresh, size: 18),
              onPressed: onRetry,
            ),
        ],
      ),
    );
  }
}

/// Banner for app-wide errors (login / timetable).
class AppErrorBanner extends StatelessWidget {
  const AppErrorBanner({
    super.key,
    required this.error,
    this.onRetry,
    this.onDismiss,
  });

  final AppError error;
  final VoidCallback? onRetry;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final (IconData icon, String text, Color color) = switch (error.kind) {
      AppErrorKind.network => (
          Icons.cloud_off_outlined,
          l10n.errorNetwork,
          colors.signalChange,
        ),
      AppErrorKind.auth => (
          Icons.key_off_outlined,
          l10n.errorAuth,
          colors.signalDanger,
        ),
      AppErrorKind.server => (
          Icons.error_outline,
          l10n.errorServer,
          colors.signalDanger,
        ),
      AppErrorKind.keychain => (
          Icons.key_off_outlined,
          l10n.errorKeychain,
          colors.signalDanger,
        ),
    };
    return Material(
      color: color.withValues(alpha: 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radius),
        side: BorderSide(color: color.withValues(alpha: 0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(fontSize: 13, color: colors.textPrimary),
              ),
            ),
            TextButton(
              onPressed: () => showErrorDetails(context, error.detail),
              child: Text(l10n.commonDetails),
            ),
            if (onRetry != null)
              IconButton(
                tooltip: l10n.commonRetry,
                icon: const Icon(Icons.refresh),
                onPressed: onRetry,
              ),
            if (onDismiss != null)
              IconButton(
                tooltip: l10n.commonClose,
                icon: const Icon(Icons.close, size: 18),
                onPressed: onDismiss,
              ),
          ],
        ),
      ),
    );
  }
}

/// Day number over a short weekday, tinted (exams, absences, homework).
/// Grows with the system text size instead of clipping.
class DateBadge extends StatelessWidget {
  const DateBadge({
    super.key,
    required this.date,
    required this.color,
    this.large = false,
    this.strong = false,
  });

  final DateTime date;
  final Color color;
  final bool large;

  /// Slightly stronger background, e.g. for the first item of a list.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final dates = Dates.of(context);
    return Semantics(
      label: dates.medium(date),
      excludeSemantics: true,
      child: Container(
        constraints: BoxConstraints(minWidth: large ? 56 : 46),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: strong ? 0.14 : 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${date.day}',
              style: tabularStyle(TextStyle(
                fontSize: large ? 20 : 17,
                fontWeight: FontWeight.w800,
                color: color,
                height: 1.1,
              )),
            ),
            Text(dates.weekdayShort(date), style: TextStyle(fontSize: 11, color: color)),
          ],
        ),
      ),
    );
  }
}

/// A short, translated sentence for an exception, without technical text.
/// The technical detail stays available through [ErrorNotice].
String friendlyError(AppLocalizations l10n, Object error) => switch (error) {
      UntisNetworkException() => l10n.errorNetwork,
      UntisAuthException() => l10n.errorAuth,
      UntisPermissionException() => l10n.issueForbidden,
      UntisNotAvailableException() => l10n.issueUnavailable,
      EduvidualException(kind: EduvidualErrorKind.network) => l10n.eduvidualErrorNetwork,
      EduvidualException(kind: EduvidualErrorKind.auth) => l10n.eduvidualErrorAuth,
      EduvidualException(kind: EduvidualErrorKind.unavailable) => l10n.eduvidualErrorUnavailable,
      EduvidualException(kind: EduvidualErrorKind.maintenance) => l10n.eduvidualErrorMaintenance,
      EduvidualException(kind: EduvidualErrorKind.denied) => l10n.issueForbidden,
      FileOpenException(code: 'no_app') => l10n.filesNoApp,
      DocsFolderException(code: 'no_access') => l10n.eduvidualDocsNoAccess,
      DocsFolderException() => l10n.eduvidualDocsNotWritable,
      _ => l10n.issueFailed,
    };

/// Inline error line with a "Details" button for the technical text.
class ErrorNotice extends StatelessWidget {
  const ErrorNotice({super.key, required this.error, this.prefix});

  final Object error;

  /// Optional lead-in, e.g. "PDF could not be created."
  final String? prefix;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final text = [?prefix, friendlyError(l10n, error)].join(' ');
    return Row(
      children: [
        Icon(Icons.error_outline, size: 18, color: colors.signalDanger),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: TextStyle(fontSize: 13, color: colors.signalDanger)),
        ),
        TextButton(
          onPressed: () => showErrorDetails(context, '$error'),
          child: Text(l10n.commonDetails),
        ),
      ],
    );
  }
}

/// A bottom sheet on phones, a centred dialog on wide windows (desktop).
/// The dialog adds the top padding the sheet's drag handle would give.
Future<T?> showAdaptiveSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double maxWidth = 560,
  double breakpoint = 900,
}) {
  final size = MediaQuery.sizeOf(context);
  if (size.width >= breakpoint) {
    return showDialog<T>(
      context: context,
      builder: (context) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: size.height * 0.85),
          child: Padding(padding: const EdgeInsets.only(top: 20), child: Builder(builder: builder)),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: BoxConstraints(maxWidth: maxWidth),
    builder: builder,
  );
}

Future<void> showErrorDetails(BuildContext context, String detail) {
  final l10n = context.l10n;
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.commonDetails),
      content: SingleChildScrollView(
        child: SelectableText(
          detail,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonClose),
        ),
      ],
    ),
  );
}

/// Pulsing placeholder used while data loads.
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height = 16,
    this.radius = 8,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // "Reduce motion": a calm, static placeholder instead of pulsing.
    if (context.reduceMotion) {
      _controller
        ..stop()
        ..value = 0.35;
    } else if (!_controller.isAnimating) {
      unawaited(_controller.repeat(reverse: true));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: Color.lerp(
            colors.surfaceNested,
            colors.border,
            _controller.value,
          ),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

/// Page header used by the main tabs.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.padding = const EdgeInsets.fromLTRB(20, 16, 12, 8),
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: theme.textTheme.headlineMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          ...actions,
          const SearchIconButton(),
        ],
      ),
    );
  }
}

/// Constrains page content on wide windows.
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.maxWidth = 1100});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// A page section that shows [start] and [end] side by side on wide windows
/// and stacked (in a narrow [ContentWidth]) otherwise. [header] spans both.
class WideColumns extends StatelessWidget {
  const WideColumns({
    super.key,
    this.header = const [],
    required this.start,
    this.end = const [],
    this.breakpoint = 1200,
    this.gap = 12,
  });

  final List<Widget> header;
  final List<Widget> start;
  final List<Widget> end;

  /// Window width from which the columns sit side by side.
  final double breakpoint;

  /// Space between [start] and [end] when stacked.
  final double gap;

  static Widget _column(List<Widget> children) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= breakpoint && start.isNotEmpty && end.isNotEmpty;
    if (!wide) {
      return ContentWidth(
        maxWidth: 760,
        child: _column([
          ...header,
          ...start,
          if (start.isNotEmpty && end.isNotEmpty) SizedBox(height: gap),
          ...end,
        ]),
      );
    }
    return ContentWidth(
      maxWidth: 1400,
      child: _column([
        ...header,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _column(start)),
            const SizedBox(width: 24),
            Expanded(child: _column(end)),
          ],
        ),
      ]),
    );
  }
}

/// Formats `UntisLesson` entity lists as "M, D" (short or long names).
String formatEntities(List<UntisEntity> entities, {bool long = false}) {
  return entities
      .map((e) => long && e.longName.isNotEmpty ? e.longName : e.displayName)
      .where((s) => s.isNotEmpty)
      .join(', ');
}

/// Icon + text + action button in one row; on narrow widths the button moves
/// below the text so neither gets squeezed.
class ActionRow extends StatelessWidget {
  const ActionRow({
    super.key,
    required this.leading,
    required this.text,
    this.action,
    this.breakpoint = 420,
  });

  final Widget leading;
  final Widget text;
  final Widget? action;

  /// Below this width the action wraps under the text.
  final double breakpoint;

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    final head = Row(
      children: [
        leading,
        const SizedBox(width: 12),
        Expanded(child: text),
      ],
    );
    if (action == null) return head;
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth < breakpoint) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            head,
            const SizedBox(height: 10),
            Align(alignment: AlignmentDirectional.centerEnd, child: action),
          ],
        );
      }
      return Row(
        children: [
          Expanded(child: head),
          const SizedBox(width: 8),
          action,
        ],
      );
    });
  }
}
