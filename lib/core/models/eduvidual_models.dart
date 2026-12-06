/// Eduvidual (Moodle) data: account, courses, assignments with submission
/// and grading state, timeline deadlines, course contents.
library;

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
              EduvidualFile(
                name: _str(c['filename']),
                url: _str(c['fileurl']),
                size: _int(c['filesize']) ?? 0,
                path: _str(c['filepath']).isEmpty ? '/' : _str(c['filepath']),
              ),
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
        'files': [
          for (final f in files) {'type': 'file', 'filename': f.name, 'fileurl': f.url, 'filesize': f.size, 'filepath': f.path},
        ],
        'link': link,
      };
}

class EduvidualFile {
  const EduvidualFile({required this.name, required this.url, this.size = 0, this.path = '/'});

  final String name;
  final String url;
  final int size;

  /// Sub folder inside a `folder` activity, e.g. `/Arbeitsblätter/`.
  final String path;
}
