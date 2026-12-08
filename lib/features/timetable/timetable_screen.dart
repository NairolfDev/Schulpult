import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/share_service.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/features/timetable/day_list.dart';
import 'package:units/features/timetable/export_sheet.dart';
import 'package:units/features/timetable/legend.dart';
import 'package:units/features/timetable/lesson_details.dart';
import 'package:units/features/timetable/week_grid.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/state/app_scope.dart';

/// Builds the grid display options from the controller state.
TimetableDisplayOptions displayOptionsFor(AppController controller) {
  final settings = controller.settings;
  return TimetableDisplayOptions(
    dimPast: settings.dimPastLessons,
    showPeriodNumbers: settings.timeAxisMode == 'periods',
    longTeacherNames: settings.preferLongTeacherNames,
    webUntisColors: controller.webUntisSubjectColors,
    homeworkKeys: {
      for (final hw in controller.homeworks)
        if (!controller.planner.isHomeworkDone(hw))
          TimetableDisplayOptions.keyOf(hw.dueDate, hw.subject.trim().toUpperCase()),
    },
    noteKeys: controller.planner.data.notes.keys.where((k) => k.startsWith('L:')).toSet(),
    examKeys: {
      for (final exam in controller.exams)
        TimetableDisplayOptions.keyOf(exam.date, exam.subject.trim().toUpperCase()),
    },
  );
}

/// The user's own timetable: week grid (default) or day list.
class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  static const _basePage = 1000;

  late final DateTime _baseMonday;
  late final PageController _weekPager;
  late final PageController _dayPager;
  final FocusNode _focusNode = FocusNode(debugLabel: 'timetable');
  bool? _dayViewOverride;
  bool _initialized = false;
  final GlobalKey _captureKey = GlobalKey(debugLabel: 'timetable-capture');
  String? _handledDateLink;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _handleDateLink();
    if (_initialized) return;
    _initialized = true;
    final controller = AppScope.read(context);
    final now = controller.now;
    _baseMonday = AppController.currentSchoolWeek(now);
    _weekPager = PageController(initialPage: _basePage);
    _dayPager = PageController(initialPage: _dayPageFor(now));
    // Always open on the current school week.
    if (formatUntisDate(controller.selectedWeekStart) != formatUntisDate(_baseMonday) ||
        !controller.isWeekCached(_baseMonday)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(controller.loadWeek(_baseMonday));
      });
    }
  }

  /// `/timetable?date=yyyymmdd` (e.g. from the search) jumps to that day.
  void _handleDateLink() {
    Uri? uri;
    try {
      uri = GoRouterState.of(context).uri;
    } catch (_) {}
    final raw = uri?.queryParameters['date'];
    // The whole query, so a link with a new counter (`n`) jumps again.
    if (raw == null || uri!.query == _handledDateLink) return;
    _handledDateLink = uri.query;
    final date = int.tryParse(raw);
    if (date == null || date < 19000101) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _jumpTo(AppScope.read(context), parseUntisDate(date));
    });
  }

  void _jumpTo(AppController controller, DateTime day) {
    final monday = AppController.mondayOf(day);
    unawaited(controller.loadWeek(monday));
    if (_isDayView(controller)) {
      if (_dayPager.hasClients) _dayPager.jumpToPage(_dayPageFor(day));
    } else if (_weekPager.hasClients) {
      _weekPager.jumpToPage(_pageForMonday(monday));
    }
  }

  Future<void> _pickDate(AppController controller) async {
    final now = controller.now;
    final picked = await showDatePicker(
      context: context,
      initialDate: controller.selectedWeekStart,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 2),
    );
    if (picked != null && mounted) _jumpTo(controller, picked);
  }

  Future<void> _shareImage(AppController controller) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final boundary = _captureKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) throw StateError('not rendered');
      final image = await boundary.toImage(pixelRatio: 2.5);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) throw StateError('no data');
      final week = isoWeekNumber(controller.selectedWeekStart);
      await ShareService.bytes(
        data.buffer.asUint8List(),
        name: 'units-kw$week.png',
        mimeType: 'image/png',
        subject: l10n.weekLabel(week),
      );
    } catch (_) {
      messenger?.showSnackBar(SnackBar(content: Text(l10n.timetableShareImageFailed)));
    }
  }

  @override
  void dispose() {
    _weekPager.dispose();
    _dayPager.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  bool _isDayView(AppController controller) =>
      _dayViewOverride ?? controller.settings.defaultTimetableView == 'day';

  DateTime _mondayForPage(int page) {
    final offset = page - _basePage;
    return DateTime(_baseMonday.year, _baseMonday.month, _baseMonday.day + offset * 7);
  }

  int _pageForMonday(DateTime monday) =>
      _basePage + (AppController.mondayOf(monday).difference(_baseMonday).inHours / (24 * 7)).round();

  /// Day pages: 5 school days per week relative to [_baseMonday]. Weekend
  /// days map to the following Monday.
  int _dayPageFor(DateTime day) {
    var d = DateTime(day.year, day.month, day.day);
    if (d.weekday > DateTime.friday) {
      d = DateTime(d.year, d.month, d.day + (8 - d.weekday));
    }
    final weeks = _pageForMonday(AppController.mondayOf(d)) - _basePage;
    return _basePage * 5 + weeks * 5 + (d.weekday - 1);
  }

  DateTime _dayForPage(int page) {
    final relative = page - _basePage * 5;
    final week = (relative / 5).floor();
    final weekday = relative - week * 5;
    final monday = _mondayForPage(_basePage + week);
    return DateTime(monday.year, monday.month, monday.day + weekday);
  }

  void _goWeek(AppController controller, int delta) {
    if (_isDayView(controller)) {
      final page = (_dayPager.hasClients ? _dayPager.page?.round() : null) ??
          _dayPageFor(controller.now);
      _animateTo(_dayPager, page + delta);
      return;
    }
    final page = (_weekPager.hasClients ? _weekPager.page?.round() : null) ?? _basePage;
    _animateTo(_weekPager, page + delta);
  }

  void _animateTo(PageController pager, int page) {
    if (!pager.hasClients) return;
    if (context.reduceMotion) {
      pager.jumpToPage(page);
      return;
    }
    pager.animateToPage(
      page,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _goToday(AppController controller) {
    if (_isDayView(controller)) {
      _animateTo(_dayPager, _dayPageFor(controller.now));
    } else {
      _animateTo(_weekPager, _basePage);
    }
    unawaited(controller.goToCurrentWeek());
  }

  void _onWeekPageChanged(AppController controller, int page) {
    unawaited(controller.loadWeek(_mondayForPage(page)));
  }

  void _onDayPageChanged(AppController controller, int page) {
    final day = _dayForPage(page);
    final monday = AppController.mondayOf(day);
    if (formatUntisDate(monday) != formatUntisDate(controller.selectedWeekStart)) {
      unawaited(controller.loadWeek(monday));
    }
  }

  void _toggleView(AppController controller) {
    final next = !_isDayView(controller);
    setState(() => _dayViewOverride = next);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final selected = controller.selectedWeekStart;
      if (next) {
        final now = controller.now;
        final today = DateTime(now.year, now.month, now.day);
        final inWeek = !today.isBefore(selected) &&
            today.isBefore(selected.add(const Duration(days: 5)));
        final target = inWeek ? today : selected;
        if (_dayPager.hasClients) _dayPager.jumpToPage(_dayPageFor(target));
      } else if (_weekPager.hasClients) {
        _weekPager.jumpToPage(_pageForMonday(selected));
      }
    });
  }

  KeyEventResult _onKey(AppController controller, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft) {
      _goWeek(controller, -1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _goWeek(controller, 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyT || key == LogicalKeyboardKey.home) {
      _goToday(controller);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyV) {
      _toggleView(controller);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _openDetails(UntisLesson lesson, Rect rect) {
    unawaited(showLessonDetails(context, lesson, anchor: rect));
  }

  void _openContextMenu(UntisLesson lesson, Rect rect) {
    unawaited(showLessonContextMenu(context, lesson, rect));
  }

  /// "Back to this week" for the not-saved notice; null on the current week.
  VoidCallback? _toTodayUnlessCurrent(AppController controller, DateTime monday, DateTime now) =>
      formatUntisDate(monday) == formatUntisDate(AppController.currentSchoolWeek(now))
          ? null
          : () => _goToday(controller);

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final l10n = context.l10n;
    final colors = context.colors;
    final dates = Dates.of(context);
    final now = NowScope.of(context);
    final dayView = _isDayView(controller);
    final selected = controller.selectedWeekStart;
    final isCurrentWeek =
        formatUntisDate(selected) == formatUntisDate(AppController.currentSchoolWeek(now));
    final weekendHint = isCurrentWeek && now.weekday >= DateTime.saturday;
    final windowSize = context.windowSize;
    final options = displayOptionsFor(controller);
    final weekLessons = controller.displayLessons(controller.lessonsForWeek(selected));
    final subjects = legendSubjects(
      weekLessons,
      brightness: Theme.of(context).brightness,
      longNames: controller.subjectLongNames,
      webUntisColors: controller.webUntisSubjectColors,
    );
    final showSidePanel =
        controller.settings.showLegend && windowSize == WindowSize.expanded;
    final issue = controller.issueFor(AppModules.timetable);

    final header = _Header(
      title: l10n.timetableTitle,
      subtitle: '${l10n.weekLabel(isoWeekNumber(selected))} · ${dates.weekRange(selected)}',
      isCurrentWeek: isCurrentWeek,
      dayView: dayView,
      compact: windowSize == WindowSize.compact,
      loading: controller.isWeekLoading(selected),
      onPrev: () => _goWeek(controller, -1),
      onNext: () => _goWeek(controller, 1),
      onToday: () => _goToday(controller),
      onToggleView: () => _toggleView(controller),
      onLegend: () => showLegendSheet(context, subjects),
      onRefresh: () => controller.loadWeek(selected, force: true),
      onExport: () => exportCalendar(context, controller),
      onPickDate: () => _pickDate(controller),
      onShareImage: () => _shareImage(controller),
    );

    final weekPager = PageView.builder(
      key: const PageStorageKey('timetable-weeks'),
      controller: _weekPager,
      onPageChanged: (page) => _onWeekPageChanged(controller, page),
      itemBuilder: (context, page) {
        final monday = _mondayForPage(page);
        final lessons = controller.displayLessons(controller.lessonsForWeek(monday));
        final loading = controller.isWeekLoading(monday) ||
            (!controller.isWeekCached(monday) && controller.isSyncing);
        if (_notStoredOffline(controller, monday)) {
          return _notStoredNotice(l10n, onToday: _toTodayUnlessCurrent(controller, monday, now));
        }
        if (lessons.isEmpty && !loading && controller.isWeekCached(monday)) {
          final holiday = [
            for (var i = 0; i < 5; i++) controller.holidayOn(monday.add(Duration(days: i))),
          ].nonNulls.firstOrNull;
          return Center(
            child: SingleChildScrollView(
              child: EmptyState(
                icon: Icons.beach_access_outlined,
                title: holiday?.name ?? l10n.timetableEmptyWeek,
                message: holiday != null
                    ? l10n.holidayFrom(dates.medium(holiday.start), dates.medium(holiday.end))
                    : l10n.timetableEmptyWeekHint,
              ),
            ),
          );
        }
        return WeekGrid(
          monday: monday,
          lessons: lessons,
          timegrid: controller.masterData.timegrid,
          options: options,
          loading: loading || !controller.isWeekCached(monday),
          onLessonTap: _openDetails,
          onLessonSecondary: _openContextMenu,
        );
      },
    );

    final dayPager = PageView.builder(
      key: const PageStorageKey('timetable-days'),
      controller: _dayPager,
      onPageChanged: (page) => _onDayPageChanged(controller, page),
      itemBuilder: (context, page) {
        final day = _dayForPage(page);
        final monday = AppController.mondayOf(day);
        final dayInt = formatUntisDate(day);
        final lessons = controller
            .displayLessons(controller.lessonsForWeek(monday))
            .where((l) => l.date == dayInt)
            .toList();
        final isToday = dayInt == formatUntisDate(now);
        if (_notStoredOffline(controller, monday)) {
          return _notStoredNotice(l10n, onToday: _toTodayUnlessCurrent(controller, monday, now));
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: Row(
                children: [
                  Text(
                    dates.full(day),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: isToday ? colors.accent : null,
                        ),
                  ),
                  if (isToday) ...[
                    const SizedBox(width: 8),
                    Pill(label: l10n.commonToday, color: colors.accent, dense: true),
                  ],
                ],
              ),
            ),
            Expanded(
              child: ContentWidth(
                maxWidth: 720,
                child: DayLessonList(
                  lessons: lessons,
                  options: options,
                  emptyTitle: switch (controller.holidayOn(day)) {
                    final h? => l10n.holidayNoSchool(h.name),
                    null => null,
                  },
                  loading: controller.isWeekLoading(monday) || !controller.isWeekCached(monday),
                  onLessonTap: _openDetails,
                  onLessonSecondary: _openContextMenu,
                ),
              ),
            ),
          ],
        );
      },
    );

    final body = dayView ? dayPager : weekPager;

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (_, event) => _onKey(controller, event),
      child: Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            if (weekendHint && !dayView)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    Icon(Icons.weekend_outlined, size: 16, color: colors.textTertiary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        l10n.timetableNextWeekHint,
                        style: TextStyle(fontSize: 12, color: colors.textTertiary),
                      ),
                    ),
                  ],
                ),
              ),
            // The page itself says "not saved offline"; no second notice.
            if (issue != null && weekLessons.isEmpty && !_notStoredOffline(controller, selected))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: ModuleIssueNotice(
                  issue: issue,
                  onRetry: () => controller.loadWeek(selected, force: true),
                ),
              ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: windowSize == WindowSize.compact ? 2 : 8,
                      ),
                      child: RepaintBoundary(
                        key: _captureKey,
                        child: ColoredBox(color: colors.canvas, child: body),
                      ),
                    ),
                  ),
                  if (showSidePanel)
                    SizedBox(
                      width: 300,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(8, 0, 16, 16),
                        child: SectionCard(
                          title: l10n.legendTitle,
                          icon: Icons.palette_outlined,
                          child: TimetableLegend(subjects: subjects),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (controller.settings.showLegend && !showSidePanel)
              _LegendBar(onTap: () => showLegendSheet(context, subjects)),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.subtitle,
    required this.isCurrentWeek,
    required this.dayView,
    required this.compact,
    required this.loading,
    required this.onPrev,
    required this.onNext,
    required this.onToday,
    required this.onToggleView,
    required this.onLegend,
    required this.onRefresh,
    required this.onExport,
    required this.onPickDate,
    required this.onShareImage,
  });

  final String title;
  final String subtitle;
  final bool isCurrentWeek;
  final bool dayView;
  final bool compact;
  final bool loading;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onToday;
  final VoidCallback onToggleView;
  final VoidCallback onLegend;
  final VoidCallback onRefresh;
  final VoidCallback onExport;
  final VoidCallback onPickDate;
  final VoidCallback onShareImage;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);

    final viewToggle = compact
        ? IconButton(
            tooltip: dayView ? l10n.timetableViewWeek : l10n.timetableViewDay,
            onPressed: onToggleView,
            icon: Icon(dayView ? Icons.calendar_view_week : Icons.view_day_outlined),
          )
        : SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: false,
                label: Text(l10n.timetableViewWeek),
                icon: const Icon(Icons.calendar_view_week, size: 18),
              ),
              ButtonSegment(
                value: true,
                label: Text(l10n.timetableViewDay),
                icon: const Icon(Icons.view_day_outlined, size: 18),
              ),
            ],
            selected: {dayView},
            onSelectionChanged: (value) {
              if (value.first != dayView) onToggleView();
            },
          );

    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 16 : 20, 12, compact ? 4 : 16, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: compact
                      ? theme.textTheme.headlineSmall
                      : theme.textTheme.headlineMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        subtitle,
                        style: tabularStyle(theme.textTheme.bodySmall!),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (loading) ...[
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.textTertiary,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (!isCurrentWeek)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: compact
                  ? IconButton(
                      tooltip: l10n.timetableToCurrentWeek,
                      onPressed: onToday,
                      icon: const Icon(Icons.today_outlined),
                    )
                  : OutlinedButton.icon(
                      onPressed: onToday,
                      icon: const Icon(Icons.today_outlined, size: 18),
                      label: Text(l10n.commonToday),
                    ),
            ),
          IconButton(
            tooltip: dayView ? l10n.timetablePrevDay : l10n.timetablePrevWeek,
            onPressed: onPrev,
            icon: const Icon(Icons.chevron_left),
          ),
          IconButton(
            tooltip: dayView ? l10n.timetableNextDay : l10n.timetableNextWeek,
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right),
          ),
          const SizedBox(width: 4),
          viewToggle,
          PopupMenuButton<String>(
            tooltip: l10n.commonMore,
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              switch (value) {
                case 'legend':
                  onLegend();
                case 'refresh':
                  onRefresh();
                case 'export':
                  onExport();
                case 'date':
                  onPickDate();
                case 'image':
                  onShareImage();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'date',
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.edit_calendar_outlined),
                  title: Text(l10n.timetableJumpToDate),
                ),
              ),
              PopupMenuItem(
                value: 'image',
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.image_outlined),
                  title: Text(l10n.timetableShareImage),
                ),
              ),
              PopupMenuItem(
                value: 'legend',
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.palette_outlined),
                  title: Text(l10n.legendTitle),
                ),
              ),
              PopupMenuItem(
                value: 'refresh',
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.refresh),
                  title: Text(l10n.timetableRefresh),
                ),
              ),
              PopupMenuItem(
                value: 'export',
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.event_available_outlined),
                  title: Text(l10n.timetableExport),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Slim bar under the grid that opens the legend.
class _LegendBar extends StatelessWidget {
  const _LegendBar({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final l10n = context.l10n;
    Widget dot(Color c) => Container(
          width: 9,
          height: 9,
          margin: const EdgeInsets.only(right: 4),
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        );
    return Material(
      color: colors.surface,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: colors.border)),
          ),
          child: Row(
            children: [
              dot(colors.statusCancelled),
              dot(colors.statusSubstitution),
              dot(colors.statusRoomChange),
              dot(colors.statusExam),
              dot(colors.statusSpecial),
              dot(colors.statusHomework),
              const SizedBox(width: 8),
              Text(
                l10n.legendTitle,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.textSecondary,
                ),
              ),
              const Spacer(),
              Icon(Icons.expand_less, size: 18, color: colors.textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}

/// A week that was never loaded while there is no connection: say so
/// instead of a spinner that never ends. Also when the network drops
/// mid-session (the session stays, but loading the week failed offline).
bool _notStoredOffline(AppController controller, DateTime monday) =>
    !controller.isWeekCached(monday) &&
    !controller.isWeekLoading(monday) &&
    !controller.isSyncing &&
    (!controller.isAuthenticated ||
        controller.isOffline ||
        controller.issueFor(AppModules.timetable)?.kind == ModuleIssueKind.offline);

Widget _notStoredNotice(AppLocalizations l10n, {VoidCallback? onToday}) => Center(
      child: SingleChildScrollView(
        child: EmptyState(
          icon: Icons.cloud_off_outlined,
          title: l10n.timetableNotStored,
          message: l10n.timetableNotStoredHint,
          action: onToday == null
              ? null
              : FilledButton.tonal(onPressed: onToday, child: Text(l10n.timetableToCurrentWeek)),
        ),
      ),
    );
