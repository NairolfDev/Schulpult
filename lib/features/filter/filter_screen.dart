import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/features/timetable/lesson_details.dart';
import 'package:units/features/timetable/week_grid.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/state/app_scope.dart';

enum _Mode { plans, freeRooms, teachers }

enum _Category {
  teacher(2, Icons.person_outline),
  klasse(1, Icons.groups_outlined),
  room(4, Icons.meeting_room_outlined),
  subject(3, Icons.menu_book_outlined);

  const _Category(this.type, this.icon);
  final int type;
  final IconData icon;

  static _Category ofType(int type) =>
      values.firstWhere((c) => c.type == type, orElse: () => _Category.teacher);

  String label(AppLocalizations l10n) => switch (this) {
        _Category.teacher => l10n.filterCategoryTeacher,
        _Category.klasse => l10n.filterCategoryClass,
        _Category.room => l10n.filterCategoryRoom,
        _Category.subject => l10n.filterCategorySubject,
      };

  List<UntisEntity> of(MasterData data) => switch (this) {
        _Category.teacher => data.teachers,
        _Category.klasse => data.klassen,
        _Category.room => data.rooms,
        _Category.subject => data.subjects,
      };
}

/// Timetables of teachers, classes and rooms, free rooms and teacher finder.
class FilterScreen extends StatefulWidget {
  const FilterScreen({super.key, this.initialEntity});

  /// Opens this entity's timetable right away (from the lesson details).
  final UntisEntity? initialEntity;

  @override
  State<FilterScreen> createState() => _FilterScreenState();
}

class _FilterScreenState extends State<FilterScreen> {
  _Mode _mode = _Mode.plans;
  _Category _category = _Category.teacher;
  final _search = TextEditingController();
  String _query = '';

  UntisEntity? _entity;
  DateTime? _monday;
  List<UntisLesson> _lessons = const [];
  bool _loading = false;
  Object? _error;
  bool _dayRequested = false;

  /// Start (HHmm) of the timegrid period to look at; null means "now".
  int? _slotStart;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialEntity;
    if (initial != null) {
      _category = _Category.ofType(initial.type);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _open(initial);
      });
    }
  }

  @override
  void didUpdateWidget(FilterScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final initial = widget.initialEntity;
    if (initial != null && initial != oldWidget.initialEntity) {
      setState(() {
        _mode = _Mode.plans;
        _category = _Category.ofType(initial.type);
      });
      _open(initial);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _open(UntisEntity entity, [DateTime? monday]) async {
    final controller = AppScope.read(context);
    final week = monday ?? AppController.currentSchoolWeek(controller.now);
    final normalized = UntisEntity(
      id: entity.id,
      name: entity.name,
      longName: entity.longName,
      type: entity.type != 0 ? entity.type : _category.type,
    );
    final request = ++_requestId;
    setState(() {
      _entity = normalized;
      _monday = week;
      _loading = true;
      _error = null;
    });
    try {
      final lessons = await controller.loadFilteredTimetable(normalized, week);
      if (!mounted || request != _requestId) return;
      setState(() {
        _lessons = lessons;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || request != _requestId) return;
      setState(() {
        _lessons = const [];
        _loading = false;
        _error = e;
      });
    }
  }

  void _close() => setState(() {
        _entity = null;
        _lessons = const [];
        _error = null;
      });

  void _ensureDayLoaded(AppController controller) {
    if (_dayRequested || controller.hasSchoolDayFor(controller.now)) return;
    _dayRequested = true;
    unawaited(controller.loadSchoolDaySnapshot(controller.now));
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final l10n = context.l10n;
    final issue = controller.issueFor(AppModules.filter);
    if (_mode != _Mode.plans) _ensureDayLoaded(controller);

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ContentWidth(
            child: PageHeader(
              title: _entity != null && _mode == _Mode.plans
                  ? (_entity!.longName.isNotEmpty ? _entity!.longName : _entity!.name)
                  : l10n.filterTitle,
              subtitle: _entity != null && _mode == _Mode.plans
                  ? '${_Category.ofType(_entity!.type).label(l10n)} · ${_entity!.name}'
                  : null,
              actions: [
                if (_entity != null && _mode == _Mode.plans)
                  IconButton(
                    tooltip: l10n.filterBackToSearch,
                    icon: const Icon(Icons.close),
                    onPressed: _close,
                  ),
              ],
            ),
          ),
          ContentWidth(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<_Mode>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: _Mode.plans,
                        icon: const Icon(Icons.calendar_view_week_outlined),
                        label: Text(l10n.filterModePlans),
                      ),
                      ButtonSegment(
                        value: _Mode.freeRooms,
                        icon: const Icon(Icons.meeting_room_outlined),
                        label: Text(l10n.filterModeFreeRooms),
                      ),
                      ButtonSegment(
                        value: _Mode.teachers,
                        icon: const Icon(Icons.person_search_outlined),
                        label: Text(l10n.filterModeTeachers),
                      ),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (s) => setState(() {
                      _mode = s.first;
                      _search.clear();
                      _query = '';
                    }),
                  ),
                  if (issue != null) ...[
                    const SizedBox(height: 10),
                    ModuleIssueNotice(issue: issue),
                  ],
                ],
              ),
            ),
          ),
          Expanded(
            child: switch (_mode) {
              _Mode.plans => _entity != null ? _buildPlan(controller) : _buildSearch(controller),
              _Mode.freeRooms => _buildFreeRooms(controller),
              _Mode.teachers => _buildTeachers(controller),
            },
          ),
        ],
      ),
    );
  }

  Widget _searchField(String hint) {
    return TextField(
      controller: _search,
      onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search),
        isDense: true,
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                tooltip: context.l10n.commonClose,
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => setState(() {
                  _search.clear();
                  _query = '';
                }),
              ),
      ),
    );
  }

  bool _matches(UntisEntity e) =>
      _query.isEmpty ||
      e.name.toLowerCase().contains(_query) ||
      e.longName.toLowerCase().contains(_query);

  Widget _buildSearch(AppController controller) {
    final l10n = context.l10n;
    final colors = context.colors;
    final all = _category.of(controller.masterData);
    final results = all.where(_matches).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        ContentWidth(
          maxWidth: 760,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in _Category.values)
                    ChoiceChip(
                      avatar: Icon(c.icon, size: 18),
                      label: Text(c.label(l10n)),
                      selected: _category == c,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _category = c),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _searchField(l10n.filterSearchHint),
              const SizedBox(height: 12),
              if (all.isEmpty)
                EmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: l10n.filterNoMasterData,
                  message: l10n.filterNoMasterDataHint,
                  compact: true,
                )
              else if (results.isEmpty)
                EmptyState(
                  icon: Icons.search_off,
                  title: l10n.filterNoResults,
                  message: l10n.filterNoResultsHint,
                  compact: true,
                )
              else
                SectionCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final (i, entity) in results.take(200).indexed) ...[
                        if (i > 0) Divider(height: 1, color: colors.border),
                        ListTile(
                          leading: CircleAvatar(
                            backgroundColor: colors.accent.withValues(alpha: 0.1),
                            foregroundColor: colors.accent,
                            child: Icon(_category.icon, size: 20),
                          ),
                          title: Text(entity.longName.isNotEmpty ? entity.longName : entity.name),
                          subtitle: entity.longName.isNotEmpty ? Text(entity.name) : null,
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _open(entity),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPlan(AppController controller) {
    final l10n = context.l10n;
    final dates = Dates.of(context);
    final monday = _monday!;
    final settings = controller.settings;
    final options = TimetableDisplayOptions(
      dimPast: settings.dimPastLessons,
      showPeriodNumbers: settings.timeAxisMode == 'periods',
      longTeacherNames: settings.preferLongTeacherNames,
      webUntisColors: controller.webUntisSubjectColors,
    );
    final lessons = controller.displayLessons(_lessons);
    final current = AppController.currentSchoolWeek(controller.now);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
          child: Row(
            children: [
              IconButton(
                tooltip: l10n.timetablePrevWeek,
                icon: const Icon(Icons.chevron_left),
                onPressed: () => _open(_entity!, monday.subtract(const Duration(days: 7))),
              ),
              Expanded(
                child: Text(
                  '${l10n.weekLabel(isoWeekNumber(monday))} · ${dates.weekRange(monday)}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              if (monday != current)
                TextButton(
                  onPressed: () => _open(_entity!, current),
                  child: Text(l10n.commonToday),
                ),
              IconButton(
                tooltip: l10n.timetableNextWeek,
                icon: const Icon(Icons.chevron_right),
                onPressed: () => _open(_entity!, monday.add(const Duration(days: 7))),
              ),
            ],
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: ErrorNotice(error: _error!),
          ),
        Expanded(
          child: !_loading && lessons.isEmpty && _error == null
              ? EmptyState(icon: Icons.event_busy_outlined, title: l10n.filterPlanEmpty)
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: WeekGrid(
                    monday: monday,
                    lessons: lessons,
                    timegrid: controller.masterData.timegrid,
                    options: options,
                    loading: _loading,
                    onLessonTap: (lesson, rect) => showLessonDetails(context, lesson, anchor: rect),
                  ),
                ),
        ),
      ],
    );
  }

  /// The moment free rooms and teacher locations are computed for.
  DateTime _moment(DateTime now) {
    final slot = _slotStart;
    if (slot == null) return now;
    return DateTime(now.year, now.month, now.day, slot ~/ 100, slot % 100 + 1);
  }

  Widget _dayStatus(AppController controller, String count) {
    final l10n = context.l10n;
    final now = NowScope.of(context);
    final colors = context.colors;
    final slots = controller.masterData.timegrid;
    final loaded = controller.hasSchoolDayFor(now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${l10n.filterAt(Dates.of(context).time(_moment(now)))} · $count',
                style: tabularStyle(TextStyle(fontSize: 13, color: colors.textSecondary)),
              ),
            ),
            OutlinedButton.icon(
              onPressed: controller.isLoading
                  ? null
                  : () => unawaited(controller.loadSchoolDaySnapshot(controller.now)),
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(loaded ? l10n.filterRefresh : l10n.filterLoadDay),
            ),
          ],
        ),
        if (slots.isNotEmpty) ...[
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: Text(l10n.filterNow),
                  selected: _slotStart == null,
                  onSelected: (_) => setState(() => _slotStart = null),
                ),
                for (final slot in slots) ...[
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: Text(
                      l10n.filterSlot(slot.name, formatUntisTime(slot.startTime)),
                      style: tabularStyle(const TextStyle()),
                    ),
                    selected: _slotStart == slot.startTime,
                    onSelected: (_) => setState(() => _slotStart = slot.startTime),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFreeRooms(AppController controller) {
    final l10n = context.l10n;
    final colors = context.colors;
    final now = NowScope.of(context);
    final rooms = controller.masterData.rooms;
    final free = TimetableAnalyzer.findFreeRooms(
      allRooms: rooms,
      dayLessons: controller.schoolDayLessons,
      timegrid: controller.masterData.timegrid,
      at: _moment(now),
    ).where((r) => _matches(r.room)).toList();
    final loaded = controller.hasSchoolDayFor(now);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        ContentWidth(
          maxWidth: 760,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _dayStatus(controller, l10n.filterFreeCount(loaded ? free.length : 0)),
              const SizedBox(height: 10),
              _searchField(l10n.filterSearchHint),
              const SizedBox(height: 12),
              if (rooms.isEmpty)
                EmptyState(
                  icon: Icons.meeting_room_outlined,
                  title: l10n.filterNoMasterData,
                  message: l10n.filterNoMasterDataHint,
                  compact: true,
                )
              else if (!loaded)
                controller.isLoading
                    ? const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : EmptyState(
                        icon: Icons.today_outlined,
                        title: l10n.filterLoadDay,
                        message: l10n.filterDayNotLoaded,
                        compact: true,
                      )
              else if (free.isEmpty)
                EmptyState(icon: Icons.meeting_room_outlined, title: l10n.filterNoResults, compact: true)
              else
                SectionCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final (i, result) in free.indexed) ...[
                        if (i > 0) Divider(height: 1, color: colors.border),
                        ListTile(
                          leading: Icon(
                            Icons.meeting_room_outlined,
                            color: result.freeUntilHhmm == null ? colors.signalSuccess : colors.signalChange,
                          ),
                          title: Text(result.room.name),
                          subtitle: Text([
                            if (result.room.longName.isNotEmpty && result.room.longName != result.room.name)
                              result.room.longName,
                            result.freeUntilHhmm == null
                                ? l10n.filterFreeRestOfDay
                                : l10n.filterFreeUntil(formatUntisTime(result.freeUntilHhmm!)),
                          ].join(' · ')),
                          trailing: IconButton(
                            tooltip: l10n.filterOpenPlan,
                            icon: const Icon(Icons.calendar_view_week_outlined),
                            onPressed: () {
                              setState(() {
                                _mode = _Mode.plans;
                                _category = _Category.room;
                              });
                              _open(result.room);
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTeachers(AppController controller) {
    final l10n = context.l10n;
    final colors = context.colors;
    final now = NowScope.of(context);
    final teachers = controller.masterData.teachers.where(_matches).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final loaded = controller.hasSchoolDayFor(now);
    final locations = [
      for (final t in teachers)
        TimetableAnalyzer.findTeacher(teacher: t, dayLessons: controller.schoolDayLessons, at: _moment(now)),
    ]..sort((a, b) {
        // Teachers with a lesson now first.
        final ac = a.currentLesson != null ? 0 : (a.nextLesson != null ? 1 : 2);
        final bc = b.currentLesson != null ? 0 : (b.nextLesson != null ? 1 : 2);
        return ac != bc ? ac.compareTo(bc) : a.teacher.name.compareTo(b.teacher.name);
      });

    String rooms(UntisLesson l) => l.rooms.map((r) => r.name).where((n) => n.isNotEmpty).join(', ');

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        ContentWidth(
          maxWidth: 760,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _dayStatus(controller, l10n.filterTeachersCount(teachers.length)),
              const SizedBox(height: 10),
              _searchField(l10n.filterSearchHint),
              const SizedBox(height: 12),
              if (controller.masterData.teachers.isEmpty)
                EmptyState(
                  icon: Icons.person_search_outlined,
                  title: l10n.filterNoMasterData,
                  message: l10n.filterNoMasterDataHint,
                  compact: true,
                )
              else if (!loaded && !controller.isLoading)
                EmptyState(
                  icon: Icons.today_outlined,
                  title: l10n.filterLoadDay,
                  message: l10n.filterDayNotLoaded,
                  compact: true,
                )
              else if (locations.isEmpty)
                EmptyState(icon: Icons.search_off, title: l10n.filterNoResults, compact: true)
              else
                SectionCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final (i, loc) in locations.take(200).indexed) ...[
                        if (i > 0) Divider(height: 1, color: colors.border),
                        ListTile(
                          leading: CircleAvatar(
                            backgroundColor: (loc.currentLesson != null ? colors.accent : colors.textTertiary)
                                .withValues(alpha: 0.12),
                            foregroundColor: loc.currentLesson != null ? colors.accent : colors.textTertiary,
                            child: Text(
                              loc.teacher.name.length > 3 ? loc.teacher.name.substring(0, 3) : loc.teacher.name,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                          title: Text(loc.teacher.longName.isNotEmpty ? loc.teacher.longName : loc.teacher.name),
                          subtitle: Text(
                            loc.currentLesson != null
                                ? l10n.filterTeacherNow(rooms(loc.currentLesson!), loc.currentLesson!.subjectLabel)
                                : loc.nextLesson != null
                                    ? '${l10n.filterTeacherFree} · ${l10n.filterTeacherNext(formatUntisTime(loc.nextLesson!.startTime), rooms(loc.nextLesson!))}'
                                    : l10n.filterTeacherDone,
                          ),
                          onTap: loc.currentLesson != null
                              ? () => showLessonDetails(context, loc.currentLesson!)
                              : null,
                          trailing: IconButton(
                            tooltip: l10n.filterOpenPlan,
                            icon: const Icon(Icons.calendar_view_week_outlined),
                            onPressed: () {
                              setState(() {
                                _mode = _Mode.plans;
                                _category = _Category.teacher;
                              });
                              _open(loc.teacher);
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
