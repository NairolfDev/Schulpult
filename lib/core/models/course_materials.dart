import 'package:units/core/models/eduvidual_models.dart';

/// One entry of a subject's course material: a file (resource, folder,
/// assignment attachment) or a link (url activity).
class CourseMaterial {
  const CourseMaterial({
    required this.courseId,
    required this.moduleId,
    required this.module,
    required this.name,
    required this.subtitle,
    this.file,
    this.link,
    this.moduleUrl,
  });

  final int courseId;

  /// Course module id (cmid) of the activity.
  final int moduleId;

  /// `resource`, `folder`, `url` or `assign` (attachment of the task).
  final String module;

  /// Title of a resource or link, file name in folders and attachments.
  final String name;

  /// Section (or assignment), after the course when a subject has several,
  /// and a folder's sub path at the end: "DBI Praxis · Woche 3 · Skripten".
  final String subtitle;
  final EduvidualFile? file;

  /// Target of a link.
  final String? link;

  /// The activity's page on Eduvidual (for the browser: never the token).
  final String? moduleUrl;

  DateTime? get modified => file?.modified;

  /// What the browser opens for a link: the teacher's target only if it is a
  /// web page (Moodle takes any scheme, e.g. file://server/x.exe or
  /// search-ms:), else the link's page on Eduvidual.
  Uri? get webLink => webUri(link) ?? webUri(moduleUrl);

  /// Stable id, e.g. for "new" marks.
  String get key => file == null ? 'l$moduleId' : 'f$moduleId${file!.path}${file!.name}';
}

/// [url] if it is an http(s) address.
Uri? webUri(String? url) {
  final uri = url == null ? null : Uri.tryParse(url);
  return uri != null && (uri.isScheme('https') || uri.isScheme('http')) && uri.host.isNotEmpty ? uri : null;
}

/// Files and links of [courses] (one subject), newest first; undated ones
/// (links) last. Pages, labels, quizzes and forums are not material.
List<CourseMaterial> materialsOf(
  List<EduvidualCourse> courses,
  Map<int, List<EduvidualSection>> contents,
  List<EduvidualAssignment> assignments, {
  required String siteUrl,
}) {
  final out = <CourseMaterial>[];
  for (final c in courses) {
    final course = courses.length > 1 ? parseSjCourse(c.fullName)?.rest ?? c.fullName : null;
    String subtitle(Iterable<String> parts) => [?course, ...parts.where((p) => p.trim().isNotEmpty)].join(' · ');

    for (final s in contents[c.id] ?? const <EduvidualSection>[]) {
      for (final m in s.modules) {
        CourseMaterial entry(String name, String sub, {EduvidualFile? file, String? link}) => CourseMaterial(
              courseId: c.id,
              moduleId: m.id,
              module: m.module,
              name: name,
              subtitle: sub,
              file: file,
              link: link,
              moduleUrl: m.url,
            );
        switch (m.module) {
          // The first file of a resource is its main file.
          case 'resource' when m.files.isNotEmpty:
            out.add(entry(m.name, subtitle([s.name]), file: m.files.first));
          case 'folder':
            for (final f in m.files) {
              final path = [m.name, ...f.path.split('/').where((p) => p.isNotEmpty)].join(' › ');
              out.add(entry(f.name, subtitle([s.name, path]), file: f));
            }
          case 'url' when m.link != null:
            out.add(entry(m.name, subtitle([s.name]), link: m.link));
        }
      }
    }
    for (final a in assignments) {
      if (a.courseId != c.id) continue;
      for (final f in a.attachments) {
        out.add(CourseMaterial(
          courseId: c.id,
          moduleId: a.cmid,
          module: 'assign',
          name: f.name,
          subtitle: subtitle([a.name]),
          file: f,
          moduleUrl: a.viewUri(siteUrl).toString(),
        ));
      }
    }
  }
  final epoch = DateTime.fromMillisecondsSinceEpoch(0);
  return out
    ..sort((a, b) {
      final byDate = (b.modified ?? epoch).compareTo(a.modified ?? epoch);
      return byDate != 0 ? byDate : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
}
