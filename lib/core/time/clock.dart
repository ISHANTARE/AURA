import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'time_text.dart';

/// The time, updated with every minute and whenever the app comes back.
///
/// Everything that depends on "today" or "late" has to watch this, because a
/// database query does not notice that a day has passed.
final nowProvider = NotifierProvider<Clock, DateTime>(Clock.new);

class Clock extends Notifier<DateTime> with WidgetsBindingObserver {
  Timer? _timer;

  @override
  DateTime build() {
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() {
      WidgetsBinding.instance.removeObserver(this);
      _timer?.cancel();
    });
    final now = DateTime.now();
    _wait(now);
    return now;
  }

  void _wait(DateTime now) {
    _timer?.cancel();
    // Counted, because on the day the clocks go back an hour comes twice.
    _timer = Timer(
        Duration(
            seconds: 60 - now.second,
            microseconds: -now.millisecond * 1000 - now.microsecond),
        _tick);
  }

  void _tick() {
    state = DateTime.now();
    _wait(state);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _tick();
      case AppLifecycleState.inactive:
        break; // Still to be seen, for example beside another app.
      case AppLifecycleState.hidden ||
            AppLifecycleState.paused ||
            AppLifecycleState.detached:
        _timer?.cancel();
    }
  }
}

extension ClockOfContext on BuildContext {
  /// Times the way this phone shows them.
  TimeText get timeText =>
      TimeText(use24Hour: MediaQuery.alwaysUse24HourFormatOf(this));
}
