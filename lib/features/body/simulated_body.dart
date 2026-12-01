import 'dart:async';

import '../../core/robot_body.dart';
import '../personality/emotion.dart';

/// One actuator call recorded by [SimulatedBody].
class BodyCall {
  const BodyCall(this.name, [this.args = const {}]);
  final String name;
  final Map<String, Object?> args;
  @override
  String toString() => args.isEmpty ? name : '$name $args';
}

/// An in-memory robot for tests, the replay harness and the Debug screen:
/// every actuator call is recorded, its state can be inspected, and senses
/// are injected by hand. Pass [capabilities] to simulate a smaller body.
class SimulatedBody extends RobotBody {
  SimulatedBody({
    this.id = 'sim-body',
    this.label = 'Simulated body',
    Set<Capability>? capabilities,
  }) : capabilities = capabilities ?? Capability.values.toSet();

  @override
  final String id;
  @override
  final String label;
  @override
  final Set<Capability> capabilities;

  final List<BodyCall> calls = [];

  // Inspectable state.
  Emotion emotion = Emotion.neutral;
  Gaze gaze = Gaze.ahead;
  String mood = 'idle';
  double pan = 0, tilt = 0;
  int? led;
  double speed = 0, turn = 0;
  String? lastAct;
  String? lastSpoken;
  String? text;

  final _frames = StreamController<CameraFrame>.broadcast();
  final _mic = StreamController<MicLevel>.broadcast();
  final _imu = StreamController<ImuSample>.broadcast();
  final _touch = StreamController<TouchSense>.broadcast();
  final _battery = StreamController<BatterySense>.broadcast();
  final _distance = StreamController<DistanceSense>.broadcast();
  final _bump = StreamController<BumpSense>.broadcast();
  final _cliff = StreamController<CliffSense>.broadcast();
  final _presence = StreamController<PresenceSense>.broadcast();

  @override
  Stream<CameraFrame> get frames => _frames.stream;
  @override
  Stream<MicLevel> get micLevel => _mic.stream;
  @override
  Stream<ImuSample> get imu => _imu.stream;
  @override
  Stream<TouchSense> get touch => _touch.stream;
  @override
  Stream<BatterySense> get battery => _battery.stream;
  @override
  Stream<DistanceSense> get distance => _distance.stream;
  @override
  Stream<BumpSense> get bump => _bump.stream;
  @override
  Stream<CliffSense> get cliff => _cliff.stream;
  @override
  Stream<PresenceSense> get presence => _presence.stream;

  /// Feeds a sense as if the hardware produced it.
  void inject(Sense s) {
    switch (s) {
      case CameraFrame():
        _frames.add(s);
      case MicLevel():
        _mic.add(s);
      case ImuSample():
        _imu.add(s);
      case TouchSense():
        _touch.add(s);
      case BatterySense():
        _battery.add(s);
      case DistanceSense():
        _distance.add(s);
      case BumpSense():
        _bump.add(s);
      case CliffSense():
        _cliff.add(s);
      case PresenceSense():
        _presence.add(s);
    }
  }

  bool _can(Capability c, String name, [Map<String, Object?> args = const {}]) {
    if (!has(c)) return false;
    calls.add(BodyCall(name, args));
    return true;
  }

  /// Names of the recorded calls, in order.
  List<String> get callNames => [for (final c in calls) c.name];

  @override
  Future<bool> showFace(
    Emotion emotion, {
    double intensity = 0.6,
    Gaze? gaze,
  }) async {
    if (!_can(Capability.face, 'showFace', {
      'emotion': emotion.name,
      'intensity': intensity,
    })) {
      return false;
    }
    this.emotion = emotion;
    if (gaze != null) this.gaze = gaze;
    return true;
  }

  @override
  Future<bool> look(
    Gaze gaze, {
    Duration hold = const Duration(milliseconds: 1500),
  }) async {
    if (!_can(Capability.face, 'look', {'x': gaze.x, 'y': gaze.y})) {
      return false;
    }
    this.gaze = gaze;
    return true;
  }

  @override
  Future<bool> playAct(String act) async {
    if (!_can(Capability.face, 'playAct', {'act': act})) return false;
    lastAct = act;
    return true;
  }

  @override
  Future<bool> setMood(String state, Map<String, num> eyes) async {
    if (!_can(Capability.face, 'setMood', {'state': state, ...eyes})) {
      return false;
    }
    mood = state;
    return true;
  }

  @override
  Future<bool> speak(Utterance u) async {
    if (!_can(Capability.speaker, 'speak', {'text': u.text})) return false;
    lastSpoken = u.text;
    return true;
  }

  @override
  Future<bool> playSound(String id) async =>
      _can(Capability.speaker, 'playSound', {'id': id});

  @override
  Future<bool> move(
    double speed,
    double turn, {
    Duration duration = const Duration(milliseconds: 500),
  }) async {
    if (!_can(Capability.motors, 'move', {
      'speed': speed,
      'turn': turn,
      'ms': duration.inMilliseconds,
    })) {
      return false;
    }
    this.speed = speed;
    this.turn = turn;
    return true;
  }

  @override
  Future<bool> stopMotion() async {
    if (!_can(Capability.motors, 'stopMotion')) return false;
    speed = 0;
    turn = 0;
    return true;
  }

  @override
  Future<bool> headTo(double pan, double tilt) async {
    if (!has(Capability.head)) return super.headTo(pan, tilt);
    calls.add(BodyCall('headTo', {'pan': pan, 'tilt': tilt}));
    this.pan = pan;
    this.tilt = tilt;
    return true;
  }

  @override
  Future<bool> setLed(int rgb) async {
    if (!_can(Capability.led, 'setLed', {'rgb': rgb})) return false;
    led = rgb;
    return true;
  }

  @override
  Future<bool> vibrate(Duration d) async =>
      _can(Capability.vibration, 'vibrate', {'ms': d.inMilliseconds});

  @override
  Future<bool> faceText(String text) async {
    if (!_can(Capability.face, 'faceText', {'text': text})) return false;
    this.text = text;
    return true;
  }

  @override
  Future<void> close() async {
    for (final c in [
      _frames,
      _mic,
      _imu,
      _touch,
      _battery,
      _distance,
      _bump,
      _cliff,
      _presence,
    ]) {
      await c.close();
    }
  }
}
