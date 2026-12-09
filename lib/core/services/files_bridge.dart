import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:units/core/services/eduvidual_documents.dart';

export 'package:units/core/services/eduvidual_documents.dart' show DocsFolderException;

/// Opening a file failed: `no_app` (nothing can open it) or `denied`.
class FileOpenException implements Exception {
  const FileOpenException(this.code);

  final String code;

  @override
  String toString() => 'FileOpenException($code)';
}

/// Course files on phones (FilesBridge.kt, AppDelegate.swift): is this a
/// desktop (Chromebook/Googlebook, a phone on a monitor), and opening files.
class FilesBridge {
  const FilesBridge._();

  static const _channel = MethodChannel('schulpult/files');

  /// Tests pretend to run on Android.
  static bool isAndroid = !kIsWeb && Platform.isAndroid;

  /// Chromebook/Googlebook or an Android phone on an external monitor.
  static final desktop = ValueNotifier<bool>(false);

  /// Reads [desktop] again (start, resume, display changes). Never throws.
  static Future<void> refresh() async {
    if (!isAndroid) return;
    try {
      desktop.value = await _channel.invokeMethod<bool>('isDesktop') ?? false;
    } catch (_) {
      // Keep the last answer.
    }
  }

  /// Opens a downloaded file in another app (Android) or Quick Look (iOS).
  static Future<void> open(String path, {String? mime}) async {
    try {
      await _channel.invokeMethod<void>('open', {'path': path, 'mime': mime});
    } on PlatformException catch (e) {
      throw FileOpenException(e.code);
    }
  }
}

/// A documents folder picked through the system on Android (`content://`
/// tree), written by FilesBridge.kt.
class SafDocsTarget implements DocsTarget {
  SafDocsTarget(this.tree);

  final String tree;

  Future<T?> _call<T>(String method, [Map<String, Object?> args = const {}]) async {
    try {
      return await FilesBridge._channel.invokeMethod<T>(method, {'tree': tree, ...args});
    } on PlatformException catch (e) {
      throw DocsFolderException(e.code);
    }
  }

  @override
  Future<Map<String, ({int size, DateTime? modified})>> list() async {
    final raw = await _call<Map<Object?, Object?>>('docsList') ?? const {};
    return {
      for (final e in raw.entries)
        if ((e.key, e.value) case (final String rel, [final int size, final int? ms]))
          rel: (size: size, modified: ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms)),
    };
  }

  @override
  Future<String?> read(String rel) async {
    final bytes = await _call<Uint8List>('docsRead', {'rel': rel});
    return bytes == null ? null : utf8.decode(bytes, allowMalformed: true);
  }

  /// Only the path of [src] crosses the channel; [src] is deleted after.
  // ponytail: overwrites in place ("wt"); a write that dies halfway leaves a
  // half file until the next sync sees the wrong size and loads it again.
  // Write to a sibling and rename if that ever bites (renameDocument).
  @override
  Future<void> writeFile(String rel, File src) async {
    try {
      await _call<void>('docsWrite', {'rel': rel, 'path': src.path});
    } finally {
      if (await src.exists()) await src.delete();
    }
  }

  @override
  Future<void> writeText(String rel, String text) =>
      _call<void>('docsWrite', {'rel': rel, 'bytes': Uint8List.fromList(utf8.encode(text))});

  @override
  Future<void> delete(String rel) => _call<void>('docsDelete', {'rel': rel});

  /// The lasting permission is there and a test file can be written; else
  /// a [DocsFolderException].
  Future<void> check() => _call<void>('docsCheck');
}
