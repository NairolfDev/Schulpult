import 'dart:convert';
import 'dart:io';

import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/services/material_files.dart';
import 'package:units/core/widgets/linkified_text.dart';

/// Result of one documents sync.
class DocumentSyncResult {
  const DocumentSyncResult({
    this.downloaded = 0,
    this.notes = 0,
    this.unchanged = 0,
    this.skipped = 0,
    this.failed = const [],
  });

  final int downloaded;
  final int notes;
  final int unchanged;

  /// Files over the size limit (a note stands in for them).
  final int skipped;

  /// Relative paths that could not be fetched.
  final List<String> failed;
}

/// The documents folder cannot be used: `no_access` (the permission is gone)
/// or `not_writable`.
class DocsFolderException implements Exception {
  const DocsFolderException(this.code);

  final String code;

  @override
  String toString() => 'DocsFolderException($code)';
}

/// Where the documents sync writes: a folder (dart:io) or, on Android, one
/// picked through the system. Paths are relative and always use `/`.
abstract interface class DocsTarget {
  /// Every file below the root with its size and last change (null if the
  /// folder does not tell).
  Future<Map<String, ({int size, DateTime? modified})>> list();

  /// Text of a small file (a note), null if there is none.
  Future<String?> read(String rel);

  /// Puts [src] at [rel], replacing what is there; [src] may be moved away.
  Future<void> writeFile(String rel, File src);

  Future<void> writeText(String rel, String text);

  Future<void> delete(String rel);
}

/// A folder on this device. Asynchronous I/O throughout, so a slow network
/// drive never blocks the app.
class IoDocsTarget implements DocsTarget {
  IoDocsTarget(this.root);

  final Directory root;

  File _file(String rel) => File([root.path, ...rel.split('/')].join(Platform.pathSeparator));

  @override
  Future<Map<String, ({int size, DateTime? modified})>> list() async {
    if (!await root.exists()) return {};
    final prefix = root.path.endsWith(Platform.pathSeparator) ? root.path.length : root.path.length + 1;
    final out = <String, ({int size, DateTime? modified})>{};
    // A folder without read rights (System Volume Information, …) is left out.
    final entries = root.list(recursive: true, followLinks: false).handleError((_) {}, test: (e) => e is FileSystemException);
    await for (final e in entries) {
      if (e is! File) continue;
      final stat = await e.stat();
      out[e.path.substring(prefix).replaceAll(Platform.pathSeparator, '/')] = (size: stat.size, modified: stat.modified);
    }
    return out;
  }

  @override
  Future<String?> read(String rel) async {
    final f = _file(rel);
    return await f.exists() ? utf8.decode(await f.readAsBytes(), allowMalformed: true) : null;
  }

  @override
  Future<void> writeFile(String rel, File src) async {
    final dest = _file(rel);
    final part = File('${dest.path}.part');
    await dest.parent.create(recursive: true);
    try {
      try {
        await src.rename(part.path);
      } on FileSystemException {
        await src.copy(part.path); // another drive
      }
      await part.rename(dest.path);
    } catch (_) {
      // The old file is open, say: no half file stays behind.
      if (await part.exists()) await part.delete();
      rethrow;
    }
    MaterialFiles.markFromInternet(dest);
  }

  @override
  Future<void> writeText(String rel, String text) async {
    final f = _file(rel);
    await f.parent.create(recursive: true);
    await f.writeAsString(text, flush: true);
  }

  @override
  Future<void> delete(String rel) async {
    final f = _file(rel);
    if (await f.exists()) await f.delete();
  }
}

/// Mirrors the Eduvidual course material into [target]:
/// `<2026-27>/<Kurs>/<NN Abschnitt>/<Datei>` (see [courseDirs]). Files are
/// downloaded (skipped when the copy has the size and is not older, or was
/// changed here after the teacher's version),
/// everything else (pages, labels, links, assignments, …) becomes a small
/// Markdown note, and so does a file over [maxBytes]. Never deletes
/// anything but such a note of its own once the file is there.
class EduvidualDocuments {
  EduvidualDocuments({
    Directory? root,
    DocsTarget? target,
    required this.contents,
    required this.download,
    this.fetch,
    this.maxBytes = 0,
  }) : target = target ?? IoDocsTarget(root!);

  final DocsTarget target;
  final Future<List<EduvidualSection>> Function(int courseId) contents;
  final Future<List<int>> Function(String url) download;

  /// Streams a file to its target (large files); else [download] is used.
  final Future<void> Function(String url, File target)? fetch;

  /// Larger files get a note instead (0: no limit).
  final int maxBytes;

  Future<DocumentSyncResult> sync(List<EduvidualCourse> courses) async {
    var downloaded = 0, notes = 0, unchanged = 0, skipped = 0;
    final failed = <String>[];
    final dirs = courseDirs(courses);
    if (target case IoDocsTarget(:final root)) await _adoptOldFolders(root, courses, dirs);
    final existing = await target.list();
    // Folders ignore case on Windows, macOS and Android: "woche 1" is "Woche 1".
    final lower = {for (final e in existing.entries) e.key.toLowerCase(): e.value};
    ({int size, DateTime? modified})? copyAt(String rel) => existing[rel] ?? lower[rel.toLowerCase()];
    await _dropKilledSyncs();
    final tmp = await Directory.systemTemp.createTemp('schulpult_sync_${DateTime.now().millisecondsSinceEpoch}_');
    var n = 0;
    final claimed = <String>{};
    // A copy saved after the teacher's version (notes in a PDF opened from
    // Schulpult) stays. Only in a folder here, where writes are whole: in an
    // Android folder a half file would look the same.
    final keepEdits = target is IoDocsTarget;

    // A note or course that fails is listed and the rest goes on; a lost
    // permission ends the sync.
    Future<bool?> writeNote(String rel, String text) async {
      try {
        return await _writeNote(rel, text);
      } catch (e) {
        if (_lostAccess(e)) rethrow;
        failed.add(rel);
        return null;
      }
    }

    void count(bool? written) {
      if (written != null) written ? notes++ : unchanged++;
    }

    Object? unreadable;
    var read = 0;
    try {
      for (final course in courses) {
        final List<EduvidualSection> sections;
        try {
          sections = await contents(course.id);
        } catch (e) {
          unreadable ??= e;
          failed.add(dirs[course.id]!);
          continue;
        }
        read++;
        for (var i = 0; i < sections.length; i++) {
          final section = sections[i];
          if (section.modules.isEmpty) continue;
          final dir = '${dirs[course.id]}/${sectionDir(i, section)}';
          final summary = htmlToPlainText(section.summary).trim();
          if (summary.isNotEmpty) {
            count(await writeNote('$dir/_Abschnitt.md', '# ${section.name}\n\n$summary\n'));
          }
          for (final m in section.modules) {
            final realFiles = m.module == 'page' ? const <EduvidualFile>[] : m.files;
            for (final f in realFiles) {
              var rel = pathFor(dirs[course.id]!, i, section, m, f);
              if (!claimed.add(rel.toLowerCase())) {
                // Two activities with an "Angabe.pdf": the second gets a
                // folder, any further one a number as well.
                final name = safeName(f.name, fallback: 'Datei');
                final dot = name.lastIndexOf('.');
                final (stem, ext) = dot > 0 ? (name.substring(0, dot), name.substring(dot)) : (name, '');
                rel = '$dir/${_moduleName(m)}/$name';
                for (var k = 2; !claimed.add(rel.toLowerCase()); k++) {
                  rel = '$dir/${_moduleName(m)}/$stem ($k)$ext';
                }
              }
              final placeholder = '$rel (zu groß).md';
              final have = copyAt(rel);
              final changed = have?.modified != null && f.modified != null && have!.modified!.isBefore(f.modified!);
              final edited = keepEdits &&
                  have != null &&
                  have.size != f.size &&
                  have.modified != null &&
                  f.modified != null &&
                  have.modified!.isAfter(f.modified!);
              final current = edited || (have != null && f.size > 0 && have.size == f.size && !changed);
              if (!current && maxBytes > 0 && f.size > maxBytes) {
                await writeNote(placeholder, tooLargeNote(m, f, maxBytes));
                skipped++;
                continue;
              }
              if (current) {
                unchanged++;
              } else {
                final file = File('${tmp.path}${Platform.pathSeparator}${n++}');
                try {
                  if (fetch case final stream?) {
                    await stream(f.url, file);
                  } else {
                    await file.writeAsBytes(await download(f.url), flush: true);
                  }
                  await target.writeFile(rel, file);
                  downloaded++;
                } catch (e) {
                  if (_lostAccess(e)) rethrow;
                  failed.add(rel);
                  continue;
                } finally {
                  // Copied to another drive, or failed: gone right away, not
                  // with the temp folder at the end.
                  try {
                    if (await file.exists()) await file.delete();
                  } on FileSystemException {
                    // The temp folder goes at the end.
                  }
                }
              }
              if (copyAt(placeholder) != null) {
                try {
                  await target.delete(placeholder);
                } catch (_) {
                  // Stays until the next sync.
                }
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
              count(await writeNote(note, text));
            }
          }
        }
      }
      // Not one course: offline or signed out, not a course of its own.
      if (read == 0 && unreadable != null) throw unreadable;
    } finally {
      try {
        await tmp.delete(recursive: true);
      } on FileSystemException {
        // The system cleans its temp folder.
      }
    }
    return DocumentSyncResult(downloaded: downloaded, notes: notes, unchanged: unchanged, skipped: skipped, failed: failed);
  }

  /// A sync that was killed (Quit, the update, shutting down) leaves its temp
  /// folder with a partial download: gone after a day, by the start time in
  /// its name (a running one may be another window's).
  static Future<void> _dropKilledSyncs() async {
    final dayAgo = DateTime.now().subtract(const Duration(days: 1)).millisecondsSinceEpoch;
    try {
      await for (final e in Directory.systemTemp.list()) {
        final started = RegExp(r'schulpult_sync_(\d+)_[^\\/]*$').firstMatch(e.path)?.group(1);
        if (e is! Directory || started == null || int.parse(started) >= dayAgo) continue;
        try {
          await e.delete(recursive: true);
        } on FileSystemException {
          // Another user's, or in use: next time.
        }
      }
    } on FileSystemException {
      // Next time.
    }
  }

  /// Folder of each course below the root: "SJ 26/27 5B DBI" goes to
  /// `2026-27/DBI`, other courses keep their name. Courses that would share
  /// a folder all get their id: `DBI (7001)`.
  static Map<int, String> courseDirs(List<EduvidualCourse> courses) {
    String dir(EduvidualCourse c) {
      final sj = parseSjCourse(c.fullName);
      final name = safeName(sj?.rest ?? c.fullName, fallback: 'Kurs ${c.id}');
      if (sj == null) return name;
      return '${sj.startYear}-${((sj.startYear + 1) % 100).toString().padLeft(2, '0')}/$name';
    }

    final dirs = {for (final c in courses) c.id: dir(c)};
    final counts = <String, int>{};
    for (final d in dirs.values) {
      counts.update(d.toLowerCase(), (n) => n + 1, ifAbsent: () => 1);
    }
    return {for (final e in dirs.entries) e.key: counts[e.value.toLowerCase()]! > 1 ? '${e.value} (${e.key})' : e.value};
  }

  /// Schulpult 3.0 put each course into `<root>/<full name>`: such a folder
  /// moves to the new place once, if nothing is there yet. Never throws; the
  /// old folder then just stays.
  static Future<void> _adoptOldFolders(Directory root, List<EduvidualCourse> courses, Map<int, String> dirs) async {
    String path(Iterable<String> parts) => [root.path, ...parts].join(Platform.pathSeparator);
    String oldName(EduvidualCourse c) => safeName(c.fullName, fallback: 'Kurs ${c.id}');
    final owners = <String, int>{};
    for (final c in courses) {
      owners.update(oldName(c).toLowerCase(), (n) => n + 1, ifAbsent: () => 1);
    }
    for (final c in courses) {
      // Two courses of one name (last year's and this year's): whose is it?
      if (owners[oldName(c).toLowerCase()]! > 1) continue;
      final old = Directory(path([oldName(c)]));
      final dest = Directory(path(dirs[c.id]!.split('/')));
      try {
        if (old.path == dest.path || !await old.exists() || await dest.exists()) continue;
        await dest.parent.create(recursive: true);
        await old.rename(dest.path);
      } on FileSystemException {
        // A file in use or no rights: the sync fills the new folder.
      }
    }
  }

  /// Folder of the [index]th section of a course: "03 Woche 3".
  static String sectionDir(int index, EduvidualSection section) =>
      '${index.toString().padLeft(2, '0')} ${safeName(section.name, fallback: 'Abschnitt')}';

  static String _moduleName(EduvidualModule m) => safeName(m.name, fallback: '${m.module} ${m.id}');

  /// Where the sync puts [f] of [m], relative to the root and always with
  /// `/`: `<Kurs>/<NN Abschnitt>/[<Ordner>/<Unterpfad>/]<Datei>`.
  /// Files in a sub path (a book's chapters, all "index.html") go below the
  /// activity like a folder's.
  static String pathFor(String courseDir, int index, EduvidualSection section, EduvidualModule m, EduvidualFile f) {
    final sub = [
      for (final p in f.path.split('/'))
        if (p.isNotEmpty) safeName(p, fallback: '_'),
    ];
    return [
      courseDir,
      sectionDir(index, section),
      if (m.module == 'folder' || sub.isNotEmpty) ...[_moduleName(m), ...sub],
      safeName(f.name, fallback: 'Datei'),
    ].join('/');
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

  /// Stands in for a file over the limit: its size and where to get it
  /// (the activity's page, never the file URL with its token).
  static String tooLargeNote(EduvidualModule m, EduvidualFile f, int maxBytes) {
    String mb(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB';
    final b = StringBuffer('# ${f.name}\n\n')
      ..write('Zu groß für den Unterlagen-Ordner: ${mb(f.size)}, die Grenze ist ${maxBytes ~/ (1024 * 1024)} MB. ')
      ..write('Die Grenze lässt sich in Schulpult unter Einstellungen › Eduvidual ändern.\n');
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
      s = s.substring(0, 80 - ext.length).replaceAll(RegExp(r'[. ]+$'), '') + ext;
    }
    if (RegExp(r'^(con|prn|aux|nul|com\d|lpt\d)(\..*)?$', caseSensitive: false).hasMatch(s)) s = '_$s';
    return s.isEmpty ? fallback : s;
  }

  static bool _lostAccess(Object e) => e is DocsFolderException && e.code == 'no_access';

  /// Writes only when the text changed; true if written.
  Future<bool> _writeNote(String rel, String text) async {
    if (await target.read(rel) == text) return false;
    await target.writeText(rel, text);
    return true;
  }
}
