import 'dart:convert';
import 'dart:math' as math;

/// MIMO's "life engine" (roadmap step 3, idea 1): four needs between 0 and
/// 1 that drift with time and change with what happens. They decide when it
/// naps, when it asks to play, and tint its mood. Pure Dart (clock and
/// random injected) so it can run on the phone today and a robot later.
///
/// - energy: drops while awake (faster at night), refills while napping;
/// - fun: drops when nothing happens, a game / music / a trick fills it;
/// - social: drops when alone, talking fills it;
/// - affection: strokes and sweet words fill it, pokes / shakes / insults
///   empty it, slowly comes back to the middle by itself.
class LifeEngine {
  LifeEngine({
    DateTime Function()? clock,
    math.Random? random,
    this.energy = 0.8,
    this.fun = 0.6,
    this.social = 0.6,
    this.affection = 0.6,
  }) : _clock = clock ?? DateTime.now,
       _r = random ?? math.Random() {
    _last = _clock();
  }

  final DateTime Function() _clock;
  final math.Random _r;
  late DateTime _last;

  double energy;
  double fun;
  double social;
  double affection;

  /// When the current nap ends (null = awake or asleep for the night).
  DateTime? napUntil;
  DateTime? _lastNapEnd;
  DateTime? _lastPlayAsk;

  /// The last time the user did anything (for "I missed you").
  DateTime? lastUserAt;

  // Rates per hour.
  static const _energyAwake = 0.10;
  static const _energyNight = 0.22;
  static const _energyNap = 1.6;
  static const _funAlone = 0.30;
  static const _socialAlone = 0.22;
  static const _affectionPull = 0.05;

  static double _c(double v) => v.clamp(0.0, 1.0).toDouble();

  bool get napping {
    final u = napUntil;
    return u != null && _clock().isBefore(u);
  }

  /// Advances the needs to now. [asleep] = the face is asleep (nap or
  /// night), [alone] = nobody did anything for a while, [busy] = talking,
  /// listening, music.
  void tick({
    required bool asleep,
    required bool alone,
    bool busy = false,
    bool night = false,
  }) {
    final now = _clock();
    final h = now.difference(_last).inMilliseconds / 3600000.0;
    _last = now;
    if (h <= 0) return;
    // A phone that slept for hours: cap the jump.
    final dt = math.min(h, 8.0);
    if (asleep) {
      energy = _c(energy + _energyNap * dt);
    } else {
      energy = _c(energy - (night ? _energyNight : _energyAwake) * dt);
    }
    if (alone && !busy) {
      fun = _c(fun - _funAlone * dt);
      social = _c(social - _socialAlone * dt);
    }
    affection = _c(affection + (0.6 - affection) * _affectionPull * dt * 4);
    final u = napUntil;
    if (u != null && !now.isBefore(u)) {
      napUntil = null;
      _lastNapEnd = now;
    }
  }

  // ---------------------------------------------------------------- events

  void userSpoke() {
    lastUserAt = _clock();
    social = _c(social + 0.06);
    fun = _c(fun + 0.02);
  }

  void conversationTurn() => social = _c(social + 0.03);

  void petted() {
    lastUserAt = _clock();
    affection = _c(affection + 0.15);
    social = _c(social + 0.05);
  }

  void poked() {
    lastUserAt = _clock();
    affection = _c(affection - 0.04);
  }

  void shaken() {
    lastUserAt = _clock();
    affection = _c(affection - 0.08);
    energy = _c(energy - 0.03);
  }

  void sweetWord() => affection = _c(affection + 0.1);
  void insulted() => affection = _c(affection - 0.15);

  void played() {
    lastUserAt = _clock();
    fun = _c(fun + 0.35);
    social = _c(social + 0.1);
    energy = _c(energy - 0.05);
  }

  void musicMinute() => fun = _c(fun + 0.02);

  void trickDone() => fun = _c(fun + 0.08);

  // ------------------------------------------------------------- decisions

  /// Tired and alone: take a 12–25 minute nap (null = not now). At most one
  /// nap per 40 minutes.
  Duration? napNow({required Duration idleFor, required bool night}) {
    if (napping || night) return null;
    if (energy >= 0.25 || idleFor < const Duration(minutes: 2)) return null;
    final last = _lastNapEnd;
    if (last != null &&
        _clock().difference(last) < const Duration(minutes: 40)) {
      return null;
    }
    final d = Duration(minutes: 12 + _r.nextInt(14));
    napUntil = _clock().add(d);
    return d;
  }

  /// Woken before the nap was over.
  void wokenUp() {
    if (napUntil != null) {
      napUntil = null;
      _lastNapEnd = _clock();
    }
  }

  /// Bored and lonely but awake enough: MIMO asks to play (at most every
  /// 25 minutes).
  bool get wantsToPlay {
    if (fun >= 0.35 || energy < 0.35 || napping) return false;
    final a = _lastPlayAsk;
    return a == null || _clock().difference(a) >= const Duration(minutes: 25);
  }

  void askedToPlay() => _lastPlayAsk = _clock();

  /// The user comes back after a long absence while MIMO felt lonely.
  bool missedYou({Duration after = const Duration(hours: 3)}) {
    final l = lastUserAt;
    return l != null && _clock().difference(l) >= after && social < 0.35;
  }

  /// How talkative MIMO is right now (scales its own initiatives).
  double get chattiness =>
      (0.4 + (1 - social) * 0.6 + (1 - fun) * 0.3) * (0.4 + energy * 0.6);

  /// A one-word summary for the face and the Debug screen.
  String get mood {
    if (napping) return 'napping';
    if (energy < 0.25) return 'tired';
    if (affection < 0.3) return 'hurt';
    if (social < 0.25) return 'lonely';
    if (fun < 0.3) return 'bored';
    if (fun > 0.7 && social > 0.6) return 'joyful';
    return 'content';
  }

  // ----------------------------------------------------------- persistence

  String toJson() => jsonEncode({
    'e': energy,
    'f': fun,
    's': social,
    'a': affection,
    't': _last.toIso8601String(),
    if (lastUserAt != null) 'u': lastUserAt!.toIso8601String(),
  });

  /// Restores saved needs; the time spent closed is lived "alone" (and
  /// asleep at night, so MIMO wakes up rested).
  void restore(String? json) {
    if (json == null) return;
    try {
      final m = jsonDecode(json) as Map<String, dynamic>;
      double g(String k, double d) => (m[k] as num?)?.toDouble() ?? d;
      energy = _c(g('e', energy));
      fun = _c(g('f', fun));
      social = _c(g('s', social));
      affection = _c(g('a', affection));
      final u = DateTime.tryParse('${m['u']}');
      if (u != null) lastUserAt = u;
      final t = DateTime.tryParse('${m['t']}');
      if (t != null && t.isBefore(_clock())) {
        final away = _clock().difference(t);
        final hours = math.min(away.inMinutes / 60.0, 12.0);
        // Closed overnight = slept: rested, a bit lonely.
        energy = _c(energy + hours * 0.12);
        fun = _c(fun - hours * 0.05);
        social = _c(social - hours * 0.05);
      }
    } catch (_) {
      // Corrupt save: keep the defaults.
    }
  }
}
