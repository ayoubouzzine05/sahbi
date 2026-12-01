import 'dart:async';

import '../../core/robot_body.dart';
import '../personality/emotion.dart';
import '../robot_link/protocol.dart';
import '../robot_link/robot_transport.dart';

/// A physical robot reached over BLE or Wi-Fi (any [RobotTransport]),
/// speaking the MIMO robot protocol (docs/robot-protocol.md).
///
/// Capabilities come from the robot's hello. Motion is clamped to the
/// protocol limits here AND must be enforced by the firmware (watchdog,
/// speed limit, cliff / bump reflexes).
class LinkBody extends RobotBody {
  LinkBody(this.transport);
  final RobotTransport transport;

  @override
  String get id => 'link:${transport.id}';
  @override
  String get label => transport.info?.deviceId ?? transport.label;

  static const _aliases = {
    'audio': Capability.speaker,
    'speaker': Capability.speaker,
    'motor': Capability.motors,
    'motors': Capability.motors,
    'mic': Capability.microphone,
  };

  @override
  Set<Capability> get capabilities {
    final caps = transport.info?.capabilities ?? const {'face'};
    final out = <Capability>{};
    for (final c in caps) {
      final a = _aliases[c];
      if (a != null) {
        out.add(a);
        continue;
      }
      for (final v in Capability.values) {
        if (v.name == c) out.add(v);
      }
    }
    return out;
  }

  bool get _up => transport.connection == RobotConnection.connected;

  Stream<RobotMessage> _ev(String type) =>
      transport.events.where((m) => m.type == type);

  static double _d(Object? v) => v is num ? v.toDouble() : 0;

  @override
  Stream<TouchSense> get touch => _ev('sensor.touch').map(
    (m) => TouchSense(switch (m.payload['kind']) {
      'stroke' => TouchKind.stroke,
      'hold' || 'long' => TouchKind.hold,
      _ => TouchKind.tap,
    }, zone: '${m.payload['zone'] ?? 'head'}'),
  );

  @override
  Stream<ImuSample> get imu => _ev('sensor.imu').map(
    (m) => ImuSample(
      _d(m.payload['ax']),
      _d(m.payload['ay']),
      _d(m.payload['az']),
    ),
  );

  @override
  Stream<BatterySense> get battery => transport.events
      .where(
        (m) =>
            m.type == 'sensor.battery' ||
            (m.type == 'telemetry' && m.payload['battery'] is num),
      )
      .map(
        (m) => BatterySense(
          level: _d(m.payload['level'] ?? m.payload['battery']),
          charging: m.payload['charging'] as bool?,
        ),
      );

  @override
  Stream<DistanceSense> get distance =>
      _ev('sensor.distance').map((m) => DistanceSense(_d(m.payload['m'])));

  @override
  Stream<BumpSense> get bump =>
      _ev('sensor.bump')
          .map((m) => BumpSense(side: '${m.payload['side'] ?? 'front'}'));

  @override
  Stream<CliffSense> get cliff =>
      _ev('sensor.cliff')
          .map((m) => CliffSense(side: '${m.payload['side'] ?? 'front'}'));

  @override
  Stream<PresenceSense> get presence =>
      _ev('sensor.presence')
          .map((m) => PresenceSense(m.payload['present'] == true));

  Future<bool> _send(String type, Map<String, dynamic> payload) async {
    if (!_up) return false;
    try {
      await transport.send(RobotMessage(type: type, payload: payload));
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> showFace(
    Emotion emotion, {
    double intensity = 0.6,
    Gaze? gaze,
  }) async {
    if (!has(Capability.face)) return false;
    final ok = await _send('face.set_emotion', {
      'emotion': emotion.name,
      'intensity': intensity.clamp(0.0, 1.0),
    });
    if (gaze != null) await look(gaze);
    return ok;
  }

  @override
  Future<bool> look(
    Gaze gaze, {
    Duration hold = const Duration(milliseconds: 1500),
  }) {
    final g = gaze.clamp();
    return _send('face.look', {'x': g.x, 'y': g.y});
  }

  @override
  Future<bool> playAct(String act) => _send('face.act', {'act': act});

  @override
  Future<bool> setMood(String state, Map<String, num> eyes) =>
      _send('behavior.state', {'state': state, ...eyes});

  @override
  Future<bool> playSound(String id) async =>
      has(Capability.speaker) && await _send('audio.sound', {'id': id});

  @override
  Future<bool> move(
    double speed,
    double turn, {
    Duration duration = const Duration(milliseconds: 500),
  }) async {
    if (!has(Capability.motors)) return false;
    const max = RobotProtocol.maxMotorSpeed;
    final l = ((speed - turn) * max).clamp(-max, max);
    final r = ((speed + turn) * max).clamp(-max, max);
    final ms = duration.inMilliseconds.clamp(
      1,
      RobotProtocol.maxMotorDurationMs,
    );
    return _send('motor.move', {'left': l, 'right': r, 'duration_ms': ms});
  }

  @override
  Future<bool> stopMotion() async =>
      has(Capability.motors) && await _send('motor.stop', const {});

  @override
  Future<bool> headTo(double pan, double tilt) async {
    if (!has(Capability.head)) return super.headTo(pan, tilt);
    return _send('head.move', {
      'pan': pan.clamp(-1.0, 1.0),
      'tilt': tilt.clamp(-1.0, 1.0),
    });
  }

  @override
  Future<bool> setLed(int rgb) async =>
      has(Capability.led) && await _send('led.set', {'rgb': rgb & 0xFFFFFF});

  @override
  Future<bool> faceText(String text) => _send('face.text', {
    'text': text.length > 64 ? text.substring(0, 64) : text,
  });
}
