import 'dart:async';

import 'package:flutter/widgets.dart';

/// Publishes the current time every [interval] (aligned to the next full
/// minute) and immediately when the app returns to the foreground. Drives
/// progress bars, the "now" line and past-lesson dimming.
class NowTicker extends ValueNotifier<DateTime> with WidgetsBindingObserver {
  NowTicker({
    DateTime Function()? clock,
    this.interval = const Duration(seconds: 15),
  })  : _clock = clock ?? DateTime.now,
        super((clock ?? DateTime.now)());

  final DateTime Function() _clock;
  final Duration interval;
  Timer? _alignTimer;
  Timer? _timer;
  bool _started = false;

  /// Starts ticking. Safe to call more than once.
  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  void _schedule() {
    _alignTimer?.cancel();
    _timer?.cancel();
    final now = _clock();
    final untilNextMinute = Duration(
      seconds: 60 - now.second,
      milliseconds: -now.millisecond,
    );
    _alignTimer = Timer(untilNextMinute, () {
      tick();
      _timer = Timer.periodic(interval, (_) => tick());
    });
  }

  /// Publishes the current time now.
  void tick() => value = _clock();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      tick();
      _schedule();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _alignTimer?.cancel();
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    _alignTimer?.cancel();
    _timer?.cancel();
    if (_started) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// Provides a [NowTicker] to the widget tree. Widgets that call [NowScope.of]
/// rebuild on every tick.
class NowScope extends InheritedNotifier<NowTicker> {
  const NowScope({super.key, required NowTicker ticker, required super.child})
      : super(notifier: ticker);

  /// Current time; registers a rebuild dependency.
  static DateTime of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<NowScope>();
    return scope?.notifier?.value ?? DateTime.now();
  }

  /// Current time without a rebuild dependency.
  static DateTime read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<NowScope>();
    return scope?.notifier?.value ?? DateTime.now();
  }
}
