import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units_watch_payload/units_watch_payload.dart';
import 'package:watch_connectivity/watch_connectivity.dart';

/// Source of application contexts sent by the phone (abstracted for tests).
abstract class PhoneLink {
  Future<List<Map<String, dynamic>>> receivedContexts();
  Stream<Map<String, dynamic>> get contexts;
}

class WatchConnectivityLink implements PhoneLink {
  WatchConnectivityLink() : _watch = WatchConnectivity();

  final WatchConnectivity _watch;

  @override
  Future<List<Map<String, dynamic>>> receivedContexts() =>
      _watch.receivedApplicationContexts;

  @override
  Stream<Map<String, dynamic>> get contexts => _watch.contextStream;
}

/// Holds the newest timetable from the phone and keeps a copy on the watch,
/// so the app works without the phone nearby.
class PayloadStore extends ChangeNotifier {
  PayloadStore({
    PhoneLink? link,
    Future<SharedPreferences>? prefs,
    Future<void> Function()? refreshSurfaces,
  }) : _link = link ?? WatchConnectivityLink(),
       _prefs = prefs ?? SharedPreferences.getInstance(),
       _refreshSurfaces = refreshSurfaces ?? _refreshNative;

  static const storageKey = 'units_watch_payload';

  final PhoneLink _link;
  final Future<SharedPreferences> _prefs;
  final Future<void> Function() _refreshSurfaces;

  static const _surfaces = MethodChannel('units/surfaces');

  /// Redraws the tile and the complication, which read the saved copy.
  static Future<void> _refreshNative() async {
    try {
      await _surfaces.invokeMethod<void>('refresh');
    } on MissingPluginException {
      // Tests and platforms without the native side.
    } on PlatformException catch (e) {
      debugPrint('Surfaces: $e');
    }
  }
  StreamSubscription<Map<String, dynamic>>? _sub;

  WatchPayload? _payload;
  bool _loaded = false;

  WatchPayload? get payload => _payload;

  /// False until the cached copy has been read.
  bool get loaded => _loaded;

  Future<void> start() async {
    final prefs = await _prefs;
    _offer(WatchPayload.decode(prefs.getString(storageKey)), save: false);
    _loaded = true;
    notifyListeners();
    try {
      _sub = _link.contexts.listen(
        (context) => _offer(WatchPayload.fromContext(context)),
        onError: (Object e) => debugPrint('Phone link: $e'),
      );
      for (final context in await _link.receivedContexts()) {
        _offer(WatchPayload.fromContext(context));
      }
    } catch (e) {
      // No Wearable API (emulator without Play services, tests).
      debugPrint('Phone link unavailable: $e');
    }
  }

  /// Keeps [candidate] if it is newer than what we have.
  void _offer(WatchPayload? candidate, {bool save = true}) {
    if (candidate == null) return;
    final current = _payload;
    if (current != null &&
        !candidate.generatedAt.isAfter(current.generatedAt)) {
      return;
    }
    _payload = candidate;
    notifyListeners();
    if (save) {
      unawaited(
        _prefs
            .then((p) => p.setString(storageKey, candidate.encode()))
            .then((_) => _refreshSurfaces()),
      );
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
