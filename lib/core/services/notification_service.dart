import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// The one notifications plugin of the app: initialization for every
/// platform, permissions and tap routing (payloads are `units://` links).
abstract final class NotificationService {
  static final FlutterLocalNotificationsPlugin plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static final _taps = StreamController<Uri>.broadcast();

  /// Links of tapped notifications while the app runs.
  static Stream<Uri> get taps => _taps.stream;

  static TargetPlatform get _platform => defaultTargetPlatform;

  static bool get isSupported =>
      !kIsWeb &&
      const {
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.macOS,
        TargetPlatform.linux,
        TargetPlatform.windows,
      }.contains(_platform);

  /// Linux cannot schedule; reminders are shown by in-app timers there.
  static bool get canSchedule => isSupported && _platform != TargetPlatform.linux;

  static bool get isAndroid => !kIsWeb && _platform == TargetPlatform.android;

  static Future<bool> init() async {
    if (_initialized) return true;
    if (!isSupported) return false;
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    try {
      await plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: darwin,
          macOS: darwin,
          linux: LinuxInitializationSettings(defaultActionName: 'Schulpult'),
          windows: WindowsInitializationSettings(
            appName: 'Schulpult',
            appUserModelId: 'NairolfDev.Schulpult',
            guid: '5b8f0f3e-7c1d-4a8e-9a55-2d7c1e6f4b21',
          ),
        ),
        onDidReceiveNotificationResponse: (response) {
          final uri = linkOf(response.payload);
          if (uri != null) _taps.add(uri);
        },
      );
      _initialized = true;
    } catch (_) {
      // Plugin missing (tests) or the platform refused.
    }
    return _initialized;
  }

  static Uri? linkOf(String? payload) {
    final uri = Uri.tryParse(payload ?? '');
    return uri != null && uri.scheme == 'units' ? uri : null;
  }

  /// The link of the notification that started the app, if any.
  static Future<Uri?> launchLink() async {
    if (!await init()) return null;
    try {
      final details = await plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp != true) return null;
      return linkOf(details!.notificationResponse?.payload);
    } catch (_) {
      return null;
    }
  }

  /// Asks for permission where the platform needs it. Returns whether
  /// notifications may be shown (true where nothing needs asking).
  static Future<bool> requestPermission() async {
    if (!await init()) return false;
    try {
      switch (_platform) {
        case TargetPlatform.android:
          return await plugin
                  .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
                  ?.requestNotificationsPermission() ??
              false;
        case TargetPlatform.iOS:
          return await plugin
                  .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
                  ?.requestPermissions(alert: true, badge: true, sound: true) ??
              false;
        case TargetPlatform.macOS:
          return await plugin
                  .resolvePlatformSpecificImplementation<MacOSFlutterLocalNotificationsPlugin>()
                  ?.requestPermissions(alert: true, badge: true, sound: true) ??
              false;
        default:
          return true;
      }
    } catch (_) {
      return false;
    }
  }
}
