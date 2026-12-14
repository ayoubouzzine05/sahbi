import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Pomodoro phases. [work]: MIMO stays quiet; [rest]: a short break.
enum FocusPhase { idle, work, rest }

/// What just happened (the app turns it into a spoken line).
enum FocusEvent { started, workDone, restDone, allDone, stopped }

/// Focus buddy (roadmap step 6, idea 9): work rounds with breaks between,
/// e.g. 4 × (25 min work + 5 min break). During work MIMO is quiet (no
/// remarks, no hums, no friend chats); at the end of each round it
/// celebrates and sends you on a break, then calls you back.
///
/// Pure logic with an injectable clock; [tick] is driven by a 1 s timer
/// started with the session (tests call [tick] directly).
class FocusSession extends ChangeNotifier {
  FocusSession({DateTime Function()? clock, this.onEvent, this.onSave})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  /// Called on every phase change (not for [tick]s in between).
  void Function(FocusEvent e)? onEvent;

  /// Called when something worth saving changed (rounds done today, the
  /// running session so it survives an app restart).
  void Function(String json)? onSave;

  FocusPhase phase = FocusPhase.idle;
  Duration work = const Duration(minutes: 25);
  Duration rest = const Duration(minutes: 5);

  /// 1-based number of the current work round.
  int round = 0;

  /// Rounds planned in this session.
  int rounds = 4;

  DateTime? _endsAt;
  DateTime? _startedAt;
  Timer? _ticker;

  /// Work minutes finished in the current session (for "you focused …").
  int focusedMinutes = 0;

  String _day = '';
  int _doneToday = 0;

  /// Work rounds finished today (all sessions).
  int get doneToday {
    _rollDay();
    return _doneToday;
  }

  bool get active => phase != FocusPhase.idle;

  /// MIMO must be quiet now (work phase only; breaks are for chatting).
  bool get quiet => phase == FocusPhase.work;

  /// Time left in the current phase (zero when idle).
  Duration get left {
    final e = _endsAt;
    if (e == null || !active) return Duration.zero;
    final d = e.difference(_clock());
    return d.isNegative ? Duration.zero : d;
  }

  /// Progress of the current phase, 0..1.
  double get progress {
    if (!active) return 0;
    final total = phase == FocusPhase.work ? work : rest;
    if (total.inMilliseconds <= 0) return 1;
    return (1 - left.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
  }

  static String dayKey(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  void _rollDay() {
    final k = dayKey(_clock());
    if (k != _day) {
      _day = k;
      _doneToday = 0;
    }
  }

  /// Starts a new session (a running one is replaced).
  void start({Duration? work, Duration? rest, int rounds = 4}) {
    if (work != null && work > Duration.zero) this.work = work;
    if (rest != null && rest > Duration.zero) this.rest = rest;
    this.rounds = rounds.clamp(1, 12);
    round = 1;
    focusedMinutes = 0;
    phase = FocusPhase.work;
    _startedAt = _clock();
    _endsAt = _startedAt!.add(this.work);
    _startTicker();
    _changed(FocusEvent.started);
  }

  /// Stops the session. Returns the minutes focused in it (including the
  /// round in progress).
  int stop() {
    if (!active) return 0;
    if (phase == FocusPhase.work) {
      final s = _startedAt;
      if (s != null) focusedMinutes += _clock().difference(s).inMinutes;
    }
    final m = focusedMinutes;
    _end();
    _changed(FocusEvent.stopped);
    return m;
  }

  /// Skips to the end of the current phase (e.g. "skip the break").
  void skip() {
    if (!active) return;
    _endsAt = _clock();
    tick();
  }

  void _end() {
    phase = FocusPhase.idle;
    _endsAt = null;
    _startedAt = null;
    round = 0;
    _ticker?.cancel();
    _ticker = null;
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  /// Advances phases whose time is up; repaints the countdown.
  void tick() {
    if (!active) return;
    final now = _clock();
    final e = _endsAt;
    if (e == null || now.isBefore(e)) {
      notifyListeners();
      return;
    }
    if (phase == FocusPhase.work) {
      focusedMinutes += work.inMinutes;
      _rollDay();
      _doneToday++;
      if (round >= rounds) {
        _end();
        _changed(FocusEvent.allDone);
        return;
      }
      phase = FocusPhase.rest;
      _startedAt = now;
      _endsAt = now.add(rest);
      _changed(FocusEvent.workDone);
    } else {
      round++;
      phase = FocusPhase.work;
      _startedAt = now;
      _endsAt = now.add(work);
      _changed(FocusEvent.restDone);
    }
  }

  void _changed(FocusEvent e) {
    notifyListeners();
    onSave?.call(toJson());
    onEvent?.call(e);
  }

  String toJson() => jsonEncode({
    'day': _day,
    'done': _doneToday,
    if (active) ...{
      'phase': phase.name,
      'endsAt': _endsAt?.toIso8601String(),
      'startedAt': _startedAt?.toIso8601String(),
      'round': round,
      'rounds': rounds,
      'work': work.inSeconds,
      'rest': rest.inSeconds,
      'focused': focusedMinutes,
    },
  });

  /// Restores today's count and a session that is still running (an
  /// expired one is dropped: MIMO does not announce a break hours late).
  void restore(String? json) {
    if (json == null || json.isEmpty) return;
    try {
      final m = jsonDecode(json) as Map<String, dynamic>;
      _day = m['day'] as String? ?? '';
      _doneToday = (m['done'] as num?)?.toInt() ?? 0;
      _rollDay();
      final p = FocusPhase.values.asNameMap()[m['phase']];
      final ends = DateTime.tryParse(m['endsAt'] as String? ?? '');
      if (p == null || p == FocusPhase.idle || ends == null) return;
      if (!ends.isAfter(_clock())) return;
      phase = p;
      _endsAt = ends;
      _startedAt = DateTime.tryParse(m['startedAt'] as String? ?? '');
      round = (m['round'] as num?)?.toInt() ?? 1;
      rounds = (m['rounds'] as num?)?.toInt() ?? 4;
      work = Duration(seconds: (m['work'] as num?)?.toInt() ?? 1500);
      rest = Duration(seconds: (m['rest'] as num?)?.toInt() ?? 300);
      focusedMinutes = (m['focused'] as num?)?.toInt() ?? 0;
      _startTicker();
      notifyListeners();
    } catch (_) {
      // A damaged save starts fresh.
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
