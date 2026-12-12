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
    this.drafts = false,
    this.statement = false,
    this.textSubmission = false,
    this.fileSubmission = false,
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
        // Unknown (old cache) = off: then saving is always treated as handing in.
        drafts: j.containsKey('submissiondrafts') ? _int(j['submissiondrafts']) == 1 : j['drafts'] == true,
        statement: j.containsKey('requiresubmissionstatement')
            ? _int(j['requiresubmissionstatement']) == 1
            : j['statement'] == true,
        textSubmission: j.containsKey('configs') ? _submissionPlugin(j['configs'], 'onlinetext') : j['textSubmission'] == true,
        fileSubmission: j.containsKey('configs') ? _submissionPlugin(j['configs'], 'file') : j['fileSubmission'] == true,
      );

  /// `configs` of `mod_assign_get_assignments`: is the submission plugin on?
  static bool _submissionPlugin(Object? configs, String plugin) => [
        for (final c in (configs is List ? configs : const []))
          if (c is Map && c['subtype'] == 'assignsubmission' && c['plugin'] == plugin && c['name'] == 'enabled') '${c['value']}',
      ].contains('1');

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

  /// "Submit" is a separate step after saving; off = saving hands it in.
  final bool drafts;

  /// Handing in needs the "my own work" statement.
  final bool statement;

  /// Online text / file submissions are switched on.
  final bool textSubmission;
  final bool fileSubmission;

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
        drafts: drafts,
        statement: statement,
        textSubmission: textSubmission,
        fileSubmission: fileSubmission,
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
        'drafts': drafts,
        'statement': statement,
        'textSubmission': textSubmission,
        'fileSubmission': fileSubmission,
      };
}

/// What an assignment's submission holds now, for editing it
/// (`mod_assign_get_submission_status`).
class EduvidualSubmissionEdit {
  const EduvidualSubmissionEdit({
    this.state = EduvidualSubmissionState.open,
    this.textEnabled = false,
    this.html = '',
    this.filesEnabled = false,
    this.files = const [],
    this.canEdit = false,
    this.canSubmit = false,
    this.started = true,
  });

  final EduvidualSubmissionState state;

  /// Moodle has a submission record; before the first save it has none and
  /// tells nothing about the enabled plugins (see [orFrom]).
  final bool started;
  final bool textEnabled;

  /// The online text as saved (HTML).
  final String html;
  final bool filesEnabled;
  final List<EduvidualFile> files;

  /// Moodle lets the user change the submission now.
  final bool canEdit;

  /// Moodle lets the user hand in the saved draft now.
  final bool canSubmit;

  factory EduvidualSubmissionEdit.fromStatus(Object? body) {
    final j = body is Map ? body.cast<String, dynamic>() : const <String, dynamic>{};
    final last = j['lastattempt'] is Map ? (j['lastattempt'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    final sub = (last['submission'] ?? last['teamsubmission']) is Map
        ? ((last['submission'] ?? last['teamsubmission']) as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    var textEnabled = false, filesEnabled = false, html = '';
    final files = <EduvidualFile>[];
    for (final p in (sub['plugins'] as List? ?? const [])) {
      if (p is! Map) continue;
      if (p['type'] == 'onlinetext') {
        textEnabled = true;
        for (final f in (p['editorfields'] as List? ?? const [])) {
          if (f is Map && f['name'] == 'onlinetext') html = _str(f['text']);
        }
      } else if (p['type'] == 'file') {
        filesEnabled = true;
        for (final area in (p['fileareas'] as List? ?? const [])) {
          for (final f in (area is Map ? area['files'] as List? ?? const [] : const [])) {
            if (f is Map && _str(f['fileurl']).isNotEmpty) files.add(EduvidualFile.fromJson(f.cast<String, dynamic>()));
          }
        }
      }
    }
    return EduvidualSubmissionEdit(
      state: EduvidualSubmission.fromJson(j).state,
      textEnabled: textEnabled,
      html: html,
      filesEnabled: filesEnabled,
      files: files,
      canEdit: last['canedit'] == true,
      canSubmit: last['cansubmit'] == true,
      started: sub.isNotEmpty,
    );
  }

  /// Before the first save: which parts [a] allows, from its settings.
  EduvidualSubmissionEdit orFrom(EduvidualAssignment a) => started
      ? this
      : EduvidualSubmissionEdit(
          state: state,
          textEnabled: a.textSubmission,
          filesEnabled: a.fileSubmission,
          canEdit: canEdit,
          canSubmit: canSubmit,
          started: false,
        );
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

// ------------------------------------------------------------ activities
//
// Parsed straight from the Moodle answers, which the store caches as they
// are (offline): no own JSON format to keep in step.

List<Map<String, dynamic>> _maps(Object? list) => [
      for (final e in (list is List ? list : const []))
        if (e is Map) e.cast<String, dynamic>(),
    ];

Map<String, dynamic> _map(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};

/// A `page` activity (`mod_page_get_pages_by_courses`).
class EduvidualPage {
  const EduvidualPage({required this.cmid, required this.name, this.intro = '', this.content = ''});

  final int cmid;
  final String name;
  final String intro;

  /// HTML.
  final String content;

  static List<EduvidualPage> listFrom(Object? body) => [
        for (final p in _maps(_map(body)['pages']))
          if (_int(p['coursemodule']) != null)
            EduvidualPage(
              cmid: _int(p['coursemodule'])!,
              name: _str(p['name']),
              intro: _str(p['intro']),
              content: _str(p['content']),
            ),
      ];
}

/// A forum (`mod_forum_get_forums_by_courses`); `type == 'news'` is the
/// announcements forum of a course.
class EduvidualForum {
  const EduvidualForum({
    required this.id,
    required this.cmid,
    required this.courseId,
    required this.name,
    this.type = 'general',
    this.intro = '',
    this.canStart = false,
  });

  final int id;
  final int cmid;
  final int courseId;
  final String name;
  final String type;
  final String intro;

  /// The user may start a discussion.
  final bool canStart;

  bool get isNews => type == 'news';

  static List<EduvidualForum> listFrom(Object? body) => [
        for (final f in _maps(body))
          if (_int(f['id']) != null)
            EduvidualForum(
              id: _int(f['id'])!,
              cmid: _int(f['cmid']) ?? 0,
              courseId: _int(f['course']) ?? 0,
              name: _str(f['name']),
              type: _str(f['type']).isEmpty ? 'general' : _str(f['type']),
              intro: _str(f['intro']),
              canStart: f['cancreatediscussions'] == true,
            ),
      ];
}

/// A discussion in a forum list (`mod_forum_get_forum_discussions`).
class EduvidualDiscussion {
  const EduvidualDiscussion({
    required this.id,
    required this.subject,
    this.message = '',
    this.author = '',
    this.created,
    this.modified,
    this.replies = 0,
    this.pinned = false,
  });

  /// Discussion id (not the first post's id).
  final int id;
  final String subject;

  /// HTML of the first post.
  final String message;
  final String author;
  final DateTime? created;
  final DateTime? modified;
  final int replies;
  final bool pinned;

  static List<EduvidualDiscussion> listFrom(Object? body) => [
        for (final d in _maps(_map(body)['discussions']))
          if (_int(d['discussion']) != null)
            EduvidualDiscussion(
              id: _int(d['discussion'])!,
              subject: _str(d['subject']).isNotEmpty ? _str(d['subject']) : _str(d['name']),
              message: _str(d['message']),
              author: _str(d['userfullname']),
              created: _ts(d['created']),
              modified: _ts(d['timemodified']) ?? _ts(d['modified']),
              replies: _int(d['numreplies']) ?? 0,
              pinned: d['pinned'] == true,
            ),
      ];
}

/// A post of a discussion (`mod_forum_get_discussion_posts`).
class EduvidualPost {
  const EduvidualPost({
    required this.id,
    this.parentId,
    this.subject = '',
    this.message = '',
    this.author = '',
    this.at,
    this.canReply = false,
    this.attachments = const [],
  });

  final int id;
  final int? parentId;
  final String subject;

  /// HTML.
  final String message;
  final String author;
  final DateTime? at;
  final bool canReply;
  final List<EduvidualFile> attachments;

  static List<EduvidualPost> listFrom(Object? body) {
    final posts = [
      for (final p in _maps(_map(body)['posts']))
        if (_int(p['id']) != null && p['isdeleted'] != true)
          EduvidualPost(
            id: _int(p['id'])!,
            parentId: (_int(p['parentid']) ?? 0) > 0 ? _int(p['parentid']) : null,
            subject: _str(p['subject']),
            message: _str(p['message']),
            author: _str(_map(p['author'])['fullname']),
            at: _ts(p['timecreated']),
            canReply: _map(p['capabilities'])['reply'] == true,
            attachments: [
              for (final a in _maps(p['attachments']))
                if (_str(a['url']).isNotEmpty)
                  EduvidualFile(
                    name: _str(a['filename']),
                    url: _str(a['url']),
                    size: _int(a['filesize']) ?? 0,
                    mimeType: _str(a['mimetype']),
                  ),
            ],
          ),
    ];
    // Oldest first, like a conversation.
    posts.sort((a, b) => (a.at ?? DateTime(0)).compareTo(b.at ?? DateTime(0)));
    return posts;
  }
}

/// A quiz (`mod_quiz_get_quizzes_by_courses`).
class EduvidualQuiz {
  const EduvidualQuiz({
    required this.id,
    required this.cmid,
    required this.courseId,
    required this.name,
    this.intro = '',
    this.opens,
    this.closes,
    this.timeLimit,
    this.maxAttempts = 0,
    this.maxGrade,
  });

  final int id;
  final int cmid;
  final int courseId;
  final String name;
  final String intro;
  final DateTime? opens;
  final DateTime? closes;
  final Duration? timeLimit;

  /// 0 = unlimited.
  final int maxAttempts;
  final double? maxGrade;

  static List<EduvidualQuiz> listFrom(Object? body) => [
        for (final q in _maps(_map(body)['quizzes']))
          if (_int(q['id']) != null)
            EduvidualQuiz(
              id: _int(q['id'])!,
              cmid: _int(q['coursemodule']) ?? 0,
              courseId: _int(q['course']) ?? 0,
              name: _str(q['name']),
              intro: _str(q['intro']),
              opens: _ts(q['timeopen']),
              closes: _ts(q['timeclose']),
              timeLimit: (_int(q['timelimit']) ?? 0) > 0 ? Duration(seconds: _int(q['timelimit'])!) : null,
              maxAttempts: _int(q['attempts']) ?? 0,
              maxGrade: (q['grade'] as num?)?.toDouble(),
            ),
      ];
}

/// One attempt of a quiz (`mod_quiz_get_user_attempts`).
class EduvidualQuizAttempt {
  const EduvidualQuizAttempt({required this.number, required this.state, this.started, this.finished, this.sumGrades});

  final int number;

  /// `inprogress`, `overdue`, `finished`, `abandoned`.
  final String state;
  final DateTime? started;
  final DateTime? finished;

  /// Raw points (scaled to the quiz grade only by the best grade).
  final double? sumGrades;

  static List<EduvidualQuizAttempt> listFrom(Object? body) => [
        for (final a in _maps(_map(body)['attempts']))
          EduvidualQuizAttempt(
            number: _int(a['attempt']) ?? 0,
            state: _str(a['state']),
            started: _ts(a['timestart']),
            finished: _ts(a['timefinish']),
            sumGrades: (a['sumgrades'] as num?)?.toDouble(),
          ),
      ];
}

/// A row of the user's grade report of one course
/// (`gradereport_user_get_grade_items`).
class EduvidualGradeItem {
  const EduvidualGradeItem({
    required this.name,
    this.type = 'mod',
    this.module = '',
    this.cmid,
    this.grade = '',
    this.percent = '',
    this.range = '',
    this.feedback = '',
  });

  final String name;

  /// `course` (total), `category`, `mod`, `manual`.
  final String type;
  final String module;
  final int? cmid;
  final String grade;
  final String percent;
  final String range;

  /// HTML.
  final String feedback;

  bool get isTotal => type == 'course';
  bool get hasGrade => grade.isNotEmpty && grade != '-';

  static List<EduvidualGradeItem> listFrom(Object? body) => [
        for (final u in _maps(_map(body)['usergrades']).take(1))
          for (final g in _maps(u['gradeitems']))
            EduvidualGradeItem(
              name: _str(g['itemname']),
              type: _str(g['itemtype']).isEmpty ? 'mod' : _str(g['itemtype']),
              module: _str(g['itemmodule']),
              cmid: _int(g['cmid']),
              grade: _str(g['gradeformatted']),
              percent: _str(g['percentageformatted']),
              range: _str(g['rangeformatted']),
              feedback: _str(g['feedback']),
            ),
      ];
}

/// A notification (`message_popup_get_popup_notifications`).
class EduvidualNotification {
  const EduvidualNotification({required this.id, required this.subject, this.text = '', this.url, this.at, this.read = false});

  final int id;
  final String subject;
  final String text;
  final String? url;
  final DateTime? at;
  final bool read;

  EduvidualNotification asRead() => EduvidualNotification(id: id, subject: subject, text: text, url: url, at: at, read: true);

  static List<EduvidualNotification> listFrom(Object? body) => [
        for (final n in _maps(_map(body)['notifications']))
          if (_int(n['id']) != null)
            EduvidualNotification(
              id: _int(n['id'])!,
              subject: _str(n['subject']),
              text: _str(n['smallmessage']).isNotEmpty ? _str(n['smallmessage']) : _str(n['fullmessage']),
              url: _str(n['contexturl']).isEmpty ? null : _str(n['contexturl']),
              at: _ts(n['timecreated']),
              read: n['read'] == true,
            ),
      ];
}

/// Calendar events (`core_calendar_get_calendar_upcoming_view`): lessons,
/// exams entered by teachers, deadlines.
List<EduvidualEvent> eduvidualCalendarFrom(Object? body) => [
      for (final e in _maps(_map(body)['events']))
        if (_int(e['id']) != null) EduvidualEvent.fromJson(e),
    ];
