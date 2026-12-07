import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units_watch_payload/units_watch_payload.dart';

import 'payload_store.dart';
import 'round_scale.dart';
import 'strings.dart';
import 'theme.dart';

/// Crown / bezel deltas in logical pixels (see MainActivity.kt).
Stream<double> rotaryEvents() =>
    const EventChannel('units/rotary')
        .receiveBroadcastStream()
        .where((e) => e is num)
        .map((e) => (e as num).toDouble());

class WearHome extends StatefulWidget {
  const WearHome({
    super.key,
    required this.store,
    this.clock = DateTime.now,
    this.rotary,
  });

  final PayloadStore store;
  final DateTime Function() clock;

  /// Defaults to [rotaryEvents]; tests pass their own.
  final Stream<double>? rotary;

  @override
  State<WearHome> createState() => _WearHomeState();
}

class _WearHomeState extends State<WearHome> with WidgetsBindingObserver {
  final _scroll = ScrollController();
  Timer? _ticker;
  StreamSubscription<double>? _rotary;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.store.addListener(_refresh);
    _ticker = Timer.periodic(const Duration(seconds: 20), (_) => _refresh());
    _rotary = (widget.rotary ?? rotaryEvents()).listen(
      _onRotary,
      onError: (Object _) {}, // no native side (tests, other platforms)
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _onRotary(double delta) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final target = (position.pixels + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    _scroll.jumpTo(target);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.store.removeListener(_refresh);
    _ticker?.cancel();
    _rotary?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.clock();
    final payload = widget.store.payload;
    final strings = WearStrings.of(payload?.language);

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest.shortestSide;
          // Round screens: keep content inside the circle.
          final side = size * .1;
          final top = size * .17;
          final bottom = size * .22;
          final Widget content;
          if (payload == null) {
            content = widget.store.loaded
                ? _EmptyState(strings: strings, padding: side + 6)
                : const SizedBox.shrink();
          } else {
            content = ListView(
              controller: _scroll,
              padding: EdgeInsets.fromLTRB(side, top, side, bottom),
              // Items repaint while scrolling so RoundScreenScale can follow.
              addRepaintBoundaries: false,
              children: [
                for (final item in _timeline(payload, strings, now))
                  RoundScreenScale(child: item),
              ],
            );
          }
          return Stack(
            children: [
              Positioned.fill(child: content),
              // Clock at the top, like system watch apps; content fades out
              // beneath it.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Container(
                    height: top * .9,
                    alignment: Alignment.center,
                    padding: EdgeInsets.only(top: size * .03),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF000000), Color(0x00000000)],
                        stops: [.6, 1],
                      ),
                    ),
                    child: Text(
                      strings.time(now),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: WearColors.textPrimary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _timeline(
    WatchPayload payload,
    WearStrings strings,
    DateTime now,
  ) {
    final state = payload.at(now);
    final widgets = <Widget>[_Hero(state: state, strings: strings, now: now)];

    final days = payload.daysFrom(now);
    final first = state.day;
    final listed = [
      ?first,
      for (final d in days)
        if (first == null || d.date.isAfter(first.date)) d,
    ].take(4);
    final today = DateTime(now.year, now.month, now.day);
    for (final day in listed) {
      final lessons = day.date == today
          ? day.lessons.where((l) => l.end.isAfter(now)).toList()
          : day.lessons;
      if (lessons.isEmpty) continue;
      widgets.add(_DayHeader(text: strings.dayLabel(day.date, now)));
      for (final lesson in lessons) {
        widgets.add(_LessonRow(lesson: lesson, strings: strings, now: now));
      }
    }

    final exam = payload.nextExam;
    final due = payload.nextDeadline;
    final absence = payload.absence;
    if (exam != null || due != null || absence != null) {
      widgets.add(const SizedBox(height: 10));
    }
    if (exam != null && !exam.date.isBefore(today)) {
      widgets.add(
        _InfoTile(
          icon: Icons.star_rounded,
          color: WearColors.exam,
          title: strings.nextExam,
          value: '${exam.subject} · ${strings.dayLabel(exam.date, now)}',
        ),
      );
    }
    if (due != null && !due.date.isBefore(today)) {
      widgets.add(
        _InfoTile(
          icon: Icons.assignment_turned_in_rounded,
          color: WearColors.changed,
          title: strings.nextDeadline,
          value: '${due.subject} · ${strings.dayLabel(due.date, now)}',
        ),
      );
    }
    if (absence != null) {
      final color = switch (absence.level) {
        0 => WearColors.ok,
        1 => WearColors.changed,
        2 => WearColors.warning,
        _ => WearColors.cancelled,
      };
      widgets.add(
        _InfoTile(
          icon: absence.level >= 3
              ? Icons.warning_rounded
              : Icons.event_busy_rounded,
          color: color,
          title: strings.absences,
          value: strings.hours(absence.hours, absence.limit),
        ),
      );
    }

    final stale =
        now.difference(payload.generatedAt) > const Duration(hours: 36);
    widgets.add(
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          children: [
            if (payload.profile.isNotEmpty)
              Text(
                payload.profile,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  color: WearColors.textTertiary,
                ),
              ),
            Text(
              stale
                  ? strings.staleHint
                  : strings.fromPhone(
                      _updatedLabel(payload.generatedAt, now, strings),
                    ),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                color: stale ? WearColors.changed : WearColors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
    return widgets;
  }

  String _updatedLabel(DateTime at, DateTime now, WearStrings strings) {
    final sameDay =
        at.year == now.year && at.month == now.month && at.day == now.day;
    return sameDay
        ? strings.time(at)
        : '${strings.shortDate(at)} ${strings.time(at)}';
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.strings, required this.padding});

  final WearStrings strings;
  final double padding;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: padding, vertical: padding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/logo.png', width: 40, height: 40),
            const SizedBox(height: 6),
            Text(
              strings.emptyTitle,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: WearColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              strings.emptyBody,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                height: 1.25,
                color: WearColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _lessonColor(WatchLesson lesson) => switch (lesson.state) {
  WatchLessonState.cancelled => WearColors.cancelled,
  WatchLessonState.exam => WearColors.exam,
  WatchLessonState.changed => WearColors.changed,
  _ => lesson.color != null ? Color(lesson.color!) : WearColors.accent,
};

String _place(WatchLesson lesson) =>
    [lesson.room, lesson.teacher].where((s) => s.isNotEmpty).join(' · ');

class _Hero extends StatelessWidget {
  const _Hero({required this.state, required this.strings, required this.now});

  final WatchNow state;
  final WearStrings strings;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final current = state.current;
    final next = state.next;
    final String label;
    final String title;
    String detail = '';
    String timing = '';
    double? progress;
    Color color = WearColors.accent;

    if (current != null) {
      label = strings.now;
      title = current.subject;
      detail = _place(current);
      progress = current.progressAt(now);
      timing = strings.minutesLeft(
        (current.end.difference(now).inSeconds / 60).ceil(),
      );
      color = _lessonColor(current);
    } else if (next != null) {
      final sameDay =
          next.start.year == now.year &&
          next.start.month == now.month &&
          next.start.day == now.day;
      label = sameDay
          ? strings.next
          : strings.dayLabel(next.start, now).toUpperCase();
      title = next.subject;
      detail = _place(next);
      timing = sameDay
          ? strings.inMinutes(
              (next.start.difference(now).inSeconds / 60).ceil(),
            )
          : strings.startsAt(strings.time(next.start));
      color = _lessonColor(next);
    } else {
      label = strings.today.toUpperCase();
      title = strings.noLessons;
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
      decoration: BoxDecoration(
        color: WearColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color.withValues(alpha: .35)),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 22,
              height: 1.1,
              fontWeight: FontWeight.w800,
              color: WearColors.textPrimary,
            ),
          ),
          if (detail.isNotEmpty)
            Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: WearColors.textSecondary,
              ),
            ),
          if (progress != null) ...[
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                color: color,
                backgroundColor: WearColors.surfaceHigh,
              ),
            ),
          ],
          if (timing.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              timing,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: WearColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: WearColors.accent,
        ),
      ),
    );
  }
}

class _LessonRow extends StatelessWidget {
  const _LessonRow({
    required this.lesson,
    required this.strings,
    required this.now,
  });

  final WatchLesson lesson;
  final WearStrings strings;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final color = _lessonColor(lesson);
    final cancelled = lesson.isCancelled;
    final current = lesson.isCurrentAt(now) && !cancelled;
    final status = switch (lesson.state) {
      WatchLessonState.cancelled => strings.cancelled,
      WatchLessonState.exam => strings.exam,
      _ => '',
    };
    final place = _place(lesson);
    final second = [
      status,
      if (!cancelled) lesson.room,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: current ? WearColors.surfaceHigh : WearColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.time(lesson.start),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: WearColors.textPrimary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  strings.time(lesson.end),
                  style: const TextStyle(
                    fontSize: 10,
                    color: WearColors.textTertiary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 3,
            height: 26,
            margin: const EdgeInsets.only(right: 7),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lesson.subject,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: cancelled
                        ? WearColors.textTertiary
                        : WearColors.textPrimary,
                    decoration: cancelled ? TextDecoration.lineThrough : null,
                    decorationColor: WearColors.cancelled,
                  ),
                ),
                if (second.isNotEmpty || place.isNotEmpty)
                  Text(
                    second.isNotEmpty ? second : place,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color:
                          status.isNotEmpty ||
                              lesson.state == WatchLessonState.changed
                          ? color
                          : WearColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: WearColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 10,
                    color: WearColors.textTertiary,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
