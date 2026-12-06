import 'dart:async';

import 'package:flutter/services.dart';

/// Short, consistent haptic feedback that respects the in-app switch
/// (`UserSettings.haptics`, mirrored into [enabled] by the app root).
abstract final class Haptics {
  static bool enabled = true;

  /// Toggling a switch, choosing an option.
  static void selection() {
    if (enabled) unawaited(HapticFeedback.selectionClick());
  }

  /// Checking off a task or homework.
  static void success() {
    if (enabled) unawaited(HapticFeedback.lightImpact());
  }

  /// Something important happened (QR code recognized, unlocked).
  static void strong() {
    if (enabled) unawaited(HapticFeedback.mediumImpact());
  }
}
