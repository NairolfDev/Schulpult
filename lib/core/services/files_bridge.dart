import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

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
