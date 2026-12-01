import 'dart:async';

import 'package:flutter/services.dart';

import '../../core/robot_body.dart';
import '../face/face_act.dart';
import '../personality/companion_controller.dart';
import '../personality/emotion.dart';
import '../personality/emotion_detector.dart';

/// The phone as MIMO's first body: the screen is the face, the speaker the
/// mouth, the front camera the eyes, the accelerometer its sense of balance.
///
/// The face is drawn from the companion's state, so face actuators update
/// that state. High-rate senses (IMU) only run while someone listens.
class PhoneBody extends RobotBody {
  PhoneBody({
    required this.companion,
    this.speakText,
    this.imuSource,
    this.readBattery,
    this.batteryEvery = const Duration(minutes: 1),
    this.haptic,
  });

  final CompanionController companion;

  /// The phone's voice pipeline (cloud voice → device voice).
  final Future<bool> Function(String text, String language)? speakText;

  /// Accelerometer samples (sensors_plus on a phone).
  final Stream<ImuSample> Function()? imuSource;
  final Future<BatterySense> Function()? readBattery;
  final Duration batteryEvery;
  final Future<void> Function(Duration d)? haptic;

  @override
  String get id => 'phone';
  @override
  String get label => 'Phone';

  @override
  Set<Capability> get capabilities => {
    Capability.face,
    Capability.touch,
    Capability.microphone,
    Capability.camera,
    if (speakText != null) Capability.speaker,
    if (imuSource != null) Capability.imu,
    if (readBattery != null) Capability.battery,
    Capability.vibration,
  };

  final _frames = StreamController<CameraFrame>.broadcast();
  final _mic = StreamController<MicLevel>.broadcast();
  final _touch = StreamController<TouchSense>.broadcast();

  @override
  Stream<CameraFrame> get frames => _frames.stream;
  @override
  Stream<MicLevel> get micLevel => _mic.stream;
  @override
  Stream<TouchSense> get touch => _touch.stream;

  @override
  Stream<ImuSample> get imu => imuSource?.call() ?? const Stream.empty();

  @override
  Stream<BatterySense> get battery async* {
    final read = readBattery;
    if (read == null) return;
    while (true) {
      yield await read();
      await Future<void>.delayed(batteryEvery);
    }
  }

  /// The robot's eyes took a picture (front camera on the face screen).
  void emitFrame(Uint8List jpeg, {String lens = 'front'}) {
    if (_frames.hasListener) _frames.add(CameraFrame(jpeg, lens: lens));
  }

  /// Microphone level while listening (0..1).
  void emitMic(double level) {
    if (_mic.hasListener) _mic.add(MicLevel(level));
  }

  /// The face was tapped / stroked (the face already reacted).
  void emitTouch(TouchKind kind) {
    if (!_touch.isClosed) {
      _touch.add(TouchSense(kind, handledByFace: true));
    }
  }

  @override
  Future<bool> showFace(
    Emotion emotion, {
    double intensity = 0.6,
    Gaze? gaze,
  }) async {
    // The face already shows the brain's emotion (mirrors call this).
    if (companion.emotion != emotion) {
      companion.show(DetectedEmotion(emotion, intensity, source: 'body'));
    }
    if (gaze != null) await look(gaze);
    return true;
  }

  @override
  Future<bool> look(
    Gaze gaze, {
    Duration hold = const Duration(milliseconds: 1500),
  }) async {
    final g = gaze.clamp();
    companion.gazeAt(Offset(g.x, g.y), hold: hold);
    return true;
  }

  @override
  Future<bool> playAct(String act) async {
    final a = FaceActInfo.fromWire(act);
    if (a == null) return false;
    companion.play(a);
    return true;
  }

  /// The face reads the mood's eye style from the companion directly.
  @override
  Future<bool> setMood(String state, Map<String, num> eyes) async => true;

  @override
  Future<bool> speak(Utterance u) async {
    final say = speakText;
    // Ready-made PCM is for robot speakers; the phone speaks text.
    if (say == null || u.text.trim().isEmpty) return false;
    return say(u.text, u.language);
  }

  @override
  Future<bool> vibrate(Duration d) async {
    final h = haptic;
    if (h != null) {
      await h(d);
    } else {
      await (d.inMilliseconds >= 60
          ? HapticFeedback.heavyImpact()
          : HapticFeedback.selectionClick());
    }
    return true;
  }

  @override
  Future<void> close() async {
    await _frames.close();
    await _mic.close();
    await _touch.close();
  }
}
