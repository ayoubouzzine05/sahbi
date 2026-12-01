import 'package:flutter_test/flutter_test.dart';
import 'package:sahbi/core/action_log.dart';
import 'package:sahbi/core/robot_body.dart';
import 'package:sahbi/features/behavior/behavior_models.dart';
import 'package:sahbi/features/body/body_hub.dart';
import 'package:sahbi/features/body/body_sync.dart';
import 'package:sahbi/features/body/simulated_body.dart';
import 'package:sahbi/features/personality/companion_controller.dart';
import 'package:sahbi/features/personality/emotion.dart';
import 'package:sahbi/features/personality/emotion_detector.dart';

/// Replay harness: runs a recorded / hand-written session against the real
/// brain (CompanionController + behaviour engine) wired to a [SimulatedBody]
/// through the [BodyHub], and returns what the body did.
///
/// Script: one event per line, `<ms> <event> [arg]`, `#` comments:
///   0     behave wake
///   300   emotion happy
///   800   touch head
///   1200  presence on
///   2000  distance 0.3
///   2500  bump left
/// Events: `behave <BehaviorEvent>`, `emotion <Emotion>`, `touch [zone]`,
/// `presence on|off`, `distance <m>`, `bump [side]`, `cliff [side]`,
/// `act <FaceAct wire>`.
class ReplayResult {
  ReplayResult(this.body, this.log, this.moods);
  final SimulatedBody body;
  final ActionLog log;

  /// Moods MIMO went through, in order.
  final List<String> moods;
  List<String> get calls => body.callNames;
}

Future<ReplayResult> replay(
  WidgetTester t,
  String script, {
  Set<Capability>? capabilities,
  bool motionAllowed = false,
}) async {
  // Parse first: a bad script fails before anything starts.
  final steps = <(int, String, String?)>[];
  for (final raw in script.split('\n')) {
    final line = raw.split('#').first.trim();
    if (line.isEmpty) continue;
    final p = line.split(RegExp(r'\s+'));
    const known = {
      'behave', 'emotion', 'act', 'touch', 'presence', 'distance', 'bump', //
      'cliff',
    };
    if (p.length < 2 || !known.contains(p[1])) {
      throw ArgumentError('replay: bad line "$line"');
    }
    steps.add((int.parse(p[0]), p[1], p.length > 2 ? p[2] : null));
  }

  final log = ActionLog();
  final hub = BodyHub(log: log, motionAllowed: () => motionAllowed);
  final body = SimulatedBody(id: 'robot', capabilities: capabilities);
  final c = CompanionController();
  final moods = <String>[];
  c.onMood = (s) => moods.add(s.name);
  hub.attach(body);
  c.body = hub;
  final sync = BodySync(companion: c, hub: hub)..start();

  var clock = 0;
  for (final (at, ev, arg) in steps) {
    if (at > clock) {
      await t.pump(Duration(milliseconds: at - clock));
      clock = at;
    }
    switch (ev) {
      case 'behave':
        c.behave(BehaviorEvent.values.byName(arg!));
      case 'emotion':
        c.show(
          DetectedEmotion(Emotion.values.byName(arg!), 0.8, source: 'replay'),
        );
      case 'act':
        await hub.playAct(arg!);
      case 'touch':
        body.inject(TouchSense(TouchKind.tap, zone: arg ?? 'head'));
      case 'presence':
        body.inject(PresenceSense(arg != 'off'));
      case 'distance':
        body.inject(DistanceSense(double.parse(arg!)));
      case 'bump':
        body.inject(BumpSense(side: arg ?? 'front'));
      case 'cliff':
        body.inject(CliffSense(side: arg ?? 'front'));
    }
    await t.pump();
  }
  await t.pump(const Duration(milliseconds: 10));

  sync.stop();
  c.dispose();
  hub.dispose();
  await body.close();
  // Let pending revert / look timers fire before the test ends.
  await t.pump(const Duration(seconds: 30));
  return ReplayResult(body, log, moods);
}
