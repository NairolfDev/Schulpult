import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:units/core/models/planner.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/planner_logic.dart';
import 'package:units/core/storage/local_cache.dart';

/// Personal to-dos, homework ticks and notes of the active profile. Kept on
/// the device only (snapshot key `planner`, survives "clear cache").
class PlannerStore extends ChangeNotifier {
  PlannerStore({required this._cache, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  static const snapshotKey = 'planner';

  final LocalCache _cache;
  final DateTime Function() _clock;
  final _random = math.Random();

  PlannerData _data = const PlannerData();
  String _scope = '';
  bool _persist = false;

  PlannerData get data => _data;

  /// Profile whose data is fully loaded (empty while switching).
  String get loadedScope => _loadedScope;
  String _loadedScope = '';

  /// Loads the planner of [scope]. Without [persist] (demo) nothing is
  /// written and [seed] is used.
  Future<void> load(String scope, {required bool persist, PlannerData? seed}) async {
    _scope = scope;
    _persist = persist;
    _loadedScope = '';
    if (persist) {
      final raw = await _cache.loadSnapshot(scope, snapshotKey);
      _data = raw == null ? const PlannerData() : PlannerData.fromJson(raw);
    } else {
      _data = seed ?? const PlannerData();
    }
    _loadedScope = scope;
    notifyListeners();
  }

  void reset() {
    _scope = '';
    _loadedScope = '';
    _persist = false;
    _data = const PlannerData();
    notifyListeners();
  }

  /// Replaces everything (used by backup import).
  Future<void> replace(PlannerData data) => _update(data);

  Future<void> _update(PlannerData next) async {
    _data = next;
    notifyListeners();
    if (_persist && _scope.isNotEmpty) {
      await _cache.saveSnapshot(_scope, snapshotKey, next.toJson());
    }
  }

  // -- To-dos ----------------------------------------------------------------

  List<TodoItem> get todos => PlannerLogic.sortTodos(_data.todos);
  List<TodoItem> get openTodos => todos.where((t) => !t.done).toList(growable: false);

  List<TodoItem> todosDueOn(DateTime day) =>
      openTodos.where((t) => t.isDueOn(day)).toList(growable: false);

  List<TodoItem> overdueTodos(DateTime now) =>
      openTodos.where((t) => t.isOverdue(now)).toList(growable: false);

  bool hasStudyPlan(int examId) => _data.todos.any((t) => t.examId == examId);

  String newId() =>
      '${_clock().microsecondsSinceEpoch.toRadixString(36)}${_random.nextInt(1 << 20).toRadixString(36)}';

  Future<void> upsertTodo(TodoItem todo) {
    final list = [..._data.todos];
    final index = list.indexWhere((t) => t.id == todo.id);
    if (index >= 0) {
      list[index] = todo;
    } else {
      list.add(todo);
    }
    return _update(_data.copyWith(todos: list));
  }

  Future<void> addTodos(Iterable<TodoItem> todos) =>
      _update(_data.copyWith(todos: [..._data.todos, ...todos]));

  Future<void> deleteTodo(String id) =>
      _update(_data.copyWith(todos: _data.todos.where((t) => t.id != id).toList()));

  Future<void> deleteStudyPlan(int examId) => _update(
        _data.copyWith(todos: _data.todos.where((t) => t.examId != examId).toList()),
      );

  Future<void> toggleTodo(String id) {
    final todo = _todo(id);
    if (todo == null) return Future.value();
    final done = !todo.done;
    return upsertTodo(todo.copyWith(done: done, doneAt: done ? _clock() : null));
  }

  Future<void> toggleChecklistItem(String id, int index) {
    final todo = _todo(id);
    if (todo == null || index < 0 || index >= todo.checklist.length) return Future.value();
    final list = [...todo.checklist];
    list[index] = list[index].copyWith(done: !list[index].done);
    final allDone = list.every((c) => c.done);
    return upsertTodo(todo.copyWith(
      checklist: list,
      done: allDone,
      doneAt: allDone ? (todo.doneAt ?? _clock()) : null,
    ));
  }

  Future<void> clearDone() =>
      _update(_data.copyWith(todos: _data.todos.where((t) => !t.done).toList()));

  TodoItem? _todo(String id) {
    for (final t in _data.todos) {
      if (t.id == id) return t;
    }
    return null;
  }

  // -- Homework ----------------------------------------------------------------

  bool isHomeworkDone(UntisHomework homework) =>
      homework.completed || _data.homeworkDone.contains(homework.id);

  Future<void> setHomeworkDone(int id, bool done) {
    final set = {..._data.homeworkDone};
    done ? set.add(id) : set.remove(id);
    return _update(_data.copyWith(homeworkDone: set));
  }

  // -- Notes -------------------------------------------------------------------

  String note(String key) => _data.notes[key] ?? '';

  bool hasLessonNote(UntisLesson lesson) =>
      _data.notes.containsKey(NoteKeys.lesson(lesson));

  Future<void> setNote(String key, String text) {
    final notes = {..._data.notes};
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      notes.remove(key);
    } else {
      notes[key] = trimmed;
    }
    return _update(_data.copyWith(notes: notes));
  }

  /// Sample data for the demo profile.
  static PlannerData demoSample(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    DateTime day(int offset) => DateTime(today.year, today.month, today.day + offset);
    return PlannerData(
      todos: [
        TodoItem(
          id: 'demo-1',
          title: 'Referat Netzwerktechnik vorbereiten',
          subject: 'NVS',
          due: day(2),
          createdAt: day(-3),
          checklist: const [
            ChecklistItem(text: 'Quellen sammeln', done: true),
            ChecklistItem(text: 'Folien erstellen'),
            ChecklistItem(text: 'Probevortrag'),
          ],
        ),
        TodoItem(
          id: 'demo-2',
          title: 'Bücher in die Bibliothek zurückbringen',
          due: day(0),
          createdAt: day(-1),
        ),
        TodoItem(
          id: 'demo-3',
          title: 'Anmeldung Robotik-Wettbewerb',
          createdAt: day(-2),
          done: true,
          doneAt: day(-1),
        ),
      ],
      notes: const {
        'S:POS': 'Projektgruppe: Anna, Ben, Max. Repo im Moodle verlinkt.',
      },
    );
  }
}
