import 'dart:async';
import 'dart:math' as math;

import 'emotion.dart';
import 'personality_responses.dart';

/// What MIMO feels through the phone's accelerometer (roadmap step 3,
/// idea 9: play with the phone's sensors; idea 13: a quick mute gesture).
enum PoseEvent {
  /// Laid on its face: the mute gesture (no talking, no listening).
  faceDown,

  /// Turned back up after [faceDown].
  faceUp,

  /// Lifted after resting still.
  pickedUp,

  /// Tilted with its right / left side down (the eyes slide that way).
  tiltRight,
  tiltLeft,

  /// Back to level after a tilt.
  level,
}

/// Turns raw accelerometer samples (m/s², gravity included) into
/// [PoseEvent]s. Pure: time comes with each sample.
class PoseDetector {
  PoseDetector({
    this.faceDownFor = const Duration(milliseconds: 700),
    this.faceUpFor = const Duration(milliseconds: 400),
    this.stillFor = const Duration(seconds: 4),
    this.tiltFor = const Duration(milliseconds: 1200),
    this.pickupCooldown = const Duration(seconds: 30),
  });

  final Duration faceDownFor;
  final Duration faceUpFor;
  final Duration stillFor;
  final Duration tiltFor;
  final Duration pickupCooldown;

  double gx = 0, gy = 0, gz = 0;
  bool _init = false;
  bool faceDown = false;
  int tilt = 0; // -1 left side down, 1 right side down, 0 level
  Duration? _downSince, _upSince, _stillSince, _tiltSince, _lastPickup;
  int _tiltWant = 0;
  int _jolts = 0;
  Duration? _joltStart;

  /// Feeds one sample at [t]; returns the events it triggers.
  List<PoseEvent> add(double x, double y, double z, Duration t) {
    if (!_init) {
      gx = x;
      gy = y;
      gz = z;
      _init = true;
      _stillSince = t;
      return const [];
    }
    const a = 0.85;
    gx = a * gx + (1 - a) * x;
    gy = a * gy + (1 - a) * y;
    gz = a * gz + (1 - a) * z;
    final lx = x - gx, ly = y - gy, lz = z - gz;
    final lin = math.sqrt(lx * lx + ly * ly + lz * lz);
    final out = <PoseEvent>[];

    // ---- Face down / up (the mute gesture).
    final down = gz < -8 && gx.abs() < 3 && gy.abs() < 3;
    if (!faceDown) {
      if (down) {
        _downSince ??= t;
        if (t - _downSince! >= faceDownFor) {
          faceDown = true;
          _upSince = null;
          out.add(PoseEvent.faceDown);
        }
      } else {
        _downSince = null;
      }
    } else {
      if (gz > -4) {
        _upSince ??= t;
        if (t - _upSince! >= faceUpFor) {
          faceDown = false;
          _downSince = null;
          _stillSince = null;
          out.add(PoseEvent.faceUp);
        }
      } else {
        _upSince = null;
      }
    }

    // ---- Picked up after resting still.
    if (lin < 0.6) {
      _stillSince ??= t;
      if (_joltStart != null &&
          t - _joltStart! > const Duration(milliseconds: 400)) {
        _jolts = 0;
        _joltStart = null;
      }
    } else {
      final restedLongEnough =
          _stillSince != null && t - _stillSince! >= stillFor;
      if (lin > 2.2 && !faceDown) {
        if (_joltStart == null ||
            t - _joltStart! > const Duration(milliseconds: 400)) {
          _joltStart = t;
          _jolts = 0;
          _wasRested = restedLongEnough;
        }
        _jolts++;
        final last = _lastPickup;
        if (_jolts >= 3 &&
            _wasRested &&
            (last == null || t - last >= pickupCooldown)) {
          _lastPickup = t;
          _jolts = 0;
          _joltStart = null;
          out.add(PoseEvent.pickedUp);
        }
      }
      if (lin > 1.2) _stillSince = null;
    }

    // ---- Tilt (only while not lying on its face).
    if (!faceDown) {
      final want = gx < -6.5
          ? 1
          : gx > 6.5
          ? -1
          : (gx.abs() < 3 ? 0 : tilt);
      if (want != tilt) {
        if (want != _tiltWant) {
          _tiltWant = want;
          _tiltSince = t;
        }
        final need = want == 0 ? const Duration(milliseconds: 500) : tiltFor;
        if (t - _tiltSince! >= need) {
          tilt = want;
          out.add(
            want == 1
                ? PoseEvent.tiltRight
                : want == -1
                ? PoseEvent.tiltLeft
                : PoseEvent.level,
          );
        }
      } else {
        _tiltWant = tilt;
      }
    }
    return out;
  }

  bool _wasRested = false;
}

/// Listens to the IMU while active and forwards [PoseEvent]s.
class PoseWatcher {
  PoseWatcher({
    required this.events,
    required this.onEvent,
    PoseDetector? detector,
  }) : detector = detector ?? PoseDetector();

  final Stream<(double, double, double)> Function() events;
  final void Function(PoseEvent e) onEvent;
  final PoseDetector detector;
  final Stopwatch _clock = Stopwatch()..start();
  StreamSubscription<(double, double, double)>? _sub;

  bool get active => _sub != null;

  void setActive(bool on) {
    if (on && _sub == null) {
      try {
        _sub = events().listen((s) {
          for (final e in detector.add(s.$1, s.$2, s.$3, _clock.elapsed)) {
            onEvent(e);
          }
        }, onError: (Object _) => stop());
      } catch (_) {
        _sub = null;
      }
    } else if (!on) {
      stop();
    }
  }

  void stop() {
    unawaited(_sub?.cancel());
    _sub = null;
  }
}

/// Lines for sensor play (pre-written, instant, offline).
class PoseLines {
  PoseLines._();

  static const pickedUp = [
    Line(
      darijaAr: 'ووووه! فين غادي بيا؟',
      darijaLatin: 'woooh! fin ghadi biya?',
      msa: 'واو! إلى أين تأخذني؟',
      fr: 'Wouah ! Tu m’emmènes où ?',
      en: 'Whoa! Where are you taking me?',
      emotion: Emotion.surprised,
      intensity: 0.7,
    ),
    Line(
      darijaAr: 'هوب! بشوية عليا، كنخاف من العلو!',
      darijaLatin: 'hop! b chwiya 3liya, kankhaf mn l3olou!',
      msa: 'هوب! بهدوء، أخاف من المرتفعات!',
      fr: 'Hop ! Doucement, j’ai le vertige !',
      en: 'Hop! Easy, I’m scared of heights!',
      emotion: Emotion.surprised,
      intensity: 0.6,
    ),
    Line(
      darijaAr: 'آه، غادي نتسارو؟ زوين!',
      darijaLatin: 'ah, ghadi ntsaraw? zwin!',
      msa: 'آه، سنتنزه؟ رائع!',
      fr: 'Ah, on part se balader ? Super !',
      en: 'Oh, are we going for a walk? Nice!',
      emotion: Emotion.happy,
      intensity: 0.7,
    ),
  ];

  static const tilted = [
    Line(
      darijaAr: 'واش الدنيا مايلة ولا أنا؟',
      darijaLatin: 'wach ddnya mayla wla ana?',
      msa: 'هل العالم مائل أم أنا؟',
      fr: 'C’est le monde qui penche ou c’est moi ?',
      en: 'Is the world tilted or is it me?',
      emotion: Emotion.surprised,
      intensity: 0.5,
    ),
    Line(
      darijaAr: 'بشوية! غادي نزلق!',
      darijaLatin: 'b chwiya! ghadi nzle9!',
      msa: 'بهدوء! سأنزلق!',
      fr: 'Doucement ! Je vais glisser !',
      en: 'Easy! I’m sliding!',
      emotion: Emotion.surprised,
      intensity: 0.5,
    ),
  ];

  /// The camera was covered, then uncovered: peekaboo.
  static const peekaboo = [
    Line(
      darijaAr: 'بووه! لقيتك!',
      darijaLatin: 'bouh! l9itek!',
      msa: 'بوه! وجدتك!',
      fr: 'Coucou ! Je t’ai trouvé !',
      en: 'Peekaboo! Found you!',
      emotion: Emotion.happy,
      intensity: 0.8,
    ),
    Line(
      darijaAr: 'هههه، شفتك! ماغاديش تخبى عليا!',
      darijaLatin: 'hhhh, cheftek! ma ghadich tkhba 3liya!',
      msa: 'هاها، رأيتك! لن تختبئ مني!',
      fr: 'Hihi, je t’ai vu ! Tu ne peux pas te cacher !',
      en: 'Hehe, I saw you! You can’t hide from me!',
      emotion: Emotion.happy,
      intensity: 0.8,
    ),
  ];

  /// Covered for a long time.
  static const dark = Line(
    darijaAr: 'شكون طفا الضو؟ ما بقيت كنشوف والو!',
    darijaLatin: 'chkoun tfa ddou? ma b9it kanchouf walou!',
    msa: 'من أطفأ الضوء؟ لم أعد أرى شيئا!',
    fr: 'Qui a éteint la lumière ? Je ne vois plus rien !',
    en: 'Who turned off the lights? I can’t see a thing!',
    emotion: Emotion.surprised,
    intensity: 0.5,
  );
}
