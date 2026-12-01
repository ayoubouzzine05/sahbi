import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sahbi/core/action_log.dart';
import 'package:sahbi/core/latency_tracer.dart';
import 'package:sahbi/core/robot_body.dart';
import 'package:sahbi/features/body/body_hub.dart';
import 'package:sahbi/features/body/simulated_body.dart';
import 'package:sahbi/features/personality/emotion.dart';
import 'package:sahbi/features/settings/app_settings.dart';

/// A body whose actuators throw (a robot that dropped mid-call).
class _BrokenBody extends SimulatedBody {
  _BrokenBody() : super(id: 'broken', label: 'Broken');
  @override
  Future<bool> showFace(Emotion e, {double intensity = 0.6, Gaze? gaze}) =>
      Future.error(StateError('link lost'));
}

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  group('SimulatedBody', () {
    test('records actuator calls and keeps inspectable state', () async {
      final b = SimulatedBody();
      expect(await b.showFace(Emotion.happy, intensity: 0.8), isTrue);
      expect(await b.playAct('love'), isTrue);
      expect(await b.setLed(0x00FFAA), isTrue);
      expect(b.emotion, Emotion.happy);
      expect(b.lastAct, 'love');
      expect(b.led, 0x00FFAA);
      expect(b.callNames, ['showFace', 'playAct', 'setLed']);
      await b.close();
    });

    test('a smaller body refuses what it cannot do', () async {
      final b = SimulatedBody(capabilities: {Capability.face});
      expect(await b.move(0.5, 0), isFalse);
      expect(await b.setLed(1), isFalse);
      expect(await b.speak(const Utterance(text: 'salam')), isFalse);
      expect(b.calls, isEmpty);
      await b.close();
    });

    test('no head: headTo degrades to turning the eyes', () async {
      final b = SimulatedBody(capabilities: {Capability.face});
      expect(await b.headTo(0.6, 0.2), isTrue);
      expect(b.callNames, ['look']);
      expect(b.gaze, const Gaze(0.6, -0.2));
      await b.close();
    });

    test('injected senses come out of the matching stream', () async {
      final b = SimulatedBody();
      final got = <Sense>[];
      final subs = [
        b.touch.listen(got.add),
        b.distance.listen(got.add),
        b.cliff.listen(got.add),
      ];
      b.inject(TouchSense(TouchKind.stroke, zone: 'head'));
      b.inject(DistanceSense(0.4));
      b.inject(CliffSense());
      await _flush();
      expect(got.map((s) => s.runtimeType), [
        TouchSense,
        DistanceSense,
        CliffSense,
      ]);
      for (final s in subs) {
        await s.cancel();
      }
      await b.close();
    });
  });

  group('BodyHub', () {
    test('fans actuator calls out to every body and logs them', () async {
      final log = ActionLog();
      final hub = BodyHub(log: log);
      final phone = SimulatedBody(id: 'phone', capabilities: {Capability.face});
      final robot = SimulatedBody(id: 'robot');
      hub
        ..attach(phone)
        ..attach(robot);
      expect(await hub.showFace(Emotion.curious), isTrue);
      expect(phone.emotion, Emotion.curious);
      expect(robot.emotion, Emotion.curious);
      expect(hub.lastEmotion, Emotion.curious);
      expect(hub.capabilities, containsAll(Capability.values));
      expect(
        log.items.map((e) => e.action),
        containsAll(['attach', 'showFace']),
      );
      hub.dispose();
    });

    test('a failing body does not stop the others', () async {
      final log = ActionLog();
      final hub = BodyHub(log: log)
        ..attach(_BrokenBody())
        ..attach(SimulatedBody(id: 'ok'));
      expect(await hub.showFace(Emotion.happy), isTrue);
      expect((hub.bodies.last as SimulatedBody).emotion, Emotion.happy);
      expect(log.items.any((e) => e.action == 'showFace failed'), isTrue);
      hub.dispose();
    });

    test('motion guard: motors only move when the owner allowed it', () async {
      var allowed = false;
      final log = ActionLog();
      final hub = BodyHub(log: log, motionAllowed: () => allowed);
      final robot = SimulatedBody(id: 'robot');
      hub.attach(robot);

      expect(await hub.move(0.5, 0), isFalse);
      expect(robot.callNames, isNot(contains('move')));
      expect(log.items.first.action, 'move refused');

      allowed = true;
      expect(hub.motionAllowed, isTrue);
      expect(await hub.move(0.5, 0.1), isTrue);
      expect(robot.callNames, contains('move'));

      // Stopping is always allowed.
      allowed = false;
      expect(await hub.stopMotion(), isTrue);
      expect(robot.callNames.last, 'stopMotion');
      hub.dispose();
    });

    test('bodies without motors are never asked to move', () async {
      final hub = BodyHub(motionAllowed: () => true);
      final phone = SimulatedBody(id: 'phone', capabilities: {Capability.face});
      hub.attach(phone);
      expect(await hub.move(1, 0), isFalse);
      expect(phone.calls, isEmpty);
      hub.dispose();
    });

    test('merges senses and follows attach / detach', () async {
      final hub = BodyHub();
      final a = SimulatedBody(id: 'a');
      final b = SimulatedBody(id: 'b');
      final got = <String>[];
      final sub = hub.touch.listen((t) => got.add(t.zone));
      hub.attach(a);
      a.inject(TouchSense(TouchKind.tap, zone: 'a'));
      await _flush();
      hub.attach(b);
      b.inject(TouchSense(TouchKind.tap, zone: 'b'));
      await _flush();
      hub.detach('a');
      a.inject(TouchSense(TouchKind.tap, zone: 'a-after'));
      b.inject(TouchSense(TouchKind.tap, zone: 'b2'));
      await _flush();
      expect(got, ['a', 'b', 'b2']);
      await sub.cancel();
      hub.dispose();
    });

    test('one IMU source only: the robot wins over the phone', () async {
      final hub = BodyHub();
      final phone = SimulatedBody(id: 'phone', capabilities: {Capability.imu});
      final robot = SimulatedBody(id: 'robot', capabilities: {Capability.imu});
      final got = <double>[];
      final sub = hub.imu.listen((s) => got.add(s.x));
      hub.attach(phone);
      phone.inject(ImuSample(1, 0, 0));
      await _flush();
      hub.attach(robot);
      phone.inject(ImuSample(2, 0, 0)); // ignored now
      robot.inject(ImuSample(3, 0, 0));
      await _flush();
      expect(got, [1, 3]);
      await sub.cancel();
      hub.dispose();
    });

    test('attach / detach after dispose are ignored (app shutdown)', () {
      final hub = BodyHub()..attach(SimulatedBody(id: 'phone'));
      hub.dispose();
      hub.detach('phone');
      hub.attach(SimulatedBody(id: 'late'));
    });

    test('re-attaching the same id replaces the body', () {
      final hub = BodyHub()
        ..attach(SimulatedBody(id: 'x'))
        ..attach(SimulatedBody(id: 'x', label: 'second'));
      expect(hub.bodies, hasLength(1));
      expect(hub.bodies.single.label, 'second');
      hub.dispose();
    });

    test('close ends its merged senses (bodies are owned elsewhere)', () async {
      final hub = BodyHub();
      final b = SimulatedBody();
      hub.attach(b);
      final done = Completer<void>();
      hub.touch.listen(null, onDone: done.complete);
      await hub.close();
      await done.future.timeout(const Duration(seconds: 1));
      expect(hub.bodies, isEmpty);
      // The body itself still works for its owner.
      expect(await b.showFace(Emotion.sad), isTrue);
      await b.close();
    });
  });

  group('ActionLog', () {
    test('keeps the last 50, newest first, with short details', () {
      final log = ActionLog();
      for (var i = 0; i < 60; i++) {
        log.add('brain', 'reply', 'n$i');
      }
      expect(log.items, hasLength(50));
      expect(log.items.first.detail, 'n59');
      expect(log.items.last.detail, 'n10');
      log.add('brain', 'long', 'x' * 200);
      expect(log.items.first.detail.length, lessThanOrEqualTo(81));
      expect(log.items.first.toJson()['source'], 'brain');
      log.clear();
      expect(log.items, isEmpty);
    });
  });

  group('LatencyTracer', () {
    late DateTime now;
    late LatencyTracer t;
    void at(int ms) =>
        now = DateTime(2026, 1, 1).add(Duration(milliseconds: ms));
    setUp(() {
      at(0);
      t = LatencyTracer(clock: () => now);
    });

    void turn(int start, int stt, int sent, int token, int audio) {
      at(start);
      t.mark(LatencyStage.speechEnd);
      at(start + stt);
      t.mark(LatencyStage.sttFinal);
      at(start + sent);
      t.mark(LatencyStage.requestSent);
      at(start + token);
      t.mark(LatencyStage.firstToken);
      at(start + audio);
      t.mark(LatencyStage.firstAudio);
    }

    test('measures each stage of a spoken turn', () {
      turn(0, 300, 320, 700, 1200);
      final c = t.current!;
      expect(c.msTo(LatencyStage.sttFinal), 300);
      expect(c.msTo(LatencyStage.firstToken), 700);
      expect(c.endToEndMs, 1200);
    });

    test('a new speech end starts a new turn; p50 / p95', () {
      for (var i = 0; i < 10; i++) {
        turn(i * 10000, 300, 320, 700, 1000 + i * 100);
      }
      expect(t.turns, hasLength(10));
      final s = t.stats(LatencyStage.firstAudio);
      expect(s.n, 10);
      expect(s.p50, inInclusiveRange(1400, 1500));
      expect(s.p95, 1900);
    });

    test("MIMO's own lines (a lone firstAudio) are not latency", () {
      turn(0, 300, 320, 700, 1200);
      at(30000);
      t.mark(LatencyStage.firstAudio);
      expect(t.turns, hasLength(2));
      expect(t.stats(LatencyStage.firstAudio).n, 1);
    });

    test('a turn left hanging for a minute is not continued', () {
      at(0);
      t.mark(LatencyStage.speechEnd);
      at(90000);
      t.mark(LatencyStage.firstAudio);
      expect(t.turns, hasLength(2));
      expect(t.turns.first.endToEndMs, isNull);
    });

    test('typed questions count from the request', () {
      at(0);
      t.mark(LatencyStage.requestSent);
      at(400);
      t.mark(LatencyStage.firstToken);
      at(900);
      t.mark(LatencyStage.firstAudio);
      expect(t.stats(LatencyStage.firstAudio).p50, 900);
    });
  });

  group('Calm mode / motion settings', () {
    test('defaults: not calm, motion off; both persist', () {
      const d = AppSettings();
      expect(d.calmMode, isFalse);
      expect(d.motionEnabled, isFalse);
      final back = AppSettings.fromJson(
        d.copyWith(calmMode: true, motionEnabled: true).toJson(),
      );
      expect(back.calmMode, isTrue);
      expect(back.motionEnabled, isTrue);
    });

    test('calm closes the eyes and stops proactive talk, keeps choices', () {
      const s = AppSettings(robotEyes: true, proactiveTalk: true);
      expect(s.eyesAutoOn, isTrue);
      expect(s.talksOnItsOwn, isTrue);
      final calm = s.copyWith(calmMode: true);
      expect(calm.eyesAutoOn, isFalse);
      expect(calm.talksOnItsOwn, isFalse);
      // Turning calm off restores the owner's own choices.
      expect(calm.copyWith(calmMode: false).eyesAutoOn, isTrue);
    });

    test('old settings files (no calm keys) load with safe defaults', () {
      final s = AppSettings.fromJson({'robotEyes': true});
      expect(s.calmMode, isFalse);
      expect(s.motionEnabled, isFalse);
    });
  });
}
