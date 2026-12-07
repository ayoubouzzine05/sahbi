import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sahbi/features/behavior/behavior_models.dart';
import 'package:sahbi/features/behavior/initiative_scheduler.dart';
import 'package:sahbi/features/behavior/life_engine.dart';
import 'package:sahbi/features/behavior/mimo_behavior_engine.dart';
import 'package:sahbi/features/behavior/novelty.dart';
import 'package:sahbi/features/personality/companion_controller.dart';
import 'package:sahbi/features/personality/idle_behavior.dart';
import 'package:sahbi/features/personality/personality_responses.dart';
import 'package:sahbi/features/personality/pose.dart';
import 'package:sahbi/features/personality/sense_play.dart';
import 'package:sahbi/features/vision/robot_eyes.dart';
import 'package:sahbi/features/voice/hum.dart';

void main() {
  group('life engine', () {
    test('energy drains awake, refills napping; alone empties fun/social', () {
      var now = DateTime(2026, 11, 16, 15);
      final l = LifeEngine(
        clock: () => now,
        energy: 0.5,
        fun: 0.6,
        social: 0.6,
      );
      now = now.add(const Duration(hours: 2));
      l.tick(asleep: false, alone: true);
      expect(l.energy, closeTo(0.3, 0.01));
      expect(l.fun, closeTo(0.0, 0.01));
      expect(l.social, closeTo(0.16, 0.01));
      now = now.add(const Duration(minutes: 15));
      l.tick(asleep: true, alone: true);
      expect(l.energy, closeTo(0.7, 0.01));
    });

    test('naps when tired and alone, 12–25 min, not twice in 40 min', () {
      var now = DateTime(2026, 11, 16, 15);
      final l = LifeEngine(
        clock: () => now,
        random: math.Random(1),
        energy: 0.2,
      );
      expect(
        l.napNow(idleFor: const Duration(seconds: 30), night: false),
        isNull,
        reason: 'the user is still around',
      );
      expect(
        l.napNow(idleFor: const Duration(minutes: 3), night: true),
        isNull,
        reason: 'night sleep is the idle engine\'s job',
      );
      final d = l.napNow(idleFor: const Duration(minutes: 3), night: false)!;
      expect(d.inMinutes, inInclusiveRange(12, 25));
      expect(l.napping, isTrue);
      now = now.add(d);
      l.tick(asleep: true, alone: true);
      expect(l.napping, isFalse);
      l.energy = 0.1;
      now = now.add(const Duration(minutes: 10));
      expect(
        l.napNow(idleFor: const Duration(minutes: 3), night: false),
        isNull,
      );
      now = now.add(const Duration(minutes: 31));
      expect(
        l.napNow(idleFor: const Duration(minutes: 3), night: false),
        isNotNull,
      );
    });

    test('bored + awake → wants to play, at most every 25 min', () {
      var now = DateTime(2026, 11, 16, 15);
      final l = LifeEngine(clock: () => now, fun: 0.2, energy: 0.8);
      expect(l.wantsToPlay, isTrue);
      l.askedToPlay();
      expect(l.wantsToPlay, isFalse);
      now = now.add(const Duration(minutes: 26));
      expect(l.wantsToPlay, isTrue);
      l.played();
      expect(l.wantsToPlay, isFalse);
    });

    test('affection follows strokes and insults; mood words', () {
      final l = LifeEngine(affection: 0.5);
      l.petted();
      l.sweetWord();
      expect(l.affection, closeTo(0.75, 0.001));
      l
        ..insulted()
        ..insulted()
        ..insulted()
        ..shaken();
      expect(l.affection, lessThan(0.3));
      expect(l.mood, 'hurt');
    });

    test('saves and restores; hours closed are lived', () {
      var now = DateTime(2026, 11, 16, 23);
      final a = LifeEngine(clock: () => now, energy: 0.3, social: 0.5);
      final json = a.toJson();
      now = now.add(const Duration(hours: 8));
      final b = LifeEngine(clock: () => now)..restore(json);
      expect(b.energy, greaterThan(0.9), reason: 'slept overnight');
      expect(b.social, lessThan(0.5));
      LifeEngine().restore('not json'); // never throws
    });

    test('missed you: back after hours while lonely', () {
      var now = DateTime(2026, 11, 16, 9);
      final l = LifeEngine(clock: () => now, social: 0.2);
      l.userSpoke();
      l.social = 0.2;
      now = now.add(const Duration(hours: 4));
      expect(l.missedYou(), isTrue);
      l.userSpoke();
      expect(l.missedYou(), isFalse);
    });
  });

  test('behaviour engine asks to play when the life engine is bored', () {
    var now = DateTime(2026, 11, 16, 15);
    final e = MimoBehaviorEngine(
      scheduler: InitiativeScheduler(isQuiet: (_) => false, clock: () => now),
      clock: () => now,
      random: math.Random(3),
      initiativeChance: 1,
    )..life = LifeEngine(clock: () => now, fun: 0.1, energy: 0.9, social: 0.2);
    now = now.add(const Duration(minutes: 3));
    final cmds = e.tick();
    expect(
      cmds.whereType<TakeInitiative>().single.kind,
      InitiativeKind.askPlay,
    );
  });

  test('idle: a nap ends by itself and restarts the ignored clock', () {
    var now = DateTime(2026, 11, 16, 15);
    final idle = IdleBehavior(clock: () => now);
    idle.napFor(const Duration(minutes: 15));
    expect(idle.tick(), IdleAction.fallAsleep);
    expect(idle.napping, isTrue);
    now = now.add(const Duration(minutes: 16));
    expect(idle.tick(), IdleAction.wakeUp);
    expect(idle.napEnded, isTrue);
    expect(idle.asleep, isFalse);
    expect(idle.idleFor, Duration.zero);
  });

  group('novelty', () {
    test('never repeats within half the pool; persisted', () {
      final b = NoveltyBook(random: math.Random(7));
      final pool = List.generate(6, (i) => 'p$i');
      final seen = <String>[];
      for (var i = 0; i < 60; i++) {
        seen.add(b.pick('x', pool, (s) => s));
      }
      for (var i = 3; i < seen.length; i++) {
        expect(
          seen.sublist(i - 3, i),
          isNot(contains(seen[i])),
          reason: 'pick $i repeated one of the last 3',
        );
      }
      final c = NoveltyBook()..restore(b.toJson());
      expect(c.last('x', 3), b.last('x', 3));
    });

    test('offline lines do not repeat back to back', () {
      final r = PersonalityResponses(random: math.Random(2));
      final pool = [
        for (var i = 0; i < 4; i++)
          Line(darijaAr: '$i', darijaLatin: '$i', msa: '', fr: '', en: ''),
      ];
      String? prev;
      for (var i = 0; i < 40; i++) {
        final l = r.pick(pool).darijaAr;
        expect(l, isNot(prev));
        prev = l;
      }
    });

    test('weekly tricks: 4 at install, +1 a week, newest announced once', () {
      var now = DateTime(2026, 11, 16);
      final t = WeeklyTricks(installedAt: now, clock: () => now);
      expect(t.unlocked.length, 4);
      expect(t.toAnnounce, isNull);
      now = now.add(const Duration(days: 15));
      expect(t.week, 2);
      expect(t.unlocked.length, 6);
      final n = t.toAnnounce!;
      expect(n.id, WeeklyTricks.all[5].id);
      t.announced = n.id;
      expect(t.toAnnounce, isNull);
      now = now.add(const Duration(days: 400));
      expect(t.unlocked.length, WeeklyTricks.all.length);
      expect(
        {for (final x in WeeklyTricks.all) x.id}.length,
        WeeklyTricks.all.length,
        reason: 'unique ids',
      );
    });

    test('play offer answers', () {
      expect(PlayLines.answer('wakha'), isTrue);
      expect(PlayLines.answer('ايه يالاه'), isTrue);
      expect(PlayLines.answer('la mabghitch'), isFalse);
      expect(PlayLines.answer('chno sminek'), isNull);
    });
  });

  group('pose detector', () {
    List<PoseEvent> feed(
      PoseDetector d,
      (double, double, double) s,
      Duration from,
      Duration len, {
      int stepMs = 20,
    }) {
      final out = <PoseEvent>[];
      for (var t = 0; t < len.inMilliseconds; t += stepMs) {
        out.addAll(d.add(s.$1, s.$2, s.$3, from + Duration(milliseconds: t)));
      }
      return out;
    }

    test('face down → mute, face up → unmute', () {
      final d = PoseDetector();
      var ev = feed(d, (0, 0, 9.8), Duration.zero, const Duration(seconds: 1));
      expect(ev, isEmpty);
      ev = feed(
        d,
        (0, 0, -9.8),
        const Duration(seconds: 1),
        const Duration(seconds: 2),
      );
      expect(ev, [PoseEvent.faceDown]);
      ev = feed(
        d,
        (0, 0, 9.8),
        const Duration(seconds: 3),
        const Duration(seconds: 1),
      );
      expect(ev, [PoseEvent.faceUp]);
    });

    test('picked up after resting; not while it keeps moving', () {
      final d = PoseDetector();
      feed(d, (0, 0, 9.8), Duration.zero, const Duration(seconds: 5));
      final ev = <PoseEvent>[];
      // A lift: a few strong jolts.
      for (var i = 0; i < 6; i++) {
        final t = Duration(milliseconds: 5000 + i * 40);
        ev.addAll(d.add(i.isEven ? 4 : -3, 3, 14, t));
      }
      expect(ev, contains(PoseEvent.pickedUp));
      // Jolting again right away: cooldown, and it was not resting.
      final again = <PoseEvent>[];
      for (var i = 0; i < 6; i++) {
        final t = Duration(milliseconds: 6000 + i * 40);
        again.addAll(d.add(i.isEven ? 4 : -3, 3, 14, t));
      }
      expect(again, isNot(contains(PoseEvent.pickedUp)));
    });

    test('tilt right / left / level', () {
      final d = PoseDetector();
      feed(d, (0, 9.8, 0), Duration.zero, const Duration(seconds: 1));
      var ev = feed(
        d,
        (-9, 3, 0),
        const Duration(seconds: 1),
        const Duration(seconds: 2),
      );
      expect(ev, [PoseEvent.tiltRight]);
      ev = feed(
        d,
        (0, 9.8, 0),
        const Duration(seconds: 3),
        const Duration(seconds: 1),
      );
      expect(ev, [PoseEvent.level]);
      ev = feed(
        d,
        (9, 3, 0),
        const Duration(seconds: 4),
        const Duration(seconds: 2),
      );
      expect(ev, [PoseEvent.tiltLeft]);
    });
  });

  group('sense play', () {
    late CompanionController companion;
    late List<String> said;
    late List<HumKind> hums;
    late List<bool> mutes;
    late bool calm;
    late SensePlay sp;

    setUp(() {
      companion = CompanionController(random: math.Random(1));
      said = [];
      hums = [];
      mutes = [];
      calm = false;
      sp = SensePlay(
        companion: companion,
        say: (l) async => said.add(l.darijaAr),
        hum: hums.add,
        calm: () => calm,
        quiet: () => false,
        canTalk: () => true,
        applyMute: mutes.add,
        random: math.Random(1),
      );
    });
    tearDown(() {
      sp.dispose();
      companion.dispose();
    });

    test('Calm mode hums instead of talking', () async {
      calm = true;
      await sp.react(PoseLines.dark, HumKind.sad);
      expect(said, isEmpty);
      expect(hums, [HumKind.sad]);
      calm = false;
      await sp.react(PoseLines.dark, HumKind.sad);
      expect(said.single, PoseLines.dark.darijaAr);
    });

    test('face down mutes everything until face up', () async {
      sp.onPose(PoseEvent.faceDown);
      expect(sp.muted, isTrue);
      expect(mutes, [true]);
      await sp.react(PoseLines.dark, HumKind.sad);
      sp.onPose(PoseEvent.pickedUp);
      expect(said, isEmpty);
      expect(hums, isEmpty, reason: 'muted = not even a hum');
      sp.onPose(PoseEvent.faceUp);
      expect(sp.muted, isFalse);
      expect(mutes, [true, false]);
      expect(hums, [HumKind.curious]);
    });

    test('palm on the face: stop now (mute + unmute), a soft hum', () {
      sp.onPalm();
      expect(mutes, [true, false]);
      expect(sp.muted, isFalse);
      expect(hums, [HumKind.content]);
    });

    testWidgets('peekaboo: covered then uncovered quickly', (t) async {
      sp.onCovered(true);
      await t.pump(const Duration(seconds: 2));
      sp.onCovered(false);
      await t.pump();
      expect(
        said.single,
        isIn([for (final l in PoseLines.peekaboo) l.darijaAr]),
      );
      await t.pump(const Duration(seconds: 30)); // face timers end
    });

    testWidgets('peekaboo talks even in Calm mode (no beep)', (t) async {
      calm = true;
      sp.onCovered(true);
      await t.pump(const Duration(seconds: 2));
      sp.onCovered(false);
      await t.pump();
      expect(said, hasLength(1));
      expect(hums, isEmpty);
      await t.pump(const Duration(seconds: 30));
    });
  });

  group('voiced hums', () {
    test('MIMO says a short phrase in its voice; phrases alternate', () async {
      final said = <String>[];
      final h = HumPlayer(
        speak: (t) async {
          said.add(t);
          return true;
        },
      );
      await h.play(HumKind.happy);
      await h.play(HumKind.happy);
      await h.play(HumKind.happy);
      expect(h.lastWasVoice, isTrue);
      expect(said, [
        ...humVoiceLines[HumKind.happy]!,
        humVoiceLines[HumKind.happy]![0],
      ]);
    });

    test('busy (talking / listening): no sound at all', () async {
      final said = <String>[];
      final h = HumPlayer(
        speak: (t) async {
          said.add(t);
          return true;
        },
        busy: () => true,
      );
      await h.play(HumKind.content);
      expect(said, isEmpty);
      expect(h.last, isNull);
    });

    test('every sound has a voiced phrase', () {
      for (final k in HumKind.values) {
        expect(humVoiceLines[k], isNotEmpty, reason: k.name);
      }
    });
  });

  test('eyes: cover = dark right after light; a dark room never counts', () {
    final covered = <bool>[];
    void run(List<int> means) {
      final d = CoverDetector();
      for (final m in means) {
        final c = d.add(Uint8List(192)..fillRange(0, 192, m));
        if (c != null) covered.add(c);
      }
    }

    run([120, 118, 5, 6, 90]);
    expect(covered, [true, false]);
    covered.clear();
    run([8, 6, 5, 7]);
    expect(covered, isEmpty);
  });

  test('hums are short valid WAVs', () {
    for (final k in HumKind.values) {
      final w = HumSynth.wav(k);
      expect(String.fromCharCodes(w.sublist(0, 4)), 'RIFF');
      final seconds = (w.length - 44) / (HumSynth.rate * 2);
      expect(seconds, inInclusiveRange(0.15, 1.2), reason: k.name);
    }
  });
}
