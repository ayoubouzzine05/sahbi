import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sahbi/features/friends/robot_meet.dart';

class _Phone {
  _Phone({String name = 'MIMO', this.free = true}) {
    meet = RobotMeet(
      say: (l) async {
        said.add(l.darijaLatin);
        await Future<void>.delayed(const Duration(milliseconds: 5));
      },
      startConversation: ({required listenNow}) {
        convo = true;
        if (listenNow) listens++;
      },
      endConversation: () {
        final was = convo;
        convo = false;
        if (was) meet.conversationEnded();
      },
      cancelListening: () async => cancels++,
      canStart: () => free,
      myName: () => name,
      onFinished: (n) => finished.add(n),
      clock: () => now,
      random: math.Random(1),
      listenFirstMin: const Duration(milliseconds: 20),
      listenFirstMax: const Duration(milliseconds: 40),
      maxHeard: 3,
    );
  }
  late final RobotMeet meet;
  DateTime now = DateTime(2026, 12, 15, 10);
  bool free;
  bool convo = false;
  int listens = 0;
  int cancels = 0;
  final said = <String>[];
  final finished = <int>[];
}

Future<void> _ms(int n) => Future<void>.delayed(Duration(milliseconds: n));

void main() {
  test('seen: listens first, then says the opener and listens again', () async {
    final p = _Phone(name: 'Zizou');
    p.meet.sawRobot();
    expect(p.meet.active, isTrue);
    expect(p.meet.how, 'seen');
    expect(p.convo, isTrue);
    expect(p.listens, 1, reason: 'mic open first');
    expect(p.said, isEmpty);
    await _ms(80);
    expect(p.cancels, 1);
    expect(p.said.single, contains('Zizou'));
    expect(RobotMeet.isRobotIntro(p.said.single), isTrue);
    expect(p.convo, isTrue);
    expect(p.listens, 2, reason: 'listening for the answer');
    expect(p.meet.active, isTrue, reason: 'pausing the mic is not the end');
    expect(p.meet.appState(), contains('ANOTHER little robot'));
  });

  test(
    'seen, but the other one speaks first: no opener, the AI answers',
    () async {
      final p = _Phone();
      p.meet.sawRobot();
      expect(
        p.meet.onHeard('MIMO! salam a sa7bi, ana Zizou, robot b7alek'),
        isFalse,
      );
      await _ms(80);
      expect(p.said, isEmpty);
      expect(p.meet.heard, 1);
    },
  );

  test('after enough lines MIMO says goodbye and stops', () async {
    final p = _Phone();
    await p.meet.askedToTalk();
    expect(p.said, hasLength(1));
    expect(p.meet.onHeard('salam'), isFalse);
    expect(p.meet.onHeard('ana mzyan'), isFalse);
    expect(p.meet.onHeard('w nta?'), isFalse);
    expect(p.meet.onHeard('hhh'), isTrue, reason: 'the goodbye, not the AI');
    await _ms(30);
    expect(p.meet.active, isFalse);
    expect(p.said.last, contains('Bslama'));
    expect(p.convo, isFalse);
    expect(p.finished, [4]);
    expect(p.meet.appState(), isNull);
  });

  test('the other robot introducing itself starts a chat (responder)', () {
    final p = _Phone();
    expect(p.meet.onHeard('chno smitek?'), isFalse);
    expect(p.meet.active, isFalse);
    expect(p.meet.onHeard('واش نتا تاني روبو؟ أنا ميمو'), isFalse);
    expect(p.meet.active, isTrue);
    expect(p.meet.how, 'heard');
    expect(p.convo, isTrue);
    expect(p.said, isEmpty, reason: 'the AI answers it');
  });

  test('busy or switched off: nothing starts', () async {
    final p = _Phone(free: false);
    p.meet.sawRobot();
    expect(p.meet.active, isFalse);
    expect(p.meet.onHeard('ana robot b7alek'), isFalse);
    expect(p.meet.active, isFalse);
  });

  test('silence ends the chat; the camera waits before the next one', () async {
    final p = _Phone();
    p.meet.sawRobot();
    await _ms(80);
    p.meet.conversationEnded(); // nobody answered
    await _ms(5);
    expect(p.meet.active, isFalse);
    p.meet.sawRobot();
    expect(p.meet.active, isFalse, reason: 'cooldown');
    p.now = p.now.add(const Duration(minutes: 11));
    p.meet.sawRobot();
    expect(p.meet.active, isTrue);
  });

  test('two phones face to face: one opens, the other answers', () async {
    final a = _Phone(name: 'Mimo');
    final b = _Phone(name: 'Zizou');
    a.meet.sawRobot();
    b.meet.sawRobot();
    await _ms(80);
    // Both may have spoken (same random seed); what one says, the other
    // hears and keeps counting; neither stops.
    for (final l in a.said) {
      b.meet.onHeard(l);
    }
    for (final l in b.said) {
      a.meet.onHeard(l);
    }
    expect(a.meet.active && b.meet.active, isTrue);
  });

  test('every opener is recognised as a robot introduction', () {
    for (var i = 0; i < 6; i++) {
      final l = RobotMeet.opener('Zizou', i);
      expect(
        RobotMeet.isRobotIntro(l.darijaLatin),
        isTrue,
        reason: l.darijaLatin,
      );
      expect(RobotMeet.isRobotIntro(l.darijaAr), isTrue, reason: l.darijaAr);
    }
    for (final t in [
      'ana robot',
      'انا روبو بحالك',
      'nta mimo?',
      'واش نتا روبوت',
    ]) {
      expect(RobotMeet.isRobotIntro(t), isTrue, reason: t);
    }
    for (final t in [
      'nta zwin',
      'ana Ayoub',
      'chno howa robot',
      'bghit robot',
    ]) {
      expect(RobotMeet.isRobotIntro(t), isFalse, reason: t);
    }
  });
}
