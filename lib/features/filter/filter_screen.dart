import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/features/shell/app_shell.dart';
import 'package:units/state/app_controller.dart';

enum _FilterMode { timetable, freeRooms, teacherFinder }

enum _EntityCategory {
  teacher(label: 'Lehrer', type: 2),
  klasse(label: 'Klasse', type: 1),
  room(label: 'Raum', type: 4),
  subject(label: 'Fach', type: 3);

  const _EntityCategory({required this.label, required this.type});

  final String label;
  final int type;
}

/// Filter, free-room finder, and teacher-location finder screen.
class FilterScreen extends StatefulWidget {
  const FilterScreen({
    super.key,
    this.nowOverride,
    this.controller,
  });

  final DateTime? nowOverride;
  final AppController? controller;

  @override
  State<FilterScreen> createState() => _FilterScreenState();
}

class _FilterScreenState extends State<FilterScreen> {
  _FilterMode _mode = _FilterMode.timetable;
  _EntityCategory _category = _EntityCategory.teacher;

  final TextEditingController _timetableSearchController =
      TextEditingController();
  final TextEditingController _roomSearchController = TextEditingController();
  final TextEditingController _teacherSearchController =
      TextEditingController();

  String _timetableQuery = '';
  String _roomQuery = '';
  String _teacherQuery = '';

  UntisEntity? _selectedEntity;
  late DateTime _selectedWeekStart;
  List<UntisLesson> _filteredLessons = const [];
  bool _loadingTimetable = false;
  String? _timetableError;
  bool _snapshotAutoRequested = false;

  DateTime get _now => widget.nowOverride ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _selectedWeekStart = AppController.mondayOf(_now);
  }

  @override
  void dispose() {
    _timetableSearchController.dispose();
    _roomSearchController.dispose();
    _teacherSearchController.dispose();
    super.dispose();
  }

  void _selectMode(_FilterMode nextMode, AppController controller) {
    if (_mode == nextMode) return;
    setState(() {
      _mode = nextMode;
    });
    if ((nextMode == _FilterMode.freeRooms ||
            nextMode == _FilterMode.teacherFinder) &&
        controller.schoolDayLessons.isEmpty &&
        !_snapshotAutoRequested &&
        !controller.isLoading) {
      _snapshotAutoRequested = true;
      unawaited(controller.loadSchoolDaySnapshot(_now));
    }
  }

  Future<void> _loadEntityTimetable(
    AppController controller,
    UntisEntity entity,
    DateTime weekStart,
  ) async {
    final normalized = UntisEntity(
      id: entity.id,
      name: entity.name,
      longName: entity.longName,
      type: entity.type != 0 ? entity.type : _category.type,
    );
    final normalizedWeek = AppController.mondayOf(weekStart);

    setState(() {
      _selectedEntity = normalized;
      _selectedWeekStart = normalizedWeek;
      _loadingTimetable = true;
      _timetableError = null;
    });

    try {
      final lessons =
          await controller.loadFilteredTimetable(normalized, normalizedWeek);
      if (!mounted) return;
      setState(() {
        _filteredLessons = lessons;
        _loadingTimetable = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _filteredLessons = const [];
        _loadingTimetable = false;
        _timetableError = e.toString();
      });
    }
  }

  List<UntisEntity> _entitiesForCategory(MasterData masterData) {
    switch (_category) {
      case _EntityCategory.teacher:
        return masterData.teachers;
      case _EntityCategory.klasse:
        return masterData.klassen;
      case _EntityCategory.room:
        return masterData.rooms;
      case _EntityCategory.subject:
        return masterData.subjects;
    }
  }

  @override
  Widget build(BuildContext context) {
    final injected = widget.controller;
    if (injected != null) {
      return ListenableBuilder(
        listenable: injected,
        builder: (context, _) => _buildContent(context, injected),
      );
    }
    return _buildContent(context, AppScope.of(context));
  }

  Widget _buildContent(BuildContext context, AppController controller) {
    final colors = context.colors;
    final permissionNotice = controller.permissionNotices['filter'];

    return Scaffold(
      backgroundColor: colors.canvas,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Filter & Suche',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                _ModeSegmentedBar(
                  selected: _mode,
                  onChanged: (mode) => _selectMode(mode, controller),
                ),
                if (permissionNotice != null &&
                    permissionNotice.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _PermissionBanner(message: permissionNotice),
                ],
              ],
            ),
          ),
          Expanded(
            child: switch (_mode) {
              _FilterMode.timetable =>
                _buildTimetableFilterMode(context, controller),
              _FilterMode.freeRooms => _buildFreeRoomsMode(context, controller),
              _FilterMode.teacherFinder =>
                _buildTeacherFinderMode(context, controller),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTimetableFilterMode(
    BuildContext context,
    AppController controller,
  ) {
    final colors = context.colors;
    final allEntities = _entitiesForCategory(controller.masterData);
    final query = _timetableQuery.trim().toLowerCase();
    final filteredEntities = query.isEmpty
        ? allEntities
        : allEntities.where((entity) {
            return entity.name.toLowerCase().contains(query) ||
                entity.longName.toLowerCase().contains(query);
          }).toList(growable: false);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final cat in _EntityCategory.values)
              ChoiceChip(
                label: Text(cat.label),
                selected: _category == cat,
                showCheckmark: false,
                selectedColor: colors.accent.withValues(alpha: 0.14),
                backgroundColor: colors.surface,
                side: BorderSide(
                  color: _category == cat ? colors.accent : colors.border,
                ),
                labelStyle: TextStyle(
                  fontSize: 13,
                  fontWeight:
                      _category == cat ? FontWeight.w600 : FontWeight.w500,
                  color:
                      _category == cat ? colors.accent : colors.textSecondary,
                ),
                onSelected: (_) {
                  setState(() {
                    _category = cat;
                    _selectedEntity = null;
                    _filteredLessons = const [];
                    _timetableError = null;
                  });
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _timetableSearchController,
          decoration: InputDecoration(
            hintText: '${_category.label} suchen (Name oder Kürzel)…',
            prefixIcon: const Icon(Icons.search, size: 20),
            suffixIcon: _timetableQuery.isNotEmpty
                ? IconButton(
                    tooltip: 'Suche leeren',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      _timetableSearchController.clear();
                      setState(() {
                        _timetableQuery = '';
                      });
                    },
                  )
                : null,
          ),
          onChanged: (value) {
            setState(() {
              _timetableQuery = value;
              if (_selectedEntity != null) {
                _selectedEntity = null;
                _filteredLessons = const [];
              }
            });
          },
        ),
        const SizedBox(height: 12),
        if (_selectedEntity == null) ...[
          if (filteredEntities.isEmpty)
            _EmptyStateCard(
              icon: Icons.manage_search,
              title: 'Keine ${_category.label} gefunden',
              subtitle: allEntities.isEmpty
                  ? 'Stammdaten enthalten keine Einträge für ${_category.label}.'
                  : 'Suchbegriff anpassen, um Ergebnisse anzuzeigen.',
            )
          else
            Card(
              child: Column(
                children: [
                  for (var i = 0; i < filteredEntities.length; i++) ...[
                    if (i > 0)
                      Divider(height: 1, thickness: 1, color: colors.border),
                    _EntityResultTile(
                      entity: filteredEntities[i],
                      onTap: () => unawaited(
                        _loadEntityTimetable(
                          controller,
                          filteredEntities[i],
                          _selectedWeekStart,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ] else ...[
          _SelectedEntityHeader(
            entity: _selectedEntity!,
            categoryLabel: _category.label,
            onClear: () {
              setState(() {
                _selectedEntity = null;
                _filteredLessons = const [];
                _timetableError = null;
              });
            },
          ),
          const SizedBox(height: 10),
          _WeekNavigatorBar(
            weekStart: _selectedWeekStart,
            onPrevious: () => unawaited(
              _loadEntityTimetable(
                controller,
                _selectedEntity!,
                _selectedWeekStart.subtract(const Duration(days: 7)),
              ),
            ),
            onNext: () => unawaited(
              _loadEntityTimetable(
                controller,
                _selectedEntity!,
                _selectedWeekStart.add(const Duration(days: 7)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_loadingTimetable)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_timetableError != null)
            _EmptyStateCard(
              icon: Icons.error_outline,
              title: 'Stundenplan konnte nicht geladen werden',
              subtitle: _timetableError!,
            )
          else
            ..._buildGroupedWeekDays(context, _filteredLessons),
        ],
      ],
    );
  }

  List<Widget> _buildGroupedWeekDays(
    BuildContext context,
    List<UntisLesson> lessons,
  ) {
    final colors = context.colors;
    const dayNames = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag'];

    final byDate = <int, List<UntisLesson>>{};
    for (final lesson in lessons) {
      byDate.putIfAbsent(lesson.date, () => <UntisLesson>[]).add(lesson);
    }
    for (final list in byDate.values) {
      list.sort((a, b) {
        final s = a.startTime.compareTo(b.startTime);
        if (s != 0) return s;
        return a.endTime.compareTo(b.endTime);
      });
    }

    return [
      for (var offset = 0; offset < 5; offset++)
        Builder(
          builder: (context) {
            final day = _selectedWeekStart.add(Duration(days: offset));
            final dayKey = formatUntisDate(day);
            final dayLessons = byDate[dayKey] ?? const <UntisLesson>[];
            final dateLabel = _formatShortDate(day);

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            dayNames[offset],
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: colors.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            dateLabel,
                            style: tabularStyle(
                              TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${dayLessons.length} Std.',
                            style: tabularStyle(
                              TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (dayLessons.isEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Keine Stunden',
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.textSecondary,
                          ),
                        ),
                      ] else ...[
                        const SizedBox(height: 10),
                        for (var i = 0; i < dayLessons.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 16,
                              thickness: 1,
                              color: colors.border,
                            ),
                          _FilteredLessonRow(lesson: dayLessons[i]),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
    ];
  }

  Widget _buildFreeRoomsMode(BuildContext context, AppController controller) {
    final colors = context.colors;
    final at = _now;
    final allRooms = controller.masterData.rooms;
    final freeRooms = TimetableAnalyzer.findFreeRooms(
      allRooms: allRooms,
      dayLessons: controller.schoolDayLessons,
      timegrid: controller.masterData.timegrid,
      at: at,
    );

    final query = _roomQuery.trim().toLowerCase();
    final matching = query.isEmpty
        ? freeRooms
        : freeRooms.where((entry) {
            return entry.room.name.toLowerCase().contains(query) ||
                entry.room.longName.toLowerCase().contains(query);
          }).toList(growable: false);

    final nowLabel = _formatClock(at);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Stand $nowLabel · ${matching.length} frei',
                style: tabularStyle(
                  TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: controller.isLoading
                  ? null
                  : () {
                      _snapshotAutoRequested = true;
                      unawaited(controller.loadSchoolDaySnapshot(_now));
                    },
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(
                controller.schoolDayLessons.isEmpty
                    ? 'Tagesplan laden'
                    : 'Aktualisieren',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _roomSearchController,
          decoration: InputDecoration(
            hintText: 'Raum suchen (z. B. E04, EDV)…',
            prefixIcon: const Icon(Icons.search, size: 20),
            suffixIcon: _roomQuery.isNotEmpty
                ? IconButton(
                    tooltip: 'Suche leeren',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      _roomSearchController.clear();
                      setState(() {
                        _roomQuery = '';
                      });
                    },
                  )
                : null,
          ),
          onChanged: (value) {
            setState(() {
              _roomQuery = value;
            });
          },
        ),
        const SizedBox(height: 12),
        if (controller.isLoading && controller.schoolDayLessons.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (allRooms.isEmpty)
          const _EmptyStateCard(
            icon: Icons.meeting_room_outlined,
            title: 'Keine Räume verfügbar',
            subtitle: 'Stammdaten enthalten keine Raumliste.',
          )
        else if (matching.isEmpty)
          const _EmptyStateCard(
            icon: Icons.meeting_room_outlined,
            title: 'Keine freien Räume gefunden',
            subtitle: 'Suchbegriff anpassen oder Tagesplan aktualisieren.',
          )
        else
          Card(
            child: Column(
              children: [
                for (var i = 0; i < matching.length; i++) ...[
                  if (i > 0)
                    Divider(height: 1, thickness: 1, color: colors.border),
                  _FreeRoomTile(result: matching[i]),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildTeacherFinderMode(
    BuildContext context,
    AppController controller,
  ) {
    final colors = context.colors;
    final at = _now;
    final allTeachers = controller.masterData.teachers;
    final query = _teacherQuery.trim().toLowerCase();
    final matchingTeachers = query.isEmpty
        ? allTeachers
        : allTeachers.where((teacher) {
            return teacher.name.toLowerCase().contains(query) ||
                teacher.longName.toLowerCase().contains(query);
          }).toList(growable: false);

    final locations = matchingTeachers
        .map(
          (teacher) => TimetableAnalyzer.findTeacher(
            teacher: teacher,
            dayLessons: controller.schoolDayLessons,
            at: at,
          ),
        )
        .toList(growable: false);

    final nowLabel = _formatClock(at);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Stand $nowLabel · ${locations.length} Lehrkräfte',
                style: tabularStyle(
                  TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: controller.isLoading
                  ? null
                  : () {
                      _snapshotAutoRequested = true;
                      unawaited(controller.loadSchoolDaySnapshot(_now));
                    },
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(
                controller.schoolDayLessons.isEmpty
                    ? 'Tagesplan laden'
                    : 'Aktualisieren',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _teacherSearchController,
          decoration: InputDecoration(
            hintText: 'Lehrkraft suchen (Kürzel oder Nachname)…',
            prefixIcon: const Icon(Icons.search, size: 20),
            suffixIcon: _teacherQuery.isNotEmpty
                ? IconButton(
                    tooltip: 'Suche leeren',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      _teacherSearchController.clear();
                      setState(() {
                        _teacherQuery = '';
                      });
                    },
                  )
                : null,
          ),
          onChanged: (value) {
            setState(() {
              _teacherQuery = value;
            });
          },
        ),
        const SizedBox(height: 12),
        if (controller.isLoading && controller.schoolDayLessons.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (allTeachers.isEmpty)
          const _EmptyStateCard(
            icon: Icons.person_search_outlined,
            title: 'Keine Lehrkräfte verfügbar',
            subtitle: 'Stammdaten enthalten keine Lehrerliste.',
          )
        else if (locations.isEmpty)
          const _EmptyStateCard(
            icon: Icons.person_search_outlined,
            title: 'Keine Treffer',
            subtitle: 'Suchbegriff anpassen.',
          )
        else
          Card(
            child: Column(
              children: [
                for (var i = 0; i < locations.length; i++) ...[
                  if (i > 0)
                    Divider(height: 1, thickness: 1, color: colors.border),
                  _TeacherLocationTile(location: locations[i]),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _ModeSegmentedBar extends StatelessWidget {
  const _ModeSegmentedBar({
    required this.selected,
    required this.onChanged,
  });

  final _FilterMode selected;
  final ValueChanged<_FilterMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    Widget segment(_FilterMode mode, String label) {
      final isSelected = selected == mode;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => onChanged(mode),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            decoration: BoxDecoration(
              color: isSelected ? colors.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: isSelected
                  ? Border.all(color: colors.border)
                  : Border.all(color: Colors.transparent),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected ? colors.accent : colors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceNested,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          segment(_FilterMode.timetable, 'Stundenplan-Filter'),
          segment(_FilterMode.freeRooms, 'Freie Räume'),
          segment(_FilterMode.teacherFinder, 'Lehrer-Finder'),
        ],
      ),
    );
  }
}

class _PermissionBanner extends StatelessWidget {
  const _PermissionBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.signalChange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.signalChange.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline, size: 18, color: colors.signalChange),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 13,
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

class _EntityResultTile extends StatelessWidget {
  const _EntityResultTile({
    required this.entity,
    required this.onTap,
  });

  final UntisEntity entity;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasLong =
        entity.longName.isNotEmpty && entity.longName != entity.name;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entity.name,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                  if (hasLong) ...[
                    const SizedBox(height: 2),
                    Text(
                      entity.longName,
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 20, color: colors.textSecondary),
          ],
        ),
      ),
    );
  }
}

class _SelectedEntityHeader extends StatelessWidget {
  const _SelectedEntityHeader({
    required this.entity,
    required this.categoryLabel,
    required this.onClear,
  });

  final UntisEntity entity;
  final String categoryLabel;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasLong =
        entity.longName.isNotEmpty && entity.longName != entity.name;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$categoryLabel · ${entity.name}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                  if (hasLong) ...[
                    const SizedBox(height: 2),
                    Text(
                      entity.longName,
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            TextButton(
              onPressed: onClear,
              child: const Text('Wechseln'),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeekNavigatorBar extends StatelessWidget {
  const _WeekNavigatorBar({
    required this.weekStart,
    required this.onPrevious,
    required this.onNext,
  });

  final DateTime weekStart;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final weekEnd = weekStart.add(const Duration(days: 4));
    final rangeLabel =
        '${_formatShortDate(weekStart)} – ${_formatShortDate(weekEnd)}.${weekEnd.year}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Vorherige Woche',
            onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Text(
              rangeLabel,
              textAlign: TextAlign.center,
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
            tooltip: 'Nächste Woche',
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}

class _FilteredLessonRow extends StatelessWidget {
  const _FilteredLessonRow({required this.lesson});

  final UntisLesson lesson;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final subject = lesson.subjects.isNotEmpty
        ? lesson.subjects.map((e) => e.name).join('/')
        : (lesson.lessonText?.isNotEmpty == true ? lesson.lessonText! : 'Stunde');
    final teachers = lesson.teachers.map((e) => e.name).join(', ');
    final rooms = lesson.rooms.map((e) => e.name).join(', ');
    final classes = lesson.classes.map((e) => e.name).join(', ');

    final metaParts = <String>[
      if (classes.isNotEmpty) classes,
      if (teachers.isNotEmpty) teachers,
      if (rooms.isNotEmpty) rooms,
    ];

    final isSubst = lesson.isIrregular ||
        (lesson.substText != null && lesson.substText!.isNotEmpty);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 96,
          child: Text(
            '${formatUntisTime(lesson.startTime)}–${formatUntisTime(lesson.endTime)}',
            style: tabularStyle(
              TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: lesson.isCancelled
                    ? colors.textSecondary
                    : colors.textPrimary,
                decoration:
                    lesson.isCancelled ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      subject,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: lesson.isCancelled
                            ? colors.textSecondary
                            : colors.textPrimary,
                        decoration: lesson.isCancelled
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                  if (lesson.isCancelled)
                    _StatusBadge(
                      text: '× Entfall',
                      color: colors.signalDanger,
                    )
                  else if (isSubst)
                    _StatusBadge(
                      text: '↕ Vertretung',
                      color: colors.signalChange,
                    ),
                ],
              ),
              if (metaParts.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  metaParts.join(' · '),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: colors.textSecondary,
                  ),
                ),
              ],
              if (lesson.substText != null &&
                  lesson.substText!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  lesson.substText!,
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.signalChange,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _FreeRoomTile extends StatelessWidget {
  const _FreeRoomTile({required this.result});

  final FreeRoomResult result;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final room = result.room;
    final hasLong = room.longName.isNotEmpty && room.longName != room.name;
    final durationText = result.freeUntilHhmm != null
        ? 'bis ${formatUntisTime(result.freeUntilHhmm!)}'
        : 'Rest des Tages frei';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  room.name,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                if (hasLong) ...[
                  const SizedBox(height: 2),
                  Text(
                    room.longName,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _StatusBadge(
                text: '✓ Frei',
                color: colors.signalSuccess,
              ),
              const SizedBox(height: 4),
              Text(
                durationText,
                style: tabularStyle(
                  TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TeacherLocationTile extends StatelessWidget {
  const _TeacherLocationTile({required this.location});

  final TeacherLocation location;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final teacher = location.teacher;
    final hasLong =
        teacher.longName.isNotEmpty && teacher.longName != teacher.name;
    final current = location.currentLesson;
    final next = location.nextLesson;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  teacher.name,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                if (hasLong) ...[
                  const SizedBox(height: 2),
                  Text(
                    teacher.longName,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                if (current != null)
                  _TeacherLessonDetail(
                    lesson: current,
                    prefix: 'Raum',
                    accentColor: colors.textPrimary,
                  )
                else ...[
                  Text(
                    'Aktuell nicht im Unterricht',
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.textSecondary,
                    ),
                  ),
                  if (next != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      _nextLessonSummary(next),
                      style: tabularStyle(
                        TextStyle(
                          fontSize: 12.5,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (current != null)
            _StatusBadge(
              text: '● Im Unterricht',
              color: colors.accent,
            )
          else
            _StatusBadge(
              text: '○ Frei',
              color: colors.textSecondary,
            ),
        ],
      ),
    );
  }

  String _nextLessonSummary(UntisLesson next) {
    final time = formatUntisTime(next.startTime);
    final rooms = next.rooms.map((r) => r.name).join(', ');
    final classes = next.classes.map((c) => c.name).join(', ');
    final parts = <String>[
      'Nächste: $time',
      if (rooms.isNotEmpty) 'Raum $rooms',
      if (classes.isNotEmpty) classes,
    ];
    return parts.join(' · ');
  }
}

class _TeacherLessonDetail extends StatelessWidget {
  const _TeacherLessonDetail({
    required this.lesson,
    required this.prefix,
    required this.accentColor,
  });

  final UntisLesson lesson;
  final String prefix;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final rooms = lesson.rooms.map((r) => r.name).join(', ');
    final classes = lesson.classes.map((c) => c.name).join(', ');
    final subjects = lesson.subjects.map((s) => s.name).join('/');
    final time =
        '${formatUntisTime(lesson.startTime)}–${formatUntisTime(lesson.endTime)}';

    final parts = <String>[
      if (rooms.isNotEmpty) '$prefix $rooms' else '$prefix -',
      if (classes.isNotEmpty) classes,
      if (subjects.isNotEmpty) subjects,
      time,
    ];

    return Text(
      parts.join(' · '),
      style: tabularStyle(
        TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: accentColor,
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.text,
    required this.color,
  });

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _EmptyStateCard extends StatelessWidget {
  const _EmptyStateCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(icon, size: 28, color: colors.textSecondary),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatShortDate(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day.$month';
}

String _formatClock(DateTime dt) {
  final h = dt.hour.toString().padLeft(2, '0');
  final m = dt.minute.toString().padLeft(2, '0');
  return '$h:$m';
}
