import 'dart:async';

import '../../core/robot_body.dart';
import '../personality/companion_controller.dart';
import 'body_hub.dart';

/// Keeps every body showing what the brain feels: emotion changes go to
/// all bodies, and a body that just connected gets the current emotion
/// and mood at once. Touch / presence from the bodies wake the brain.
class BodySync {
  BodySync({required this.companion, required this.hub});
  final CompanionController companion;
  final BodyHub hub;
  final Set<String> _known = {};
  final List<StreamSubscription<Object>> _subs = [];
  bool _started = false;

  void start() {
    if (_started) return;
    _started = true;
    _known.addAll(hub.bodies.map((b) => b.id));
    companion.addListener(_onBrain);
    hub.addListener(_onBodies);
    _subs
      ..add(
        hub.touch.listen((t) {
          // Phone face touches are handled by the face's own gestures.
          if (!t.handledByFace) companion.interact(touch: true);
        }),
      )
      ..add(
        hub.presence.listen((p) {
          if (p.present) companion.interact();
        }),
      );
  }

  void _onBrain() {
    final e = companion.emotion;
    if (e == hub.lastEmotion) return;
    unawaited(hub.showFace(e, intensity: companion.intensity));
  }

  void _onBodies() {
    for (final b in hub.bodies) {
      if (_known.add(b.id)) unawaited(_bringUpToDate(b));
    }
    _known.retainAll(hub.bodies.map((b) => b.id));
  }

  Future<void> _bringUpToDate(RobotBody b) async {
    await b.showFace(companion.emotion, intensity: companion.intensity);
    final eyes = companion.eyes;
    await b.setMood(companion.mood.name, {
      'blink_min_s': eyes.blinkMin,
      'blink_max_s': eyes.blinkMax,
      'lid': eyes.lid,
      'widen': eyes.widen,
    });
  }

  void stop() {
    if (!_started) return;
    _started = false;
    companion.removeListener(_onBrain);
    hub.removeListener(_onBodies);
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
  }
}
