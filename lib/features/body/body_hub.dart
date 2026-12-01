import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/action_log.dart';
import '../../core/robot_body.dart';
import '../personality/emotion.dart';

/// Merges one sense stream of every attached body into a single broadcast
/// stream. It only listens to the bodies while someone listens to it (the
/// phone's accelerometer stays off otherwise).
class _Merge<T> {
  _Merge(this._bodies, this._pick, {this.exclusive = false}) {
    _ctrl = StreamController<T>.broadcast(onListen: _start, onCancel: _stop);
  }

  final List<RobotBody> Function() _bodies;
  final Stream<T> Function(RobotBody b) _pick;

  /// Only the first body that has the sense (IMU: one source of shake).
  final bool exclusive;
  late final StreamController<T> _ctrl;
  final List<StreamSubscription<T>> _subs = [];

  Stream<T> get stream => _ctrl.stream;

  void _start() {
    _stop();
    var bodies = _bodies();
    if (exclusive && bodies.isNotEmpty) {
      // Prefer a real robot's IMU over the phone's.
      bodies = [
        bodies.lastWhere(
          (b) => b.has(Capability.imu),
          orElse: () => bodies.first,
        ),
      ];
    }
    for (final b in bodies) {
      _subs.add(_pick(b).listen(_ctrl.add, onError: (_) {}));
    }
  }

  void _stop() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
  }

  /// The set of bodies changed.
  void refresh() {
    if (_ctrl.hasListener) _start();
  }

  Future<void> close() async {
    _stop();
    await _ctrl.close();
  }
}

/// The body the brain talks to. It fans every actuator call out to all the
/// attached bodies (the phone, plus a robot over BLE / Wi-Fi when one is
/// connected), merges their senses, logs every action, and guards motion:
/// motors only move when the owner enabled motion ([motionAllowed]) and the
/// body says it can.
class BodyHub extends RobotBody with ChangeNotifier {
  BodyHub({ActionLog? log, bool Function()? motionAllowed})
    : _log = log,
      _motionAllowed = motionAllowed ?? (() => false) {
    _merges.addAll([
      _framesM,
      _micM,
      _imuM,
      _touchM,
      _batteryM,
      _distanceM,
      _bumpM,
      _cliffM,
      _presenceM,
    ]);
  }

  final ActionLog? _log;
  final bool Function() _motionAllowed;
  final List<RobotBody> _bodies = [];
  final List<_Merge<Object>> _merges = [];

  late final _framesM = _Merge<CameraFrame>(() => _bodies, (b) => b.frames);
  late final _micM = _Merge<MicLevel>(() => _bodies, (b) => b.micLevel);
  late final _imuM = _Merge<ImuSample>(
    () => _bodies,
    (b) => b.imu,
    exclusive: true,
  );
  late final _touchM = _Merge<TouchSense>(() => _bodies, (b) => b.touch);
  late final _batteryM = _Merge<BatterySense>(() => _bodies, (b) => b.battery);
  late final _distanceM = _Merge<DistanceSense>(
    () => _bodies,
    (b) => b.distance,
  );
  late final _bumpM = _Merge<BumpSense>(() => _bodies, (b) => b.bump);
  late final _cliffM = _Merge<CliffSense>(() => _bodies, (b) => b.cliff);
  late final _presenceM = _Merge<PresenceSense>(
    () => _bodies,
    (b) => b.presence,
  );

  /// Last emotion / mood sent to the bodies (BodySync uses it).
  Emotion? lastEmotion;
  String? lastMood;

  @override
  String get id => 'hub';
  @override
  String get label => 'MIMO';

  List<RobotBody> get bodies => List.unmodifiable(_bodies);

  /// The owner allowed motion (and Calm mode is off) right now.
  bool get motionAllowed => _motionAllowed();

  @override
  Set<Capability> get capabilities => {
    for (final b in _bodies) ...b.capabilities,
  };

  bool _disposed = false;

  void attach(RobotBody b) {
    if (_disposed) return;
    _bodies.removeWhere((x) => x.id == b.id);
    _bodies.add(b);
    _log?.add('body', 'attach', '${b.label} ${b.capabilities.length} caps');
    for (final m in _merges) {
      m.refresh();
    }
    notifyListeners();
  }

  void detach(String id) {
    if (_disposed) return;
    final had = _bodies.length;
    _bodies.removeWhere((x) => x.id == id);
    if (_bodies.length == had) return;
    _log?.add('body', 'detach', id);
    for (final m in _merges) {
      m.refresh();
    }
    notifyListeners();
  }

  @override
  Stream<CameraFrame> get frames => _framesM.stream;
  @override
  Stream<MicLevel> get micLevel => _micM.stream;
  @override
  Stream<ImuSample> get imu => _imuM.stream;
  @override
  Stream<TouchSense> get touch => _touchM.stream;
  @override
  Stream<BatterySense> get battery => _batteryM.stream;
  @override
  Stream<DistanceSense> get distance => _distanceM.stream;
  @override
  Stream<BumpSense> get bump => _bumpM.stream;
  @override
  Stream<CliffSense> get cliff => _cliffM.stream;
  @override
  Stream<PresenceSense> get presence => _presenceM.stream;

  Future<bool> _all(
    String action,
    String detail,
    Future<bool> Function(RobotBody b) f, {
    bool log = true,
  }) async {
    var any = false;
    for (final b in List.of(_bodies)) {
      try {
        if (await f(b)) any = true;
      } catch (e) {
        _log?.add('body', '$action failed', '${b.id}: $e');
      }
    }
    if (log) _log?.add('body', action, detail);
    return any;
  }

  @override
  Future<bool> showFace(Emotion emotion, {double intensity = 0.6, Gaze? gaze}) {
    lastEmotion = emotion;
    return _all(
      'showFace',
      '${emotion.name} ${intensity.toStringAsFixed(2)}',
      (b) => b.showFace(emotion, intensity: intensity, gaze: gaze),
    );
  }

  /// Glances are frequent: not logged.
  @override
  Future<bool> look(
    Gaze gaze, {
    Duration hold = const Duration(milliseconds: 1500),
  }) => _all('look', '$gaze', (b) => b.look(gaze, hold: hold), log: false);

  @override
  Future<bool> playAct(String act) =>
      _all('playAct', act, (b) => b.playAct(act));

  @override
  Future<bool> setMood(String state, Map<String, num> eyes) {
    lastMood = state;
    return _all('setMood', state, (b) => b.setMood(state, eyes));
  }

  @override
  Future<bool> speak(Utterance u) =>
      _all('speak', '${u.text.length} chars', (b) => b.speak(u));

  @override
  Future<bool> playSound(String id) =>
      _all('playSound', id, (b) => b.playSound(id));

  @override
  Future<bool> move(
    double speed,
    double turn, {
    Duration duration = const Duration(milliseconds: 500),
  }) async {
    if (!_motionAllowed()) {
      _log?.add('body', 'move refused', 'motion is off');
      return false;
    }
    return _all(
      'move',
      'speed ${speed.toStringAsFixed(2)} turn ${turn.toStringAsFixed(2)}',
      (b) => b.has(Capability.motors)
          ? b.move(speed, turn, duration: duration)
          : Future.value(false),
    );
  }

  /// Always allowed (safety).
  @override
  Future<bool> stopMotion() => _all(
    'stopMotion',
    '',
    (b) => b.has(Capability.motors) ? b.stopMotion() : Future.value(false),
  );

  @override
  Future<bool> headTo(double pan, double tilt) => _all(
    'headTo',
    'pan ${pan.toStringAsFixed(2)} tilt ${tilt.toStringAsFixed(2)}',
    (b) => b.headTo(pan, tilt),
    log: false,
  );

  @override
  Future<bool> setLed(int rgb) =>
      _all('setLed', rgb.toRadixString(16), (b) => b.setLed(rgb));

  @override
  Future<bool> vibrate(Duration d) =>
      _all('vibrate', '${d.inMilliseconds} ms', (b) => b.vibrate(d));

  @override
  Future<bool> faceText(String text) =>
      _all('faceText', text, (b) => b.faceText(text));

  /// Ends the merged senses. The bodies themselves belong to whoever
  /// attached them (the phone body provider, the robot link).
  @override
  Future<void> close() async {
    for (final m in _merges) {
      await m.close();
    }
    _bodies.clear();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(close());
    super.dispose();
  }
}
