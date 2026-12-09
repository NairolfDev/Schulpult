import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:units/core/models/course_materials.dart';
import 'package:units/core/services/eduvidual_documents.dart';
import 'package:units/core/services/files_bridge.dart';
import 'package:url_launcher/url_launcher.dart';

/// Downloaded course files, kept until Eduvidual is disconnected, the cache
/// is cleared or the profile removed:
/// `<base>/eduvidual/<profile>/<module>/<version>/<sub path>/<name>`.
class MaterialFiles {
  const MaterialFiles._();

  /// Phones: the app's files (Android shares them through its FileProvider).
  /// Desktop: the cache folder (LocalAppData on Windows, so it does not
  /// roam with a school profile).
  /// Tests point it at a temporary folder.
  // ponytail: iOS Application Support is in the iCloud backup;
  // excludeFromBackup would be the next step.
  static Future<Directory> Function() base = () async =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS)
          ? await getApplicationSupportDirectory()
          : await getApplicationCacheDirectory();

  static String _safe(String name) => EduvidualDocuments.safeName(name, fallback: '_');

  static Directory _profileDir(Directory base, String scope) =>
      Directory([base.path, 'eduvidual', _safe(scope)].join(Platform.pathSeparator));

  static Directory _moduleDir(Directory base, String scope, CourseMaterial m) =>
      Directory([_profileDir(base, scope).path, '${m.moduleId}'].join(Platform.pathSeparator));

  /// Path of [m]'s file inside its version folder.
  static String _relative(CourseMaterial m) => [
        for (final p in m.file!.path.split('/'))
          if (p.isNotEmpty) _safe(p),
        EduvidualDocuments.safeName(m.file!.name, fallback: 'Datei'),
      ].join(Platform.pathSeparator);

  /// Where [m]'s file lives once downloaded; a new version gets a new folder.
  static File fileFor(Directory base, String scope, CourseMaterial m) {
    final f = m.file!;
    final version = '${f.modified?.millisecondsSinceEpoch ?? 0}-${f.size}';
    return File([_moduleDir(base, scope, m).path, version, _relative(m)].join(Platform.pathSeparator));
  }

  /// Deletes older versions of [m]'s file (other version folders), with
  /// leftovers of killed downloads and folders that end up empty. Best
  /// effort: a file in use stays until the next download.
  static void dropOlder(Directory base, String scope, CourseMaterial m) {
    final current = fileFor(base, scope, m).parent.path;
    try {
      final module = _moduleDir(base, scope, m);
      if (!module.existsSync()) return;
      for (final version in module.listSync().whereType<Directory>()) {
        final old = File([version.path, _relative(m)].join(Platform.pathSeparator));
        if (old.parent.path == current) continue;
        for (final f in [old, File('${old.path}.part')]) {
          if (f.existsSync()) f.deleteSync();
        }
        if (version.listSync(recursive: true).whereType<File>().isEmpty) version.deleteSync(recursive: true);
      }
    } on FileSystemException {
      // In use or gone: try again next time.
    }
  }

  /// Programs and scripts: a teacher's upload must not start with one tap.
  static const _runnable = {
    'exe', 'msi', 'msix', 'appx', 'bat', 'cmd', 'com', 'scr', 'pif', 'cpl', 'lnk', 'url', 'hta', 'js', 'jse', //
    'vbs', 'vbe', 'wsf', 'wsh', 'ps1', 'psm1', 'reg', 'jar', 'msc', 'scf', 'inf', 'chm', 'application', 'appref-ms',
    'iso', 'img', 'vhd', 'vhdx', 'app', 'command', 'tool', 'pkg', 'dmg', 'sh', 'run', 'bin', 'desktop', 'appimage',
    'py', 'pyw', 'pyz', 'pyzw', 'pyc', 'rb', 'pl', 'php', 'ahk', 'au3', 'xll', // interpreters a student PC may have
  };

  /// Desktops show these in their folder instead of starting them.
  static bool isRunnable(String path) => _runnable.contains(path.split('.').last.toLowerCase());

  /// Marks a downloaded file as coming from the internet on Windows
  /// (SmartScreen and Office's Protected View then apply). Never throws.
  static void markFromInternet(File file) {
    if (kIsWeb || !Platform.isWindows) return;
    try {
      File('${file.path}:Zone.Identifier').writeAsStringSync('[ZoneTransfer]\r\nZoneId=3\r\n');
    } catch (_) {
      // Not NTFS (FAT stick, network share): nothing to mark.
    }
  }

  // ponytail: synchronous I/O, a few hundred course files at most.

  /// Removes all downloads of a profile. Never throws.
  static Future<void> deleteAll(String scope) async {
    try {
      final dir = _profileDir(await base(), scope);
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    } catch (_) {
      // Nothing there, or a file in use: the next clear tries again.
    }
  }

  /// Size of all downloads of a profile in bytes (0 if none).
  static Future<int> sizeOf(String scope) async {
    try {
      final dir = _profileDir(await base(), scope);
      if (!dir.existsSync()) return 0;
      return dir.listSync(recursive: true).whereType<File>().fold<int>(0, (sum, f) => sum + f.lengthSync());
    } catch (_) {
      return 0;
    }
  }

  /// Opens a downloaded file: Quick Look on iOS, another app on Android,
  /// the default program on desktops (programs: their folder).
  static Future<void> open(File file, {String? mime}) async {
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) return FilesBridge.open(file.path, mime: mime);
    // Also a copy in the documents folder that an older Schulpult left unmarked.
    markFromInternet(file);
    final target = isRunnable(file.path) ? Uri.directory(file.parent.path) : Uri.file(file.path);
    if (!await launch(target)) throw const FileOpenException('no_app');
  }

  /// Opens [uri] in its app (tests replace it).
  @visibleForTesting
  static Future<bool> Function(Uri uri) launch = launchUrl;
}
