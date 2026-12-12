import 'dart:convert';

/// One synced value: when it last changed (ms since epoch, `0` = before sync
/// existed) and its JSON text, `null` once deleted (tombstone).
class SyncEntry {
  const SyncEntry(this.t, this.v);

  final int t;
  final String? v;

  @override
  bool operator ==(Object other) => other is SyncEntry && other.t == t && other.v == v;

  @override
  int get hashCode => Object.hash(t, v);

  Map<String, dynamic> toJson() => {'t': t, 'v': v};

  static Map<String, SyncEntry> decodeMap(Object? raw) => {
        if (raw is Map)
          for (final e in raw.entries)
            if (e.value is Map) '${e.key}': SyncEntry(((e.value as Map)['t'] as num?)?.toInt() ?? 0, (e.value as Map)['v'] as String?),
      };

  static Map<String, dynamic> encodeMap(Map<String, SyncEntry> map) => {for (final e in map.entries) e.key: e.value.toJson()};
}

/// Last-write-wins per key. A document is a flat map key → [SyncEntry]; the
/// device keeps the last merged state (the shadow) to tell its own edits
/// apart: a key that differs from the shadow was changed here.
abstract final class SyncMerge {
  /// Stamps local changes against [shadow] (`null`: this device never
  /// synced, so everything it has counts as old, `t = 0`). New keys with
  /// [isAuto] (entries the app makes by itself, the same on every device) are
  /// old too. Keys gone from [local] become tombstones; absence alone never
  /// deletes anything elsewhere.
  static Map<String, SyncEntry> stamp({
    required Map<String, String> local,
    required Map<String, SyncEntry>? shadow,
    required int now,
    bool Function(String key, String value)? isAuto,
    bool Function(String key)? canDelete,
  }) {
    if (shadow == null) return {for (final e in local.entries) e.key: SyncEntry(0, e.value)};
    final next = {...shadow};
    for (final e in local.entries) {
      final known = shadow[e.key];
      if (known?.v == e.value) continue;
      final auto = known == null && (isAuto?.call(e.key, e.value) ?? false);
      next[e.key] = SyncEntry(auto ? 0 : now, e.value);
    }
    for (final e in shadow.entries) {
      // Keys this version does not know (newer app versions) are kept.
      if (e.value.v != null && !local.containsKey(e.key) && (canDelete?.call(e.key) ?? true)) next[e.key] = SyncEntry(now, null);
    }
    return next;
  }

  /// The newer entry per key wins; on a tie the remote one.
  static Map<String, SyncEntry> merge(Map<String, SyncEntry> mine, Map<String, SyncEntry> remote) {
    final out = {...remote};
    for (final e in mine.entries) {
      final r = remote[e.key];
      if (r == null || e.value.t > r.t) out[e.key] = e.value;
    }
    return out;
  }

  /// Keys of [merged] the remote document lacks or has older.
  static Map<String, SyncEntry> changes(Map<String, SyncEntry> merged, Map<String, SyncEntry> remote) => {
        for (final e in merged.entries)
          if (remote[e.key] != e.value) e.key: e.value,
      };

  /// Live values (tombstones dropped) as key → JSON text.
  static Map<String, String> values(Map<String, SyncEntry> doc) => {
        for (final e in doc.entries)
          if (e.value.v != null) e.key: e.value.v!,
      };
}

/// Turns the app's data into flat synced keys and back.
abstract final class SyncShape {
  /// Settings that belong to one device: never synced.
  static const deviceSettings = {
    'appLock',
    'appLockMinutes',
    'corsProxyUrl',
    'syncToWatch',
    'calendarSync',
    'checkForUpdates',
    'backgroundSyncEnabled',
    'syncIntervalMinutes',
  };

  static Map<String, String> settings(Map<String, dynamic> json) => {
        for (final e in json.entries)
          if (!deviceSettings.contains(e.key)) e.key: jsonEncode(e.value),
      };

  /// [current] with the synced values laid over it.
  static Map<String, dynamic> applySettings(Map<String, dynamic> current, Map<String, String> values) => {
        ...current,
        for (final e in values.entries)
          if (!deviceSettings.contains(e.key)) e.key: jsonDecode(e.value),
      };

  // Profile document: grade book and planner of one school account.
  //   g:<id> grade entry   gk:<field> grade book setting
  //   gw:/gg:/gt:<subject> subject weights, grade keys, target grades
  //   gd:<examId> dismissed exam   t:<id> to-do   n:<key> note   h:<id> homework done
  static const _subjectMaps = {'gw:': 'subjectWeights', 'gg:': 'subjectGradeKeys', 'gt:': 'targetGrades'};
  static const _bookFields = ['gradeKey', 'defaultWeights'];

  static Map<String, String> profile(Map<String, dynamic> gradeBook, Map<String, dynamic> planner) => {
        for (final e in (gradeBook['entries'] as List? ?? const []))
          if (e is Map) 'g:${e['id']}': jsonEncode(e),
        for (final f in _bookFields)
          if (gradeBook[f] != null) 'gk:$f': jsonEncode(gradeBook[f]),
        for (final m in _subjectMaps.entries)
          for (final e in ((gradeBook[m.value] as Map?) ?? const {}).entries) '${m.key}${e.key}': jsonEncode(e.value),
        for (final id in (gradeBook['dismissedExamIds'] as List? ?? const [])) 'gd:$id': 'true',
        for (final t in (planner['todos'] as List? ?? const []))
          if (t is Map) 't:${t['id']}': jsonEncode(t),
        for (final e in ((planner['notes'] as Map?) ?? const {}).entries) 'n:${e.key}': jsonEncode(e.value),
        for (final id in (planner['homeworkDone'] as List? ?? const [])) 'h:$id': 'true',
      };

  /// Grade book and planner JSON from synced [values]. Grade book settings
  /// the cloud does not have are taken from [currentBook].
  static ({Map<String, dynamic> gradeBook, Map<String, dynamic> planner}) applyProfile(
    Map<String, String> values,
    Map<String, dynamic> currentBook,
  ) {
    Iterable<MapEntry<String, Object?>> under(String prefix) =>
        values.entries.where((e) => e.key.startsWith(prefix)).map((e) => MapEntry(e.key.substring(prefix.length), jsonDecode(e.value)));
    return (
      gradeBook: {
        ...currentBook,
        'entries': [for (final e in under('g:')) e.value],
        for (final f in _bookFields)
          if (values['gk:$f'] != null) f: jsonDecode(values['gk:$f']!),
        for (final m in _subjectMaps.entries) m.value: Map.fromEntries(under(m.key)),
        'dismissedExamIds': [for (final e in under('gd:')) int.tryParse(e.key) ?? -1],
      },
      planner: {
        'todos': [for (final e in under('t:')) e.value],
        'notes': Map.fromEntries(under('n:')),
        'homeworkDone': [for (final e in under('h:')) int.tryParse(e.key) ?? -1],
      },
    );
  }

  static const _profilePrefixes = ['g:', 'gk:', 'gw:', 'gg:', 'gt:', 'gd:', 't:', 'n:', 'h:'];

  /// Keys of the profile document this version reads and writes.
  static bool isProfileKey(String key) => _profilePrefixes.any(key.startsWith);

  /// Grade entries the app adds by itself from WebUntis exams and grades.
  static bool isAuto(String key, String value) {
    if (!key.startsWith('g:')) return false;
    final Object? json = jsonDecode(value);
    return json is Map && (json['source'] ?? 'manual') != 'manual';
  }
}
