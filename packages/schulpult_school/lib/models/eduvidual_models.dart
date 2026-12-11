/// Eduvidual (Moodle) data: account, courses, assignments with submission
/// and grading state, timeline deadlines, course contents.
library;

import 'package:schulpult_school/models/untis_models.dart';

int? _int(Object? v) => v is int ? v : (v is String ? int.tryParse(v) : null);
String _str(Object? v) => v is String ? v : '';

DateTime? _ts(Object? v) {
  final s = _int(v);
  return s == null || s <= 0 ? null : DateTime.fromMillisecondsSinceEpoch(s * 1000);
}

int? _toTs(DateTime? d) => d == null ? null : d.millisecondsSinceEpoch ~/ 1000;

class EduvidualAccount {
  const EduvidualAccount({
    required this.userId,
    required this.fullName,
    required this.username,
    required this.siteName,
    required this.siteUrl,
    this.functions = const {},
  });

  factory EduvidualAccount.fromJson(Map<String, dynamic> j) => EduvidualAccount(
        userId: _int(j['userId']) ?? 0,
        fullName: _str(j['fullName']),
        username: _str(j['username']),
        siteName: _str(j['siteName']),
        siteUrl: _str(j['siteUrl']),
        functions: {for (final f in (j['functions'] as List? ?? const [])) '$f'},
      );

  final int userId;
  final String fullName;
  final String username;
  final String siteName;
  final String siteUrl;

  /// Web service functions the token may call (empty = unknown).
  final Set<String> functions;

  bool allows(String function) => functions.isEmpty || functions.contains(function);

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'fullName': fullName,
        'username': username,
        'siteName': siteName,
        'siteUrl': siteUrl,
        'functions': functions.toList(),
      };
}

class EduvidualCourse {
  const EduvidualCourse({
    required this.id,
    required this.fullName,
    this.shortName = '',
    this.progress,
    this.viewUrl,
    this.grade,
  });

  factory EduvidualCourse.fromJson(Map<String, dynamic> j) => EduvidualCourse(
        id: _int(j['id']) ?? 0,
        fullName: _str(j['fullname']).isNotEmpty ? _str(j['fullname']) : _str(j['fullName']),
        shortName: _str(j['shortname']).isNotEmpty ? _str(j['shortname']) : _str(j['shortName']),
        progress: _int(j['progress']),
        viewUrl: (j['viewurl'] ?? j['viewUrl']) as String?,
        grade: j['grade'] as String?,
      );

  final int id;
  final String fullName;
  final String shortName;

  /// Completion progress 0–100, if the course tracks completion.
  final int? progress;
  final String? viewUrl;

  /// Overall course grade from the grade overview.
  final String? grade;

  EduvidualCourse withGrade(String? g) =>
      EduvidualCourse(id: id, fullName: fullName, shortName: shortName, progress: progress, viewUrl: viewUrl, grade: g);

  Map<String, dynamic> toJson() => {
        'id': id,
        'fullName': fullName,
        'shortName': shortName,
        'progress': progress,
        'viewUrl': viewUrl,
        'grade': grade,
      };
}

/// State of the own submission, from `mod_assign_get_submission_status`.
enum EduvidualSubmissionState {
  /// Nothing handed in yet.
  open,

  /// Saved as draft, not submitted.
  draft,

  /// Handed in.
  submitted,

  /// Returned for revision (new attempt open).
  reopened,
}

class EduvidualSubmission {
  const EduvidualSubmission({
    required this.state,
    this.attempt,
    this.graded = false,
    this.grade,
    this.feedback,
    this.submittedAt,
  });

  factory EduvidualSubmission.fromJson(Map<String, dynamic> j) {
    // Raw Moodle answer (lastattempt/feedback) or our own toJson.
    if (j.containsKey('state')) {
      return EduvidualSubmission(
        state: EduvidualSubmissionState.values.firstWhere((s) => s.name == j['state'], orElse: () => EduvidualSubmissionState.open),
        attempt: _int(j['attempt']),
        graded: j['graded'] == true,
        grade: j['grade'] as String?,
        feedback: j['feedback'] as String?,
        submittedAt: _ts(j['submittedAt']),
      );
    }
    final last = j['lastattempt'] is Map ? (j['lastattempt'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    final sub = (last['submission'] ?? last['teamsubmission']) is Map
        ? ((last['submission'] ?? last['teamsubmission']) as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final status = sub['status'];
    final state = switch (status) {
      'submitted' => EduvidualSubmissionState.submitted,
      'draft' => EduvidualSubmissionState.draft,
      'reopened' => EduvidualSubmissionState.reopened,
      _ => EduvidualSubmissionState.open,
    };
    final fb = j['feedback'] is Map ? (j['feedback'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    final grade = _str(fb['gradefordisplay']).replaceAll(RegExp(r'<[^>]*>'), '').trim();
    String? comment;
    for (final p in (fb['plugins'] as List? ?? const [])) {
      if (p is! Map || p['type'] != 'comments') continue;
      for (final f in (p['editorfields'] as List? ?? const [])) {
        final text = f is Map ? _str(f['text']) : '';
        if (text.trim().isNotEmpty) comment = text;
      }
    }
    return EduvidualSubmission(
      state: state,
      attempt: _int(sub['attemptnumber']),
      graded: last['gradingstatus'] == 'graded' || grade.isNotEmpty,
      grade: grade.isEmpty ? null : grade,
      feedback: comment,
      submittedAt: state == EduvidualSubmissionState.submitted ? _ts(sub['timemodified']) : null,
    );
  }

  final EduvidualSubmissionState state;

  /// Moodle attempt number (0 = first). A new attempt after "reopened".
  final int? attempt;
  final bool graded;

  /// Grade as Moodle displays it, e.g. "8,00 / 10,00".
  final String? grade;

  /// Teacher comment (HTML).
  final String? feedback;
  final DateTime? submittedAt;

  bool get isSubmitted => state == EduvidualSubmissionState.submitted;

  Map<String, dynamic> toJson() => {
        'state': state.name,
        'attempt': attempt,
        'graded': graded,
        'grade': grade,
        'feedback': feedback,
        'submittedAt': _toTs(submittedAt),
      };
}

class EduvidualAssignment {
  const EduvidualAssignment({
    required this.cmid,
    required this.courseId,
    required this.courseName,
    required this.name,
    this.assignId,
    this.due,
    this.cutoff,
    this.allowFrom,
    this.intro = '',
    this.attachments = const [],
    this.submission,
  });

  factory EduvidualAssignment.fromJson(Map<String, dynamic> j, {int? courseId, String? courseName}) => EduvidualAssignment(
        cmid: _int(j['cmid']) ?? 0,
        courseId: courseId ?? _int(j['courseId']) ?? 0,
        courseName: courseName ?? _str(j['courseName']),
        name: _str(j['name']),
        assignId: _int(j['id']) ?? _int(j['assignId']),
        due: _ts(j['duedate'] ?? j['due']),
        cutoff: _ts(j['cutoffdate'] ?? j['cutoff']),
        allowFrom: _ts(j['allowsubmissionsfromdate'] ?? j['allowFrom']),
        intro: _str(j['intro']),
        attachments: [
          for (final f in (j['introattachments'] as List? ?? j['attachments'] as List? ?? const []))
            if (f is Map && _str(f['fileurl']).isNotEmpty) EduvidualFile.fromJson(f.cast<String, dynamic>()),
        ],
        submission: j['submission'] is Map
            ? EduvidualSubmission.fromJson((j['submission'] as Map).cast<String, dynamic>())
            : null,
      );

  /// Course module id: stable, used for links and done-state.
  final int cmid;
  final int courseId;
  final String courseName;
  final String name;

  /// Assignment instance id (for the submission status).
  final int? assignId;

  /// Due date; `null` = no deadline.
  final DateTime? due;

  /// After this nothing can be handed in any more.
  final DateTime? cutoff;
  final DateTime? allowFrom;

  /// Description (HTML).
  final String intro;

  /// Files of the task description (`introattachments`), e.g. the sheet.
  final List<EduvidualFile> attachments;
  final EduvidualSubmission? submission;

  /// Stable key for done-state and reminders: changes with a new attempt,
  /// so a returned assignment shows up as open again (SchulSync rule).
  String get key => 'm${cmid}_${submission?.attempt ?? 0}';

  EduvidualAssignment withSubmission(EduvidualSubmission? s) => EduvidualAssignment(
        cmid: cmid,
        courseId: courseId,
        courseName: courseName,
        name: name,
        assignId: assignId,
        due: due,
        cutoff: cutoff,
        allowFrom: allowFrom,
        intro: intro,
        attachments: attachments,
        submission: s,
      );

  Uri viewUri(String siteUrl) =>
      Uri.parse('${siteUrl.replaceAll(RegExp(r'/+$'), '')}/mod/assign/view.php').replace(queryParameters: {'id': '$cmid'});

  Map<String, dynamic> toJson() => {
        'cmid': cmid,
        'courseId': courseId,
        'courseName': courseName,
        'name': name,
        'assignId': assignId,
        'due': _toTs(due),
        'cutoff': _toTs(cutoff),
        'allowFrom': _toTs(allowFrom),
        'intro': intro,
        'attachments': [for (final f in attachments) f.toJson()],
        'submission': submission?.toJson(),
      };
}

/// A deadline from the Moodle timeline (any activity: quiz, assignment, …).
class EduvidualEvent {
  const EduvidualEvent({
    required this.id,
    required this.name,
    required this.module,
    required this.at,
    this.courseId,
    this.courseName = '',
    this.url,
    this.instance,
    this.actionable = true,
  });

  factory EduvidualEvent.fromJson(Map<String, dynamic> j) {
    final course = j['course'] is Map ? (j['course'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    final action = j['action'] is Map ? (j['action'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    return EduvidualEvent(
      id: _int(j['id']) ?? 0,
      name: _str(j['activityname']).isNotEmpty ? _str(j['activityname']) : _str(j['name']),
      module: _str(j['modulename']).isNotEmpty ? _str(j['modulename']) : _str(j['module']),
      at: _ts(j['timesort'] ?? j['timestart'] ?? j['at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      courseId: _int(course['id']) ?? _int(j['courseId']),
      courseName: _str(course['fullname']).isNotEmpty ? _str(course['fullname']) : _str(j['courseName']),
      url: (j['url'] as String?) ?? (action['url'] as String?),
      instance: _int(j['instance']),
      actionable: j.containsKey('actionable') ? j['actionable'] != false : action['actionable'] != false,
    );
  }

  final int id;
  final String name;

  /// Moodle module name, e.g. `assign`, `quiz`.
  final String module;
  final DateTime at;
  final int? courseId;
  final String courseName;
  final String? url;

  /// Course module id for `assign` events.
  final int? instance;

  /// Moodle says something can (still) be done.
  final bool actionable;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'module': module,
        'at': _toTs(at),
        'courseId': courseId,
        'courseName': courseName,
        'url': url,
        'instance': instance,
        'actionable': actionable,
      };
}

class EduvidualSection {
  const EduvidualSection({required this.name, required this.summary, required this.modules});

  factory EduvidualSection.fromJson(Map<String, dynamic> j) => EduvidualSection(
        name: _str(j['name']),
        summary: _str(j['summary']),
        modules: [
          for (final m in (j['modules'] as List? ?? const []))
            if (m is Map && m['uservisible'] != false && m['visible'] != 0)
              EduvidualModule.fromJson(m.cast<String, dynamic>()),
        ],
      );

  final String name;
  final String summary;
  final List<EduvidualModule> modules;

  Map<String, dynamic> toJson() => {
        'name': name,
        'summary': summary,
        'modules': [for (final m in modules) m.toJson()],
      };
}

class EduvidualModule {
  const EduvidualModule({
    required this.id,
    required this.name,
    required this.module,
    this.url,
    this.description = '',
    this.files = const [],
    this.link,
  });

  factory EduvidualModule.fromJson(Map<String, dynamic> j) => EduvidualModule(
        id: _int(j['id']) ?? 0,
        name: _str(j['name']),
        module: _str(j['modname']).isNotEmpty ? _str(j['modname']) : _str(j['module']),
        url: j['url'] as String?,
        description: _str(j['description']),
        files: [
          for (final c in (j['contents'] as List? ?? j['files'] as List? ?? const []))
            if (c is Map && (c['type'] == 'file' || c['type'] == null) && _str(c['fileurl']).isNotEmpty)
              EduvidualFile.fromJson(c.cast<String, dynamic>()),
        ],
        link: j['link'] as String? ??
            [
              for (final c in (j['contents'] as List? ?? const []))
                if (c is Map && c['type'] == 'url' && _str(c['fileurl']).isNotEmpty) _str(c['fileurl']),
            ].firstOrNull,
      );

  final int id;
  final String name;

  /// Moodle module name: `resource`, `url`, `assign`, `quiz`, `page`, `label`, …
  final String module;
  final String? url;
  final String description;
  final List<EduvidualFile> files;

  /// Target of a `url` activity (external link).
  final String? link;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'module': module,
        'url': url,
        'description': description,
        'files': [for (final f in files) f.toJson()],
        'link': link,
      };
}

class EduvidualFile {
  const EduvidualFile({
    required this.name,
    required this.url,
    this.size = 0,
    this.path = '/',
    this.modified,
    this.mimeType = '',
  });

  /// Moodle's file entry (course contents, `introattachments`).
  factory EduvidualFile.fromJson(Map<String, dynamic> c) => EduvidualFile(
        name: _str(c['filename']),
        url: _str(c['fileurl']),
        size: _int(c['filesize']) ?? 0,
        path: _str(c['filepath']).isEmpty ? '/' : _str(c['filepath']),
        modified: _ts(c['timemodified']),
        mimeType: _str(c['mimetype']),
      );

  final String name;
  final String url;
  final int size;

  /// Sub folder inside a `folder` activity, e.g. `/Arbeitsblätter/`.
  final String path;

  /// Last change on the server (`timemodified`), null if unknown.
  final DateTime? modified;

  /// e.g. `application/pdf`, '' if unknown.
  final String mimeType;

  Map<String, dynamic> toJson() => {
        'type': 'file',
        'filename': name,
        'fileurl': url,
        'filesize': size,
        'filepath': path,
        'timemodified': _toTs(modified),
        'mimetype': mimeType,
      };
}

// ------------------------------------------------------------ course names

/// A course named like "SJ 26/27 5B DBI": school year 2026/27, class 5B,
/// rest "DBI". Null for every other name ("Digitaler Schulhof", …).
({int startYear, String klasse, String rest})? parseSjCourse(String name) {
  final m = RegExp(r'^SJ\s*(\d{2})\s*/\s*(\d{2})\s+(\S+)\s+(.+)$').firstMatch(name.trim());
  if (m == null) return null;
  return (startYear: 2000 + int.parse(m.group(1)!), klasse: m.group(3)!, rest: m.group(4)!.trim());
}

/// "SJ 24/25 …" while the school year at [now] is 2026/27. Courses without
/// the "SJ yy/yy" prefix are never past (cross-year and other courses).
bool isPastSchoolYear(String courseName, DateTime now) {
  final sj = parseSjCourse(courseName);
  return sj != null && sj.startYear < SchoolYear.fallbackFor(now).start.year;
}

/// The WebUntis subject code an Eduvidual course belongs to, or null.
///
/// [longNames] maps upper-case codes to long names (`subjectLongNames`).
/// "SJ 26/27 5X SYP-Theorie" → SYP (first word of the rest is a code);
/// "… Englisch - Meyrhuber" → the code whose long name is "Englisch".
// ponytail: exact matches only; add a manual override when a school's codes
// differ from its course names.
String? subjectCodeFor(String courseName, Map<String, String> longNames) {
  if (longNames.isEmpty) return null;
  final rest = parseSjCourse(courseName)?.rest ?? courseName;
  final words = [for (final w in rest.split(RegExp(r'[\s\-_/,()]+'))) if (w.isNotEmpty) w];
  final first = words.firstOrNull ?? '';
  final code = first.toUpperCase();
  if (longNames.containsKey(code)) return code;
  // "Unterlagenkurs GGP 1": a later word that is a code (3+ letters, so
  // class names like "4X" and one-letter codes never match by accident).
  for (final w in words.skip(1)) {
    if (w.length >= 3 && longNames.containsKey(w.toUpperCase())) return w.toUpperCase();
  }
  final lower = courseName.toLowerCase();
  final firstLower = first.toLowerCase();
  for (final e in longNames.entries) {
    final long = e.value.trim().toLowerCase();
    if (long.length < 4) continue;
    if (RegExp('(^|[^a-zäöüß])${RegExp.escape(long)}(\$|[^a-zäöüß])').hasMatch(lower)) return e.key;
    final longFirst = long.split(RegExp(r'[\s\-_/,.()]+')).first;
    if (longFirst.length >= 4 && longFirst == firstLower) return e.key;
  }
  return null;
}
