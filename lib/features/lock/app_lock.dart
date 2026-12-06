import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/units_logo.dart';
import 'package:units/l10n/l10n.dart';

/// Asks the system for fingerprint, face or the device PIN.
typedef AppAuthenticator = Future<bool> Function(String reason);

/// Device authentication for the app lock (`local_auth`).
abstract final class AppLockService {
  static final _auth = LocalAuthentication();

  /// Android, iOS, macOS and Windows offer a system prompt; Linux and the web
  /// do not, so the option is hidden there.
  static bool get isSupported =>
      !kIsWeb &&
      const {
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.macOS,
        TargetPlatform.windows,
      }.contains(defaultTargetPlatform);

  /// Whether a screen lock (biometrics or PIN) is set up on this device.
  static Future<bool> available() async {
    if (!isSupported) return false;
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  /// Shows the system prompt; the device PIN is always allowed as fallback.
  static Future<bool> authenticate(String reason) async {
    if (!isSupported) return true;
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}

/// Covers the app with a lock screen at start and after [timeout] in the
/// background, until the user authenticates.
///
/// The app below stays mounted (routes, scroll positions and drafts survive);
/// it is only hidden and removed from the semantics tree while locked.
class AppLockGate extends StatefulWidget {
  const AppLockGate({
    super.key,
    required this.enabled,
    required this.timeout,
    required this.child,
    this.authenticate = AppLockService.authenticate,
    this.clock = DateTime.now,
    this.lockOnStart = true,
  });

  final bool enabled;
  final Duration timeout;
  final Widget child;
  final AppAuthenticator authenticate;
  final DateTime Function() clock;

  /// Lock when the gate is first built with [enabled] (a cold start).
  final bool lockOnStart;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  late bool _locked = widget.enabled && widget.lockOnStart;
  bool _authenticating = false;
  bool _failed = false;
  DateTime? _backgroundSince;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_locked) WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  @override
  void didUpdateWidget(AppLockGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Turning the lock off opens the app; turning it on (the user just
    // confirmed with the prompt in the settings) keeps it open for now.
    if (!widget.enabled && _locked) setState(() => _locked = false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The system prompt itself sends the app to inactive/paused.
    if (!widget.enabled || _authenticating) return;
    switch (state) {
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        _backgroundSince ??= widget.clock();
      case AppLifecycleState.resumed:
        final since = _backgroundSince;
        _backgroundSince = null;
        if (!_locked && since != null && widget.clock().difference(since) >= widget.timeout) {
          setState(() {
            _locked = true;
            _failed = false;
          });
          WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
        }
      case AppLifecycleState.inactive || AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _unlock() async {
    if (!mounted || !_locked || _authenticating) return;
    setState(() => _authenticating = true);
    final ok = await widget.authenticate(context.l10n.lockReason);
    if (!mounted) return;
    setState(() {
      _authenticating = false;
      _locked = !ok;
      _failed = !ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: _locked,
          child: TickerMode(enabled: !_locked, child: widget.child),
        ),
        if (_locked)
          _LockScreen(
            busy: _authenticating,
            failed: _failed,
            onUnlock: _unlock,
          ),
      ],
    );
  }
}

class _LockScreen extends StatelessWidget {
  const _LockScreen({required this.busy, required this.failed, required this.onUnlock});

  final bool busy;
  final bool failed;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    return Material(
      color: colors.canvas,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const UnitsLogo(size: 72),
                const SizedBox(height: 24),
                Icon(Icons.lock_outline_rounded, color: colors.textSecondary, size: 28),
                const SizedBox(height: 12),
                Text(l10n.lockTitle, style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
                const SizedBox(height: 6),
                Text(
                  failed ? l10n.lockFailed : l10n.lockHint,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: failed ? colors.signalDanger : colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: busy ? null : onUnlock,
                  icon: const Icon(Icons.fingerprint_rounded),
                  label: Text(l10n.lockUnlock),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
