import 'dart:async';

import 'package:flutter/foundation.dart';

/// One running kitchen timer ("minuteur 5 d9aye9").
class MimoTimer {
  MimoTimer(this.id, this.duration, this.endsAt);
  final int id;
  final Duration duration;
  final DateTime endsAt;
}

/// In-app timers (v3 §4 fast path). They ring while MIMO is running —
/// foreground or with the mic service alive. Real alarms that survive the
/// app being killed come later (§7). NOT VERIFIED on a phone.
class TimerService extends ChangeNotifier {
  TimerService({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final Map<int, (MimoTimer, Timer)> _running = {};
  int _nextId = 1;
  bool _disposed = false;

  /// Called when a timer rings.
  void Function(MimoTimer t)? onDone;

  List<MimoTimer> get timers {
    final l = [for (final e in _running.values) e.$1]
      ..sort((a, b) => a.endsAt.compareTo(b.endsAt));
    return l;
  }

  /// Time left on the timer that rings first; null when none.
  Duration? get nextLeft {
    final l = timers;
    if (l.isEmpty) return null;
    final d = l.first.endsAt.difference(_clock());
    return d.isNegative ? Duration.zero : d;
  }

  MimoTimer start(Duration d) {
    final id = _nextId++;
    final t = MimoTimer(id, d, _clock().add(d));
    _running[id] = (t, Timer(d, () => _ring(id)));
    notifyListeners();
    return t;
  }

  void _ring(int id) {
    if (_disposed) return;
    final e = _running.remove(id);
    if (e == null) return;
    notifyListeners();
    onDone?.call(e.$1);
  }

  /// Cancels one timer (tap on its countdown); false if it already rang.
  bool cancel(int id) {
    final e = _running.remove(id);
    if (e == null) return false;
    e.$2.cancel();
    notifyListeners();
    return true;
  }

  /// Cancels every timer; returns how many were running.
  int cancelAll() {
    final n = _running.length;
    for (final e in _running.values) {
      e.$2.cancel();
    }
    _running.clear();
    if (n > 0) notifyListeners();
    return n;
  }

  @override
  void dispose() {
    _disposed = true;
    for (final e in _running.values) {
      e.$2.cancel();
    }
    _running.clear();
    super.dispose();
  }
}
