import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Offset;

import '../face/face_act.dart';
import 'companion_controller.dart';
import 'emotion.dart';
import 'emotion_detector.dart';
import 'hum_kind.dart';
import 'personality_responses.dart';
import 'pose.dart';

/// MIMO playing with the phone's senses (roadmap step 3): picked up,
/// tilted, laid face down (the mute gesture), camera covered (peekaboo),
/// palm on the face ("shh"). Also decides, for every little reaction,
/// whether MIMO says a line or just hums: in Calm mode, at night or when
/// it should not talk, it hums (idea 11).
class SensePlay extends ChangeNotifier {
  SensePlay({
    required this.companion,
    required this.say,
    required this.hum,
    required this.calm,
    required this.quiet,
    required this.canTalk,
    required this.applyMute,
    bool Function()? canTalkDirect,
    this.log,
    math.Random? random,
    DateTime Function()? clock,
  }) : canTalkDirect = canTalkDirect ?? canTalk,
       _r = random ?? math.Random(),
       _clock = clock ?? DateTime.now;

  final CompanionController companion;

  /// Interrupts and says a pre-written line (robot-initiated).
  final Future<void> Function(Line line) say;
  final void Function(HumKind kind) hum;

  /// Calm mode on.
  final bool Function() calm;

  /// Quiet hours now.
  final bool Function() quiet;

  /// Nothing else is going on (voice idle, no answer pending, app visible,
  /// no camera screen): a line would not cut anyone off.
  final bool Function() canTalk;

  /// For [react] with `direct`: MIMO may talk over listening / thinking (the
  /// user is playing with it), not over music or the camera screen.
  final bool Function() canTalkDirect;

  /// Mutes / unmutes the rest of the app (stop talking, end the
  /// conversation, release the wake word).
  final void Function(bool muted) applyMute;
  final void Function(String action, String detail)? log;
  final math.Random _r;
  final DateTime Function() _clock;

  bool _muted = false;

  /// Laid face down: no talking, no listening, no humming until turned up.
  bool get muted => _muted;

  DateTime? _coveredAt;
  Timer? _darkTimer;

  /// A small reaction: a line, or a hum when MIMO should stay quiet (Calm,
  /// night, busy) or when [chance] says so (so it does not talk every
  /// time). Muted: nothing.
  ///
  /// [direct]: the user is playing with MIMO on purpose (peekaboo): MIMO
  /// answers with words even in Calm mode / at night (the user asked for a
  /// real voice there, not a beep).
  Future<void> react(
    Line line,
    HumKind kind, {
    double chance = 1,
    bool direct = false,
  }) async {
    if (_muted) return;
    final talk = direct
        ? canTalkDirect()
        : !calm() && !quiet() && canTalk() && _r.nextDouble() < chance;
    if (talk) {
      await say(line);
    } else {
      hum(kind);
    }
  }

  /// Only a hum (and nothing when muted).
  void hmm(HumKind kind) {
    if (!_muted) hum(kind);
  }

  void setMuted(bool on) {
    if (_muted == on) return;
    _muted = on;
    log?.call('gesture', on ? 'mute (face down)' : 'unmute (face up)');
    applyMute(on);
    notifyListeners();
  }

  // ------------------------------------------------------------- the IMU

  void onPose(PoseEvent e) {
    switch (e) {
      case PoseEvent.faceDown:
        setMuted(true);
        companion.show(
          const DetectedEmotion(Emotion.sleepy, 0.8, source: 'gesture'),
          hold: const Duration(minutes: 30),
        );
      case PoseEvent.faceUp:
        if (!_muted) return;
        setMuted(false);
        companion
          ..interact()
          ..play(FaceAct.what)
          ..show(
            const DetectedEmotion(Emotion.curious, 0.6, source: 'gesture'),
            hold: const Duration(seconds: 3),
          );
        hum(HumKind.curious);
      case PoseEvent.pickedUp:
        if (_muted) return;
        final wasAsleep = companion.idle.asleep;
        companion.interact(touch: true);
        if (wasAsleep) {
          hum(HumKind.grumble);
          return;
        }
        companion.play(FaceAct.what);
        unawaited(
          react(
            _pick('pose.pickup', PoseLines.pickedUp),
            HumKind.surprised,
            chance: 0.6,
          ),
        );
      case PoseEvent.tiltRight || PoseEvent.tiltLeft:
        if (_muted || companion.idle.asleep) return;
        final side = e == PoseEvent.tiltRight ? 1.0 : -1.0;
        companion.gazeAt(
          Offset(0.95 * side, 0.45),
          hold: const Duration(seconds: 4),
        );
        unawaited(
          react(
            _pick('pose.tilt', PoseLines.tilted),
            HumKind.curious,
            chance: 0.3,
          ),
        );
      case PoseEvent.level:
        if (_muted || companion.idle.asleep) return;
        companion.gazeAt(Offset.zero, hold: const Duration(milliseconds: 600));
    }
  }

  // ---------------------------------------------------------- the camera

  /// Peekaboo: covered then uncovered within 10 s = "bouh! l9itek!".
  void onCovered(bool covered) {
    if (_muted || companion.idle.asleep) return;
    if (covered) {
      _coveredAt = _clock();
      companion.play(FaceAct.peekaboo);
      _darkTimer?.cancel();
      _darkTimer = Timer(const Duration(seconds: 10), () {
        if (_coveredAt != null) {
          unawaited(react(PoseLines.dark, HumKind.sad, direct: true));
        }
      });
      log?.call('perception', 'eyes covered');
      return;
    }
    final at = _coveredAt;
    _coveredAt = null;
    _darkTimer?.cancel();
    if (at == null) return;
    if (_clock().difference(at) <= const Duration(seconds: 10)) {
      companion
        ..interact()
        ..play(FaceAct.sparkle)
        ..show(
          const DetectedEmotion(Emotion.happy, 0.8, source: 'gesture'),
          hold: const Duration(seconds: 3),
        );
      unawaited(
        react(
          _pick('pose.peek', PoseLines.peekaboo),
          HumKind.happy,
          direct: true,
        ),
      );
    } else {
      hum(HumKind.content);
    }
  }

  // ------------------------------------------------------------ the face

  /// Palm (3+ fingers) on the face: "shh" — stops talking and listening at
  /// once, like the horn on Ollobot.
  void onPalm() {
    log?.call('gesture', 'palm (shh)');
    applyMute(true);
    applyMute(false);
    companion.show(
      const DetectedEmotion(Emotion.neutral, 0.4, source: 'gesture'),
      hold: const Duration(seconds: 2),
    );
    hmm(HumKind.content);
  }

  Line _pick(String cat, List<Line> pool) =>
      companion.novelty.pick(cat, pool, (l) => l.darijaLatin);

  @override
  void dispose() {
    _darkTimer?.cancel();
    super.dispose();
  }
}
