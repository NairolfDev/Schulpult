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

    for (final course in courses) {
      final courseDir = _dir([root.path, safeName(course.fullName, fallback: 'Kurs ${course.id}')]);
      final sections = await contents(course.id);
      for (var i = 0; i < sections.length; i++) {
        final section = sections[i];
        if (section.modules.isEmpty) continue;
        final title = safeName(section.name, fallback: 'Abschnitt');
        final dir = _dir([courseDir.path, '${i.toString().padLeft(2, '0')} $title']);
        final summary = htmlToPlainText(section.summary).trim();
        if (summary.isNotEmpty) {
          _writeNote(File(_join([dir.path, '_Abschnitt.md'])), '# ${section.name}\n\n$summary\n') ? notes++ : unchanged++;
        }
        for (final m in section.modules) {
          final name = safeName(m.name, fallback: '${m.module} ${m.id}');
          final realFiles = m.module == 'page' ? const <EduvidualFile>[] : m.files;
          for (final f in realFiles) {
            final sub = m.module == 'folder'
                ? [name, for (final p in f.path.split('/')) if (p.isNotEmpty) safeName(p, fallback: '_')]
                : const <String>[];
            final target = File(_join([dir.path, ...sub, safeName(f.name, fallback: 'Datei')]));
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
              failed.add(_relative(target.path));
            }
          }
          if (realFiles.isEmpty || m.description.trim().isNotEmpty) {
            var text = moduleNote(m);
            if (m.module == 'page' && m.files.isNotEmpty) {
              try {
                final html = utf8.decode(await download(m.files.first.url), allowMalformed: true);
                text = '$text\n${htmlToPlainText(html).trim()}\n';
              } catch (_) {
                failed.add(_relative(_join([dir.path, '$name.md'])));
              }
            }
            _writeNote(File(_join([dir.path, '$name.md'])), text) ? notes++ : unchanged++;
          }
        }
      }
    }
    return DocumentSyncResult(downloaded: downloaded, notes: notes, unchanged: unchanged, failed: failed);
  }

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

  Directory _dir(List<String> parts) => Directory(_join(parts))..createSync(recursive: true);

  static String _join(List<String> parts) => parts.join(Platform.pathSeparator);

  String _relative(String path) =>
      path.startsWith(root.path) ? path.substring(root.path.length).replaceFirst(RegExp(r'^[\\/]'), '') : path;
}
