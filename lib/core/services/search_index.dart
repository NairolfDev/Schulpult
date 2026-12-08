import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/models/grades.dart';
import 'package:units/core/models/planner.dart';
import 'package:units/core/models/untis_models.dart';

/// What a search hit points to. Groups are shown in this order.
enum SearchKind {
  action,
  todo,
  exam,
  homework,
  material,
  subject,
  teacher,
  room,
  klasse,
  message,
  note,
  grade,
  setting,
}

/// One hit of the global search.
class SearchHit {
  const SearchHit({
    required this.kind,
    required this.title,
    this.subtitle = '',
    required this.score,
    this.route,
    this.entity,
    this.id,
  });

  final SearchKind kind;
  final String title;
  final String subtitle;

  /// Higher is better.
  final int score;

  /// Location to open (go_router), if any.
  final String? route;

  /// Teacher/room/class to open in the filter.
  final UntisEntity? entity;

  /// Id of the item (to-do id, message id, …).
  final String? id;
}

/// A static entry (screen, setting, action) that can be found by name.
class SearchShortcut {
  const SearchShortcut({
    required this.title,
    required this.route,
    this.keywords = '',
    this.kind = SearchKind.setting,
  });

  final String title;
  final String route;
  final String keywords;
  final SearchKind kind;
}

/// An Eduvidual file or link: found by its title or file name, opens the
/// subject's (or course's) materials.
typedef SearchMaterial = ({String title, String fileName, String subject, String route});

/// Everything the search looks through.
class SearchSources {
  const SearchSources({
    this.master = const MasterData(),
    this.exams = const [],
    this.homeworks = const [],
    this.assignments = const [],
    this.materials = const [],
    this.messages = const [],
    this.todos = const [],
    this.notes = const {},
    this.grades = const [],
    this.shortcuts = const [],
    this.subjectNames = const {},
  });

  final MasterData master;
  final List<UntisExam> exams;
  final List<UntisHomework> homeworks;

  /// Eduvidual assignments (listed with the homework).
  final List<EduvidualAssignment> assignments;
  final List<SearchMaterial> materials;
  final List<UntisMessage> messages;
  final List<TodoItem> todos;
  final Map<String, String> notes;
  final List<GradeEntry> grades;
  final List<SearchShortcut> shortcuts;

  /// Short subject code → long name.
  final Map<String, String> subjectNames;
}

/// Pure global search: normalizes umlauts, matches every query word and ranks
/// exact > prefix > word start > substring.
abstract final class SearchIndex {
  static String normalize(String text) {
    final lower = text.toLowerCase();
    final buffer = StringBuffer();
    for (final rune in lower.runes) {
      final c = String.fromCharCode(rune);
      buffer.write(switch (c) {
        'ä' || 'á' || 'à' || 'â' => 'a',
        'ö' || 'ó' || 'ò' || 'ô' => 'o',
        'ü' || 'ú' || 'ù' || 'û' => 'u',
        'é' || 'è' || 'ê' || 'ë' => 'e',
        'í' || 'ì' || 'î' || 'ï' => 'i',
        'ß' => 'ss',
        _ => c,
      });
    }
    return buffer.toString();
  }

  /// Score of [fields] (most important first) for [query]; 0 = no match.
  /// Every query word must match one of the fields.
  static int score(String query, List<String> fields) {
    final words = normalize(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return 0;
    final normalized = [for (final f in fields) normalize(f)];
    var total = 0;
    for (final word in words) {
      var best = 0;
      for (var i = 0; i < normalized.length; i++) {
        final field = normalized[i];
        if (field.isEmpty) continue;
        final weight = i == 0 ? 3 : (i == 1 ? 2 : 1);
        int s;
        if (field == word) {
          s = 100;
        } else if (field.startsWith(word)) {
          s = 60;
        } else if (RegExp('(^|[^a-z0-9])${RegExp.escape(word)}').hasMatch(field)) {
          s = 40;
        } else if (word.length >= 2 && field.contains(word)) {
          s = 20;
        } else {
          s = 0;
        }
        if (s * weight > best) best = s * weight;
      }
      if (best == 0) return 0;
      total += best;
    }
    return total;
  }

  static List<SearchHit> search(
    String query,
    SearchSources sources, {
    int perKind = 6,
    DateTime? now,
  }) {
    if (query.trim().isEmpty) return const [];
    final hits = <SearchHit>[];
    void add(SearchHit Function(int score) build, List<String> fields, {int bonus = 0}) {
      final s = score(query, fields);
      if (s > 0) hits.add(build(s + bonus));
    }

    String subjectLabel(String code) {
      final long = sources.subjectNames[code.toUpperCase()] ?? '';
      return long.isNotEmpty && long != code ? '$long ($code)' : code;
    }

    final today = now == null ? 0 : formatUntisDate(now);

    for (final s in sources.shortcuts) {
      add(
        (score) => SearchHit(kind: s.kind, title: s.title, score: score, route: s.route),
        [s.title, s.keywords],
      );
    }
    for (final t in sources.todos) {
      add(
        (score) => SearchHit(
          kind: SearchKind.todo,
          title: t.title,
          subtitle: subjectLabel(t.subject),
          score: score,
          route: '/tasks?tab=mine',
          id: t.id,
        ),
        [t.title, t.subject, sources.subjectNames[t.subject.toUpperCase()] ?? '', t.note],
        bonus: t.done ? 0 : 5,
      );
    }
    for (final e in sources.exams) {
      add(
        (score) => SearchHit(
          kind: SearchKind.exam,
          title: [subjectLabel(e.subject), if (e.name.isNotEmpty) e.name].join(' · '),
          subtitle: [if (e.examType.isNotEmpty) e.examType, if (e.text.isNotEmpty) e.text].join(' · '),
          score: score,
          route: '/tasks?tab=exams',
          id: '${e.id}',
        ),
        [e.name, e.subject, sources.subjectNames[e.subject.toUpperCase()] ?? '', e.examType, e.text],
        bonus: e.date >= today ? 10 : 0,
      );
    }
    for (final h in sources.homeworks) {
      add(
        (score) => SearchHit(
          kind: SearchKind.homework,
          title: h.text.isNotEmpty ? h.text : subjectLabel(h.subject),
          subtitle: subjectLabel(h.subject),
          score: score,
          route: '/tasks?tab=homework',
          id: '${h.id}',
        ),
        [h.text, h.subject, sources.subjectNames[h.subject.toUpperCase()] ?? '', h.remark],
        bonus: h.dueDate >= today ? 5 : 0,
      );
    }
    for (final a in sources.assignments) {
      final code = subjectCodeFor(a.courseName, sources.subjectNames);
      add(
        (score) => SearchHit(
          kind: SearchKind.homework,
          title: a.name,
          subtitle: code != null ? subjectLabel(code) : (parseSjCourse(a.courseName)?.rest ?? a.courseName),
          score: score,
          route: '/tasks?tab=homework',
          id: 'edu-${a.cmid}',
        ),
        [a.name, a.courseName, code ?? '', if (code != null) sources.subjectNames[code] ?? ''],
        bonus: a.due != null && formatUntisDate(a.due!) >= today ? 5 : 0,
      );
    }
    for (final m in sources.materials) {
      add(
        (score) => SearchHit(kind: SearchKind.material, title: m.title, subtitle: m.subject, score: score, route: m.route),
        [m.title, m.fileName],
      );
    }
    for (final s in sources.master.subjects) {
      add(
        (score) => SearchHit(
          kind: SearchKind.subject,
          title: s.longName.isNotEmpty ? s.longName : s.name,
          subtitle: s.name,
          score: score,
          route: '/grades',
          entity: s,
        ),
        [s.name, s.longName],
      );
    }
    void entities(List<UntisEntity> list, SearchKind kind, int type) {
      for (final e in list) {
        add(
          (score) => SearchHit(
            kind: kind,
            title: e.longName.isNotEmpty && e.longName != e.name ? '${e.longName} (${e.name})' : e.name,
            score: score,
            route: '/filter',
            entity: UntisEntity(id: e.id, name: e.name, longName: e.longName, type: e.type != 0 ? e.type : type),
          ),
          [e.name, e.longName],
        );
      }
    }

    entities(sources.master.teachers, SearchKind.teacher, 2);
    entities(sources.master.rooms, SearchKind.room, 4);
    entities(sources.master.klassen, SearchKind.klasse, 1);

    for (final m in sources.messages) {
      add(
        (score) => SearchHit(
          kind: SearchKind.message,
          title: m.subject,
          subtitle: m.sender,
          score: score,
          route: '/messages?id=${m.id}',
          id: '${m.id}',
        ),
        [m.subject, m.sender, m.body.replaceAll(RegExp(r'<[^>]+>'), ' ')],
      );
    }
    for (final entry in sources.notes.entries) {
      final lesson = NoteKeys.parseLesson(entry.key);
      final subject = lesson?.$2 ?? (entry.key.startsWith('S:') ? entry.key.substring(2) : '');
      add(
        (score) => SearchHit(
          kind: SearchKind.note,
          title: entry.value.split('\n').first,
          subtitle: lesson == null ? subjectLabel(subject) : '${subjectLabel(subject)} · ${lesson.$1}',
          score: score,
          route: lesson == null ? '/timetable' : '/timetable?date=${lesson.$1}',
          id: entry.key,
        ),
        [entry.value, subject, sources.subjectNames[subject.toUpperCase()] ?? ''],
      );
    }
    for (final g in sources.grades) {
      add(
        (score) => SearchHit(
          kind: SearchKind.grade,
          title: [subjectLabel(g.subject), if (g.title.isNotEmpty) g.title].join(' · '),
          subtitle: g.category.name,
          score: score,
          route: '/grades',
          id: g.id,
        ),
        [g.title, g.subject, g.subjectLongName],
      );
    }

    // Best first, then cap each group.
    hits.sort((a, b) => b.score.compareTo(a.score));
    final perGroup = <SearchKind, int>{};
    final result = <SearchHit>[];
    for (final hit in hits) {
      final n = perGroup[hit.kind] ?? 0;
      if (n >= perKind) continue;
      perGroup[hit.kind] = n + 1;
      result.add(hit);
    }
    return result;
  }

  /// Hits grouped by kind, groups ordered by their best hit.
  static List<(SearchKind, List<SearchHit>)> grouped(List<SearchHit> hits) {
    final groups = <SearchKind, List<SearchHit>>{};
    for (final hit in hits) {
      groups.putIfAbsent(hit.kind, () => []).add(hit);
    }
    final ordered = groups.entries.toList()
      ..sort((a, b) {
        final byScore = b.value.first.score.compareTo(a.value.first.score);
        return byScore != 0 ? byScore : a.key.index.compareTo(b.key.index);
      });
    return [for (final e in ordered) (e.key, e.value)];
  }
}
