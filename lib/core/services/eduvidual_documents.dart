import 'dart:convert';
import 'dart:io';

import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/widgets/linkified_text.dart';

/// Result of one documents sync.
class DocumentSyncResult {
  const DocumentSyncResult({this.downloaded = 0, this.notes = 0, this.unchanged = 0, this.failed = const []});

  final int downloaded;
  final int notes;
  final int unchanged;

  /// Relative paths that could not be fetched.
  final List<String> failed;
}

/// Mirrors the Eduvidual course material into [root]:
/// `root/<Kurs>/<NN Abschnitt>/<Datei>`. Files are downloaded (skipped when
/// the size already matches), everything else (pages, labels, links,
/// assignments, …) becomes a small Markdown note. Never deletes anything.
class EduvidualDocuments {
  EduvidualDocuments({required this.root, required this.contents, required this.download, this.fetch});

  final Directory root;
  final Future<List<EduvidualSection>> Function(int courseId) contents;
  final Future<List<int>> Function(String url) download;

  /// Streams a file to its target (large files); else [download] is used.
  final Future<void> Function(String url, File target)? fetch;

  Future<DocumentSyncResult> sync(List<EduvidualCourse> courses) async {
    var downloaded = 0, notes = 0, unchanged = 0;
    final failed = <String>[];
    final dirs = courseDirs(courses);

    for (final course in courses) {
      final sections = await contents(course.id);
      for (var i = 0; i < sections.length; i++) {
        final section = sections[i];
        if (section.modules.isEmpty) continue;
        final dir = '${dirs[course.id]}/${sectionDir(i, section)}';
        final summary = htmlToPlainText(section.summary).trim();
        if (summary.isNotEmpty) {
          _writeNote(_file('$dir/_Abschnitt.md'), '# ${section.name}\n\n$summary\n') ? notes++ : unchanged++;
        }
        for (final m in section.modules) {
          final realFiles = m.module == 'page' ? const <EduvidualFile>[] : m.files;
          for (final f in realFiles) {
            final rel = pathFor(dirs[course.id]!, i, section, m, f);
            final target = _file(rel);
            if (target.existsSync() && f.size > 0 && target.lengthSync() == f.size) {
              unchanged++;
              continue;
            }
            try {
              final stream = fetch;
              if (stream != null) {
                await stream(f.url, target);
              } else {
                final bytes = await download(f.url);
                target.parent.createSync(recursive: true);
                final tmp = File('${target.path}.part')..writeAsBytesSync(bytes, flush: true);
                if (target.existsSync()) target.deleteSync();
                tmp.renameSync(target.path);
              }
              downloaded++;
            } catch (_) {
              failed.add(rel);
            }
          }
          if (realFiles.isEmpty || m.description.trim().isNotEmpty) {
            final note = '$dir/${_moduleName(m)}.md';
            var text = moduleNote(m);
            if (m.module == 'page' && m.files.isNotEmpty) {
              try {
                final html = utf8.decode(await download(m.files.first.url), allowMalformed: true);
                text = '$text\n${htmlToPlainText(html).trim()}\n';
              } catch (_) {
                failed.add(note);
              }
            }
            _writeNote(_file(note), text) ? notes++ : unchanged++;
          }
        }
      }
    }
    return DocumentSyncResult(downloaded: downloaded, notes: notes, unchanged: unchanged, failed: failed);
  }

  /// Folder of each course below the root.
  static Map<int, String> courseDirs(List<EduvidualCourse> courses) => {
        for (final c in courses) c.id: safeName(c.fullName, fallback: 'Kurs ${c.id}'),
      };

  /// Folder of the [index]th section of a course: "03 Woche 3".
  static String sectionDir(int index, EduvidualSection section) =>
      '${index.toString().padLeft(2, '0')} ${safeName(section.name, fallback: 'Abschnitt')}';

  static String _moduleName(EduvidualModule m) => safeName(m.name, fallback: '${m.module} ${m.id}');

  /// Where the sync puts [f] of [m], relative to the root and always with
  /// `/`: `<Kurs>/<NN Abschnitt>/[<Ordner>/<Unterpfad>/]<Datei>`.
  static String pathFor(String courseDir, int index, EduvidualSection section, EduvidualModule m, EduvidualFile f) => [
        courseDir,
        sectionDir(index, section),
        if (m.module == 'folder') ...[
          _moduleName(m),
          for (final p in f.path.split('/'))
            if (p.isNotEmpty) safeName(p, fallback: '_'),
        ],
        safeName(f.name, fallback: 'Datei'),
      ].join('/');

  /// Markdown for an activity: title, description and its links.
  static String moduleNote(EduvidualModule m) {
    final b = StringBuffer('# ${m.name}\n');
    final description = htmlToPlainText(m.description).trim();
    if (description.isNotEmpty) b.write('\n$description\n');
    if (m.link != null) b.write('\nLink: ${m.link}\n');
    if (m.url != null) b.write('\nIn Eduvidual: ${m.url}\n');
    return b.toString();
  }

  /// A file/folder name that is valid on Windows, macOS and Linux and can
  /// never leave its parent folder.
  static String safeName(String raw, {required String fallback}) {
    var s = raw.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    s = s.replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
    if (s.length > 80) {
      // Shorten the name, keep the extension ("…Kapitel 4.pdf").
      final ext = RegExp(r'\.[A-Za-z0-9]{1,8}$').firstMatch(s)?.group(0) ?? '';
      s = s.substring(0, 80 - ext.length).trim() + ext;
    }
    if (RegExp(r'^(con|prn|aux|nul|com\d|lpt\d)(\..*)?$', caseSensitive: false).hasMatch(s)) s = '_$s';
    return s.isEmpty ? fallback : s;
  }

  /// Writes only when the text changed; true if written.
  bool _writeNote(File file, String text) {
    if (file.existsSync() && file.readAsStringSync() == text) return false;
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(text, flush: true);
    return true;
  }

  File _file(String rel) => File([root.path, ...rel.split('/')].join(Platform.pathSeparator));
}
