import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sahbi/core/action_log.dart';
import 'package:sahbi/core/robot_body.dart';
import 'package:sahbi/features/behavior/behavior_models.dart';
import 'package:sahbi/features/body/body_hub.dart';
import 'package:sahbi/features/body/body_sync.dart';
import 'package:sahbi/features/body/link_body.dart';
import 'package:sahbi/features/body/phone_body.dart';
import 'package:sahbi/features/body/simulated_body.dart';
import 'package:sahbi/features/face/face_act.dart';
import 'package:sahbi/features/personality/companion_controller.dart';
import 'package:sahbi/features/personality/emotion.dart';
import 'package:sahbi/features/personality/emotion_detector.dart';
import 'package:sahbi/features/robot_link/protocol.dart';
import 'package:sahbi/features/robot_link/robot_link_controller.dart';
import 'package:sahbi/features/robot_link/robot_transport.dart';
import 'package:sahbi/features/robot_link/simulated_robot_transport.dart';

Matcher throwsProtocol(int code) =>
    throwsA(isA<ProtocolException>().having((e) => e.code, 'code', code));

/// Lets the simulated device (microtasks over fake BLE frames) answer.
Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  group('protocol: body commands are validated before sending', () {
    Uint8List enc(String type, Map<String, dynamic> p) =>
        RobotCodec.encode(RobotMessage(type: type, payload: p));

    test('valid new commands encode', () {
      enc('face.act', {'act': 'love'});
      enc('face.text', {'text': 'salam'});
      enc('behavior.state', {'state': 'bored', 'lid': 0.4});
      enc('head.move', {'pan': 0.5, 'tilt': -1});
      enc('led.set', {'rgb': 0x2ED3C6});
      enc('audio.sound', {'id': 'chirp'});
      enc('sensor.distance', {'m': 0.3});
      enc('sensor.bump', {'side': 'front'});
      enc('sensor.cliff', {});
    });

    test('out of range or missing fields are refused (bad payload)', () {
      expect(() => enc('face.text', {'text': 'x' * 65}), throwsProtocol(3));
      expect(
        () => enc('head.move', {'pan': 1.5, 'tilt': 0}),
        throwsProtocol(3),
      );
      expect(() => enc('head.move', {'pan': 0}), throwsProtocol(3));
      expect(() => enc('led.set', {'rgb': 0x1000000}), throwsProtocol(3));
      expect(() => enc('led.set', {'rgb': -1}), throwsProtocol(3));
      expect(() => enc('face.act', {}), throwsProtocol(3));
      expect(() => enc('sensor.distance', {}), throwsProtocol(3));
    });

    test('motor limits still apply (safety)', () {
      expect(
        () => enc('motor.move', {'left': 0.9, 'right': 0, 'duration_ms': 100}),
        throwsProtocol(RobotError.safetyLimit),
      );
      expect(
        () => enc('motor.move', {'left': 0.1, 'right': 0, 'duration_ms': 5000}),
        throwsProtocol(RobotError.safetyLimit),
      );
    });
  });

  group('LinkBody over SimulatedRobotTransport (real BLE frames, MTU 23)', () {
    late SimulatedRobotTransport sim;
    late LinkBody body;
    setUp(() async {
      sim = SimulatedRobotTransport();
      await sim.connect();
      body = LinkBody(sim);
    });
    tearDown(() => sim.disconnect());

    test('capabilities come from the hello, with aliases', () {
      expect(body.id, 'link:sim');
      expect(body.label, 'SIM-0001');
      expect(
        body.capabilities,
        containsAll([
          Capability.face,
          Capability.speaker, // "audio"
          Capability.motors, // "motor"
          Capability.head,
          Capability.led,
          Capability.distance,
          Capability.bump,
          Capability.cliff,
        ]),
      );
    });

    test('actuators reach the device', () async {
      expect(await body.showFace(Emotion.happy, intensity: 0.9), isTrue);
      expect(await body.headTo(0.4, -0.2), isTrue);
      expect(await body.setLed(0x2ED3C6), isTrue);
      expect(await body.playAct('love'), isTrue);
      expect(await body.setMood('bored', {'lid': 0.45}), isTrue);
      expect(await body.faceText('x' * 100), isTrue); // cut to 64, not refused
      await settle();
      expect(sim.faceEmotion, 'happy');
      expect(sim.headPan, closeTo(0.4, 1e-9));
      expect(sim.headTilt, closeTo(-0.2, 1e-9));
      expect(sim.led, 0x2ED3C6);
      expect(sim.lastAct, 'love');
      expect(sim.mood, 'bored');
      expect(sim.log, contains('face.text'));
    });

    test('motion is clamped to the protocol limit, never refused', () async {
      expect(
        await body.move(1, 0, duration: const Duration(seconds: 9)),
        isTrue,
      );
      await settle();
      expect(sim.motorRunning, isTrue);
      expect(await body.stopMotion(), isTrue);
      await settle();
      expect(sim.motorRunning, isFalse);
    });

    test('the robot watchdog stops the motors within 500 ms', () async {
      await body.move(0.5, 0, duration: const Duration(seconds: 2));
      await settle();
      expect(sim.motorRunning, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(sim.motorRunning, isFalse);
    });

    test('device telemetry becomes senses', () async {
      final got = <Sense>[];
      final subs = [
        body.distance.listen(got.add),
        body.bump.listen(got.add),
        body.touch.listen(got.add),
        body.imu.listen(got.add),
        body.presence.listen(got.add),
      ];
      sim
        ..simulateDistance(0.25)
        ..simulateBump(side: 'left')
        ..simulateTouch()
        ..simulateImu(0, 9.8, 0)
        ..simulatePresence(true);
      await settle();
      expect((got.whereType<DistanceSense>().single).meters, 0.25);
      expect((got.whereType<BumpSense>().single).side, 'left');
      expect((got.whereType<TouchSense>().single).zone, 'head');
      expect((got.whereType<ImuSample>().single).y, 9.8);
      expect((got.whereType<PresenceSense>().single).present, isTrue);
      for (final s in subs) {
        await s.cancel();
      }
    });

    test('after a disconnect it says no instead of throwing', () async {
      await sim.disconnect();
      expect(await body.showFace(Emotion.sad), isFalse);
      expect(await body.move(0.2, 0), isFalse);
    });
  });

  group('PhoneBody', () {
    test('face actuators drive the companion; touch is a sense', () async {
      final c = CompanionController();
      final spoken = <String>[];
      final phone = PhoneBody(
        companion: c,
        speakText: (t, lang) async {
          spoken.add('$lang:$t');
          return true;
        },
        haptic: (_) async {},
      );
      expect(phone.has(Capability.speaker), isTrue);
      expect(phone.has(Capability.motors), isFalse);

      await phone.showFace(Emotion.surprised, intensity: 0.8);
      expect(c.emotion, Emotion.surprised);

      expect(await phone.playAct('eat'), isTrue);
      expect(c.act, FaceAct.eat);
      expect(await phone.playAct('no-such-act'), isFalse);

      await phone.look(const Gaze(2, -0.5));
      expect(c.lookAt!.dx, 1);
      expect(c.lookAt!.dy, -0.5);

      expect(
        await phone.speak(const Utterance(text: 'salam', language: 'ar-MA')),
        isTrue,
      );
      expect(spoken, ['ar-MA:salam']);
      expect(await phone.vibrate(const Duration(milliseconds: 80)), isTrue);
      // No head: the eyes turn instead.
      expect(await phone.headTo(-0.3, 0), isTrue);
      expect(c.lookAt!.dx, closeTo(-0.3, 1e-9));

      final touches = <TouchSense>[];
      final sub = phone.touch.listen(touches.add);
      phone.emitTouch(TouchKind.stroke);
      await settle();
      expect(touches.single.handledByFace, isTrue);
      await sub.cancel();
      await phone.close();
      c.dispose();
    });
  });

  group('BodySync + RobotLinkController (brain ↔ robot)', () {
    late CompanionController c;
    late BodyHub hub;
    late BodySync sync;
    late SimulatedBody phone;
    setUp(() {
      c = CompanionController();
      hub = BodyHub(log: ActionLog());
      phone = SimulatedBody(id: 'phone', capabilities: {Capability.face});
      hub.attach(phone);
      c.body = hub;
      sync = BodySync(companion: c, hub: hub)..start();
    });
    tearDown(() {
      sync.stop();
      c.dispose();
      hub.dispose();
    });

    test('brain emotions reach every body', () async {
      c.show(const DetectedEmotion(Emotion.happy, 0.8, source: 'test'));
      await settle();
      expect(phone.emotion, Emotion.happy);
    });

    test('a robot that connects joins the hub, gets the current face, and '
        'leaves on disconnect', () async {
      c.show(const DetectedEmotion(Emotion.curious, 0.7, source: 'test'));
      await settle();
      final link = RobotLinkController(companion: c, hub: hub);
      final sim = SimulatedRobotTransport();
      await link.use(sim);
      await link.connect();
      await settle();
      expect(link.connection, RobotConnection.connected);
      expect(hub.bodies.map((b) => b.id), contains('link:sim'));
      expect(sim.faceEmotion, 'curious'); // brought up to date

      c.show(const DetectedEmotion(Emotion.sad, 0.6, source: 'test'));
      await settle();
      expect(sim.faceEmotion, 'sad');

      await link.disconnect();
      expect(hub.bodies.map((b) => b.id), isNot(contains('link:sim')));
      link.dispose();
    });

    test('a dropped link detaches the robot body on its own', () async {
      final link = RobotLinkController(companion: c, hub: hub);
      final sim = SimulatedRobotTransport();
      await link.use(sim);
      await link.connect();
      await settle();
      expect(hub.bodies, hasLength(2));
      await sim.disconnect(); // e.g. out of BLE range
      await settle();
      expect(hub.bodies.map((b) => b.id), ['phone']);
      link.dispose();
    });

    test(
      'a touch on the robot cheers the brain up (playful everywhere)',
      () async {
        final link = RobotLinkController(companion: c, hub: hub);
        final sim = SimulatedRobotTransport();
        await link.use(sim);
        await link.connect();
        await settle();
        sim.simulateTouch();
        await settle();
        expect(c.mood.name, 'playful');
        expect(sim.mood, 'playful');
        await link.disconnect();
        link.dispose();
      },
    );

    test('behaviour glances turn a robot head, not just eyes', () async {
      final robot = SimulatedBody(id: 'robot');
      hub.attach(robot);
      c.behave(BehaviorEvent.wake);
      await settle();
      expect(robot.callNames, contains('headTo'));
      expect(robot.mood, 'listening');
    });

    test('phone face touches are not counted twice', () async {
      final calls = <String>[];
      c.onMood = (s) => calls.add(s.name);
      final p = PhoneBody(companion: c);
      hub.attach(p);
      p.emitTouch(TouchKind.tap);
      await settle();
      expect(calls, isEmpty);
      hub.detach(p.id);
      await p.close();
    });
  });
}
