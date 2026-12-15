import 'dart:async';
import 'dart:ui' show Offset;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';

import '../face/face_act.dart';
import '../live/scene_watcher.dart';
import 'vision_controller.dart';

export 'vision_controller.dart' show CameraLens;

/// Where movement is in the picture, as a gaze for the face: x and y in
/// -1..1 from the robot's point of view (front camera, not mirrored, so
/// something on the user's right is on the image's left and the robot looks
/// to the screen's right). Null when nothing moved, or when almost
/// everything changed (the phone moved, the light changed).
Offset? motionGaze(
  SceneSignature prev,
  SceneSignature cur, {
  double threshold = 22,
  int minCells = 3,
  double maxShare = 0.6,
}) {
  final n = prev.length < cur.length ? prev.length : cur.length;
  if (n != sceneSigW * sceneSigH) return null;
  var ma = 0, mb = 0;
  for (var i = 0; i < n; i++) {
    ma += prev[i];
    mb += cur[i];
  }
  final shift = (mb - ma) / n;
  var sx = 0.0, sy = 0.0, sw = 0.0;
  var cells = 0;
  for (var i = 0; i < n; i++) {
    final d = (cur[i] - prev[i] - shift).abs();
    if (d < threshold) continue;
    cells++;
    final x = (i % sceneSigW + 0.5) / sceneSigW;
    final y = (i ~/ sceneSigW + 0.5) / sceneSigH;
    sx += x * d;
    sy += y * d;
    sw += d;
  }
  if (cells < minCells || cells > n * maxShare || sw == 0) return null;
  final cx = sx / sw, cy = sy / sw;
  return Offset(
    (1 - 2 * cx).clamp(-1.0, 1.0),
    ((cy - 0.5) * 1.2).clamp(-0.6, 0.6),
  );
}

/// A hand over the camera: almost black right after a lit picture.
/// Uncovered = light again. A dark room never counts (no lit picture
/// before).
class CoverDetector {
  bool covered = false;
  double? _lastBright;

  /// true = just covered, false = just uncovered, null = no change.
  bool? add(SceneSignature sig) {
    if (sig.isEmpty) return null;
    var sum = 0;
    for (final v in sig) {
      sum += v;
    }
    final mean = sum / sig.length;
    if (!covered) {
      final before = _lastBright;
      if (mean < 16 && before != null && before > 45) {
        covered = true;
        return true;
      }
      if (mean >= 16) _lastBright = mean;
      return null;
    }
    if (mean > 35) {
      covered = false;
      _lastBright = mean;
      return false;
    }
    return null;
  }
}

/// Face skit for a reaction from `/v1/vision/react` (null = just the
/// emotion and the line).
FaceAct? reactionAct(Object? reaction) => switch (reaction) {
  'hello' => FaceAct.handsUp,
  'scared' => FaceAct.scared,
  'love' => FaceAct.love,
  'wow' => FaceAct.sparkle,
  'yummy' => FaceAct.eat,
  'drink' => FaceAct.drink,
  'yuck' => FaceAct.grumpy,
  'surprised' => FaceAct.what,
  'robot_friend' => FaceAct.handsUp,
  _ => null,
};

/// Small camera wrapper (injectable for tests).
abstract class EyeCamera {
  /// Opens the front camera. [onLost] fires if the camera is taken away
  /// later (camera toggle off, app in background, live screen).
  Future<bool> open({VoidCallback? onLost});
  Future<Uint8List?> grab();
  Future<void> close();

  /// One picture from [lens] right now (opens and closes it); the front
  /// "eyes" camera, if open, is closed first and must be reopened.
  Future<Uint8List?> snapshot(CameraLens lens);
}

/// The eyes' camera, always through [VisionController] (never a second
/// stream).
class VisionEyeCamera implements EyeCamera {
  VisionEyeCamera(this.vision, {this.preset});
  final VisionController vision;

  /// Picture size when the eyes open (bigger when family faces must be
  /// recognised; low otherwise).
  final ResolutionPreset Function()? preset;
  VisionCamera? _c;

  @override
  Future<bool> open({VoidCallback? onLost}) async {
    if (_c != null && vision.owner == VisionOwner.eyes) return true;
    _c = await vision.acquire(
      VisionOwner.eyes,
      preset: preset?.call() ?? ResolutionPreset.low,
      onRevoked: () {
        _c = null;
        onLost?.call();
      },
    );
    return _c != null;
  }

  @override
  Future<Uint8List?> grab() async => _c?.grab();

  @override
  Future<void> close() async {
    _c = null;
    await vision.release(VisionOwner.eyes);
  }

  @override
  Future<Uint8List?> snapshot(CameraLens lens) async {
    _c = null;
    // Close the eyes quietly first (not a "lost" camera).
    await vision.release(VisionOwner.eyes);
    final cam = await vision.acquire(
      VisionOwner.inspect,
      lens: lens,
      preset: ResolutionPreset.medium,
    );
    if (cam == null) return null;
    try {
      // Let auto-exposure / focus settle on the new camera.
      await Future<void>.delayed(const Duration(milliseconds: 700));
      return await cam.grab();
    } catch (_) {
      return null;
    } finally {
      await vision.release(VisionOwner.inspect);
    }
  }
}

/// The robot's eyes on the face screen: looks through the front camera
/// about once a second while [setWanted] is on. The eyes follow movement,
/// and when the view settles on something new (and the robot is free) one
/// small frame goes to [onReact] (the AI decides whether to react).
/// Frames are kept in memory only (the last one, for "chno hada?").
class RobotEyes extends ChangeNotifier {
  RobotEyes({
    required this.busy,
    required this.onGaze,
    required this.onReact,
    required EyeCamera camera,
    SceneWatcher? watcher,
    DateTime Function()? clock,
    this.interval = const Duration(milliseconds: 900),
    this.dailyLimit = 150,
    this.restAfterNobody = const Duration(minutes: 30),
  }) : _camera = camera,
       _clock = clock ?? DateTime.now,
       watcher =
           watcher ??
           SceneWatcher(
             clock: clock,
             stableFrames: 2,
             changeThreshold: 24,
             minGap: const Duration(seconds: 15),
             userQuietFor: const Duration(seconds: 6),
           );

  /// True while the robot is talking, listening, playing music, asleep…
  final bool Function() busy;
  final void Function(Offset gaze) onGaze;
  final Future<void> Function(Uint8List jpeg) onReact;

  /// Every picture the eyes take (the phone body publishes it as a sense).
  void Function(Uint8List jpeg, CameraLens lens)? onJpeg;

  /// More listeners of the eyes' frames (family faces, step 5).
  final List<void Function(Uint8List jpeg)> frameListeners = [];

  /// The camera was covered (true: a hand over the eyes) or uncovered
  /// (false): MIMO plays peekaboo.
  void Function(bool covered)? onCovered;
  final CoverDetector _cover = CoverDetector();

  @visibleForTesting
  void checkCover(SceneSignature sig) {
    final c = _cover.add(sig);
    if (c != null) onCovered?.call(c);
  }

  final SceneWatcher watcher;
  final Duration interval;

  /// Reactions asked per day at most (saves the free AI quota).
  final int dailyLimit;

  /// No movement, voice or touch for this long: the eyes rest (camera
  /// closed) until the user comes back (touch, voice, "MIMO").
  final Duration restAfterNobody;

  final EyeCamera _camera;
  final DateTime Function() _clock;
  bool _wanted = false;
  bool _open = false;
  bool _opening = false;
  bool _grabbing = false;
  bool _reacting = false;
  Timer? _timer;
  SceneSignature? _prev;
  Uint8List? _last;
  DateTime? _lastAt;
  int _today = 0;
  String _day = '';

  /// Camera open and looking.
  bool get active => _open;

  /// The camera could not be opened (busy, no camera).
  bool failed = false;

  /// The latest frame if it is fresh (for questions like "chno hada?").
  Uint8List? latestFrame({Duration maxAge = const Duration(seconds: 4)}) {
    final at = _lastAt;
    if (at == null || _clock().difference(at) > maxAge) return null;
    return _last;
  }

  /// The user spoke: their words come first.
  void userSpoke() {
    watcher.userSpoke();
    noteSomeone();
  }

  bool _face = false;
  bool _foreground = true;
  bool _hot = false;
  bool _nobodyRest = false;
  DateTime? _lastSomeone;

  /// Resting: hot phone / battery saver, or nobody around for a long time.
  bool get resting => _hot || _nobodyRest;

  bool get _shouldLook => _face && _foreground && !resting;

  /// The face screen is visible and the eyes may open (setting on,
  /// permission granted, not asleep, camera not used elsewhere).
  void setFaceWants(bool on) {
    _face = on;
    if (on) _lastSomeone ??= _clock();
    unawaited(setWanted(_shouldLook));
  }

  /// The app went to the background / came back.
  void setForeground(bool on) {
    _foreground = on;
    unawaited(setWanted(_shouldLook));
  }

  /// Hot phone (battery ≥ 42 °C) or battery saver: rest the camera.
  void setHot(bool hot) {
    if (_hot == hot) return;
    _hot = hot;
    unawaited(setWanted(_shouldLook));
    notifyListeners();
  }

  /// Someone is here (movement seen, voice, touch, "MIMO"): wakes resting
  /// eyes.
  void noteSomeone() {
    _lastSomeone = _clock();
    if (_nobodyRest) {
      _nobodyRest = false;
      unawaited(setWanted(_shouldLook));
      notifyListeners();
    }
  }

  /// The camera became available again (e.g. the live screen closed).
  void retry() {
    if (_wanted && !_open && !_opening && !_inspecting) unawaited(_start());
  }

  /// Turns the eyes on/off.
  Future<void> setWanted(bool on) async {
    if (on == _wanted) return;
    _wanted = on;
    if (on) {
      await _start();
    } else {
      await _stop();
    }
  }

  Future<void> _start() async {
    if (_open || _opening) return;
    _opening = true;
    bool ok;
    try {
      ok = await _camera.open(onLost: _onLost);
    } catch (_) {
      ok = false;
    }
    _opening = false;
    if (!_wanted) {
      if (ok) await _camera.close();
      return;
    }
    failed = !ok;
    _open = ok;
    if (ok) {
      _prev = null;
      watcher.reset();
      _timer = Timer.periodic(interval, (_) => unawaited(tick()));
    }
    notifyListeners();
  }

  /// The camera was taken away (toggle off, background, live screen).
  void _onLost() {
    _timer?.cancel();
    _timer = null;
    _open = false;
    _prev = null;
    _last = null;
    _lastAt = null;
    // Still wanted (face visible): try again when the camera is free.
    _wanted = false;
    notifyListeners();
  }

  /// A picture from the back camera (looking at the room / an object the
  /// user points the phone at), then back to the front eyes. Null when the
  /// camera is off or busy.
  Future<Uint8List?> inspect({CameraLens lens = CameraLens.back}) async {
    if (_inspecting) return null;
    _inspecting = true;
    final wasWanted = _wanted;
    _timer?.cancel();
    _timer = null;
    _open = false;
    notifyListeners();
    try {
      final jpeg = await _camera.snapshot(lens);
      if (jpeg != null) {
        _last = jpeg;
        _lastAt = _clock();
        onJpeg?.call(jpeg, lens);
      }
      return jpeg;
    } finally {
      _inspecting = false;
      if (wasWanted && _wanted) {
        await _start();
      }
    }
  }

  bool _inspecting = false;

  Future<void> _stop() async {
    _timer?.cancel();
    _timer = null;
    final was = _open;
    _open = false;
    _prev = null;
    _last = null;
    _lastAt = null;
    if (was) await _camera.close();
    notifyListeners();
  }

  /// One look (public for tests).
  @visibleForTesting
  Future<void> tick() async {
    if (!_open || _grabbing) return;
    _grabbing = true;
    try {
      final jpeg = await _camera.grab();
      if (jpeg == null || !_open) return;
      _last = jpeg;
      _lastAt = _clock();
      onJpeg?.call(jpeg, CameraLens.front);
      for (final l in List.of(frameListeners)) {
        l(jpeg);
      }
      final sig = await sceneSignature(jpeg);
      if (sig == null) return;
      checkCover(sig);
      final prev = _prev;
      final isBusy = busy();
      if (prev != null) {
        final g = motionGaze(prev, sig);
        if (g != null) {
          onGaze(g);
          _lastSomeone = _clock();
        }
      }
      final seen = _lastSomeone;
      if (seen != null && _clock().difference(seen) >= restAfterNobody) {
        _nobodyRest = true;
        unawaited(setWanted(false));
        notifyListeners();
        return;
      }
      final look = watcher.onFrame(sig, robotBusy: isBusy || _reacting);
      _prev = sig;
      if (look && _underLimit()) {
        _reacting = true;
        unawaited(
          onReact(jpeg).catchError((_) {}).whenComplete(() {
            _reacting = false;
          }),
        );
      }
    } catch (_) {
      // A missed frame is fine; the next tick tries again.
    } finally {
      _grabbing = false;
    }
  }

  bool _underLimit() {
    final now = _clock();
    final day = '${now.year}-${now.month}-${now.day}';
    if (day != _day) {
      _day = day;
      _today = 0;
    }
    if (_today >= dailyLimit) return false;
    _today++;
    return true;
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_open) unawaited(_camera.close());
    _open = false;
    super.dispose();
  }
}
