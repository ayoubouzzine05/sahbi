import 'dart:typed_data';

import '../features/personality/emotion.dart';

/// What a body can do or sense. The brain checks these and degrades
/// gracefully (no head → the eyes turn; no motors → nothing moves).
enum Capability {
  face,
  speaker,
  microphone,
  camera,
  imu,
  touch,
  battery,
  distance,
  bump,
  cliff,
  presence,
  motors,
  head,
  led,
  vibration,
}

/// Where the eyes (or the head) look: x right +, y down +, both -1..1.
class Gaze {
  const Gaze(this.x, this.y);
  final double x;
  final double y;
  static const ahead = Gaze(0, 0);

  Gaze clamp() => Gaze(x.clamp(-1.0, 1.0), y.clamp(-1.0, 1.0));

  @override
  bool operator ==(Object other) =>
      other is Gaze && other.x == x && other.y == y;
  @override
  int get hashCode => Object.hash(x, y);
  @override
  String toString() => 'Gaze(${x.toStringAsFixed(2)}, ${y.toStringAsFixed(2)})';
}

/// Something to say: text (spoken by the body's voice) and/or ready audio.
class Utterance {
  const Utterance({
    required this.text,
    this.language = 'ar-MA',
    this.pcm,
    this.sampleRate = 24000,
  });
  final String text;
  final String language;

  /// Ready-made 16-bit mono PCM (robot speakers); the phone speaks [text].
  final Uint8List? pcm;
  final int sampleRate;
}

// ---------------------------------------------------------------------------
// Senses

sealed class Sense {
  Sense({DateTime? at}) : at = at ?? DateTime.now();
  final DateTime at;
}

class CameraFrame extends Sense {
  CameraFrame(this.jpeg, {this.lens = 'front', super.at});
  final Uint8List jpeg;

  /// front | back
  final String lens;
}

class MicLevel extends Sense {
  MicLevel(this.level, {super.at});

  /// 0..1
  final double level;
}

class ImuSample extends Sense {
  ImuSample(this.x, this.y, this.z, {super.at});

  /// Accelerometer, m/s², gravity included.
  final double x, y, z;
}

enum TouchKind { tap, stroke, hold }

class TouchSense extends Sense {
  TouchSense(
    this.kind, {
    this.zone = 'face',
    this.handledByFace = false,
    super.at,
  });
  final TouchKind kind;

  /// face | head | back | …
  final String zone;

  /// The phone's face gestures already reacted (poke, pet): the brain only
  /// observes it.
  final bool handledByFace;
}

class BatterySense extends Sense {
  BatterySense({this.level, this.charging, this.temperatureC, super.at});

  /// 0..1 (null = unknown).
  final double? level;
  final bool? charging;
  final double? temperatureC;
}

class DistanceSense extends Sense {
  DistanceSense(this.meters, {super.at});
  final double meters;
}

class BumpSense extends Sense {
  BumpSense({this.side = 'front', super.at});
  final String side;
}

class CliffSense extends Sense {
  CliffSense({this.side = 'front', super.at});
  final String side;
}

class PresenceSense extends Sense {
  PresenceSense(this.present, {super.at});
  final bool present;
}

// ---------------------------------------------------------------------------

/// One body of the robot: the phone today, a BLE / Wi-Fi robot later.
///
/// The brain (behaviour engine, personality, initiatives, perception) talks
/// only to a [RobotBody] — usually the `BodyHub`, which fans actuator calls
/// out to every attached body and merges their senses.
///
/// Actuators return `true` when the body did it (maybe degraded, e.g. the
/// phone turns its eyes for [headTo]) and `false` when it can't.
abstract class RobotBody {
  String get id;
  String get label;
  Set<Capability> get capabilities;
  bool has(Capability c) => capabilities.contains(c);

  // Senses (empty streams for what the body doesn't have).
  Stream<CameraFrame> get frames => const Stream.empty();
  Stream<MicLevel> get micLevel => const Stream.empty();
  Stream<ImuSample> get imu => const Stream.empty();
  Stream<TouchSense> get touch => const Stream.empty();
  Stream<BatterySense> get battery => const Stream.empty();
  Stream<DistanceSense> get distance => const Stream.empty();
  Stream<BumpSense> get bump => const Stream.empty();
  Stream<CliffSense> get cliff => const Stream.empty();
  Stream<PresenceSense> get presence => const Stream.empty();

  // Actuators.

  /// Shows an emotion (and optionally where the eyes look).
  Future<bool> showFace(Emotion emotion, {double intensity = 0.6, Gaze? gaze});

  /// Moves the eyes only.
  Future<bool> look(
    Gaze gaze, {
    Duration hold = const Duration(milliseconds: 1500),
  });

  /// Plays a short face scene (eat, yawn, sparkle…; see `FaceAct`).
  Future<bool> playAct(String act);

  /// The autonomous mood changed (idle, curious, bored…) with its eye style.
  Future<bool> setMood(String state, Map<String, num> eyes) async => false;

  Future<bool> speak(Utterance u) async => false;
  Future<bool> playSound(String id) async => false;

  /// Drive: [speed] and [turn] in -1..1. Bodies without motors return false.
  Future<bool> move(
    double speed,
    double turn, {
    Duration duration = const Duration(milliseconds: 500),
  }) async => false;

  Future<bool> stopMotion() async => false;

  /// Head pan / tilt in -1..1. Without a head, the eyes turn instead.
  Future<bool> headTo(double pan, double tilt) =>
      look(Gaze(pan, -tilt).clamp(), hold: const Duration(seconds: 2));

  Future<bool> setLed(int rgb) async => false;
  Future<bool> vibrate(Duration d) async => false;

  /// Short text on the robot's display (ignored by the phone).
  Future<bool> faceText(String text) async => false;

  Future<void> close() async {}
}
