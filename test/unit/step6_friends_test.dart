import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sahbi/features/face/face_act.dart';
import 'package:sahbi/features/friends/friend_link.dart';
import 'package:sahbi/features/friends/friend_protocol.dart';
import 'package:sahbi/features/friends/friend_scripts.dart';
import 'package:sahbi/features/friends/friend_transport.dart';
import 'package:sahbi/features/personality/personality_responses.dart';

/// A pretend Wi-Fi: every packet goes (encoded + decoded) to the others.
class _Air {
  final List<_FakeTransport> all = [];
  int dropped = 0;
}

class _FakeTransport implements FriendTransport {
  _FakeTransport(this.air) {
    air.all.add(this);
  }
  final _Air air;
  final _ctrl = StreamController<FriendPacket>.broadcast();
  bool up = false;

  @override
  Stream<FriendPacket> get incoming => _ctrl.stream;

  @override
  String get info => 'fake';

  @override
  Future<bool> start() async => up = true;

  @override
  void send(FriendPacket p) {
    final bytes = p.encode();
    for (final t in air.all) {
      if (!t.up) continue;
      final d = FriendPacket.decode(bytes);
      if (d == null) {
        air.dropped++;
        continue;
      }
      // Broadcast also comes back to the sender (like real UDP).
      scheduleMicrotask(() => t._ctrl.add(d));
    }
  }

  @override
  Future<void> stop() async => up = false;
}

class _Robot {
  _Robot(
    _Air air,
    this.name,
    String id, {
    bool Function()? canChat,
    bool Function()? mayStart,
  }) {
    link = FriendLink(
      transport: _FakeTransport(air),
      myName: () => name,
      id: id,
      speak: (line, act) async {
        said.add(line.darijaLatin);
        if (act != null) acts.add(act);
        await Future<void>.delayed(const Duration(milliseconds: 5));
      },
      playAct: (a) => together.add(a),
      canChat: canChat ?? () => true,
      mayStart: mayStart ?? () => true,
      beaconEvery: const Duration(milliseconds: 40),
      peerTimeout: const Duration(milliseconds: 400),
      replyTimeout: const Duration(milliseconds: 300),
      greetAfter: Duration.zero,
      chatEvery: const Duration(hours: 1),
    );
  }
  final String name;
  late final FriendLink link;
  final said = <String>[];
  final acts = <FaceAct>[];
  final together = <FaceAct>[];
}

Future<void> _wait(bool Function() done, {int ms = 3000}) async {
  final end = DateTime.now().add(Duration(milliseconds: ms));
  while (!done() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  group('protocol', () {
    test('encode → decode keeps every field', () {
      const p = FriendPacket(
        id: '0a1b2c3d',
        name: 'Zizou',
        type: FriendType.say,
        conv: 'deadbeef',
        script: 2,
        step: 3,
        seed: 77,
        to: '11112222',
      );
      final d = FriendPacket.decode(p.encode())!;
      expect(d.id, p.id);
      expect(d.name, 'Zizou');
      expect(d.type, FriendType.say);
      expect(d.conv, 'deadbeef');
      expect(d.script, 2);
      expect(d.step, 3);
      expect(d.seed, 77);
      expect(d.to, '11112222');
    });

    test('a hi packet carries no conversation fields', () {
      const p = FriendPacket(id: '0a1b2c3d', name: 'M', type: FriendType.hi);
      final j = p.toJson();
      expect(j.keys.toSet(), {'mimo', 'id', 'n', 't'});
    });

    test('junk and foreign packets are rejected', () {
      expect(FriendPacket.decode([]), isNull);
      expect(FriendPacket.decode('hello'.codeUnits), isNull);
      expect(
        FriendPacket.decode('{"id":"0a1b2c3d","t":"hi"}'.codeUnits),
        isNull,
      );
      expect(
        FriendPacket.decode('{"mimo":1,"id":"XYZ","t":"hi","n":"a"}'.codeUnits),
        isNull,
      );
      expect(
        FriendPacket.decode(
          '{"mimo":1,"id":"0a1b2c3d","t":"hack","n":"a"}'.codeUnits,
        ),
        isNull,
      );
      expect(FriendPacket.decode(List.filled(600, 32)), isNull);
    });

    test('names are cleaned and kept short', () {
      expect(FriendPacket.cleanName('  <b>Mi\nmo</b> '), 'bMimo/b');
      expect(FriendPacket.cleanName(''), 'MIMO');
      expect(FriendPacket.cleanName('x' * 50).length, 20);
    });
  });

  group('scripts', () {
    test('ids are unique and every script has an answer turn', () {
      final ids = friendScripts.map((s) => s.id).toList();
      expect(ids.toSet().length, ids.length);
      expect(ids.first, 'greet');
      for (final s in friendScripts) {
        expect(s.turns.length, greaterThanOrEqualTo(2), reason: s.id);
        for (var seed = 0; seed < 12; seed++) {
          for (final t in s.turns) {
            final l = t.line('MIMO', 'Zizou', seed);
            expect(l.darijaAr.trim(), isNotEmpty);
            expect(l.darijaLatin.trim(), isNotEmpty);
          }
        }
      }
      expect(friendScriptIndex('riddle'), isNotNull);
      expect(friendScriptIndex('nope'), isNull);
    });
  });

  group('two MIMOs', () {
    test('they find each other and the leader says hello', () async {
      final air = _Air();
      final a = _Robot(air, 'Mimo', '00000001');
      final b = _Robot(air, 'Zizou', 'ffffff01');
      await a.link.start();
      await b.link.start();
      await _wait(() => a.link.friends.isNotEmpty && b.link.friends.isNotEmpty);
      expect(a.link.friends.single.name, 'Zizou');
      expect(b.link.friends.single.name, 'Mimo');
      expect(a.link.leader, isTrue);
      expect(b.link.leader, isFalse);

      final greet = friendScripts[friendScriptIndex('greet')!];
      await _wait(() => a.said.length + b.said.length >= greet.turns.length);
      await _wait(() => !a.link.talking && !b.link.talking);
      expect(a.said.length + b.said.length, greet.turns.length);
      // The initiator says the even turns, the friend the odd ones.
      expect(a.said.length, (greet.turns.length + 1) ~/ 2);
      expect(b.said.length, greet.turns.length ~/ 2);
      expect(a.said.first, contains('Zizou'));
      expect(air.dropped, 0);
      await a.link.stop();
      await b.link.stop();
    });

    test('a chat asked by the user runs the requested script', () async {
      final air = _Air();
      // No spontaneous greeting: only the asked chat.
      final a = _Robot(air, 'A', '00000002', mayStart: () => false);
      final b = _Robot(air, 'B', '00000003', mayStart: () => false);
      await a.link.start();
      await b.link.start();
      await _wait(() => b.link.friends.isNotEmpty);
      expect(await b.link.chat(scriptId: 'joke'), isTrue);
      expect(b.link.currentScript, 'joke');
      expect(await b.link.chat(), isFalse, reason: 'already talking');
      final n = friendScripts[friendScriptIndex('joke')!].turns.length;
      await _wait(() => a.said.length + b.said.length >= n);
      await _wait(() => !a.link.talking && !b.link.talking);
      expect(a.said.length + b.said.length, n);
      expect(b.said.length, (n + 1) ~/ 2);
      await a.link.stop();
      await b.link.stop();
    });

    test('a busy friend declines and the chat ends at once', () async {
      final air = _Air();
      final a = _Robot(air, 'A', '00000004', mayStart: () => false);
      final b = _Robot(
        air,
        'B',
        '00000005',
        canChat: () => false,
        mayStart: () => false,
      );
      await a.link.start();
      await b.link.start();
      await _wait(() => a.link.friends.isNotEmpty);
      await a.link.chat(scriptId: 'tea');
      await _wait(() => !a.link.talking, ms: 1000);
      expect(a.link.talking, isFalse);
      expect(a.said.length, 1);
      expect(b.said, isEmpty);
      await a.link.stop();
      await b.link.stop();
    });

    test('the user talking interrupts both robots', () async {
      final air = _Air();
      final a = _Robot(air, 'A', '00000006', mayStart: () => false);
      final b = _Robot(air, 'B', '00000007', mayStart: () => false);
      await a.link.start();
      await b.link.start();
      await _wait(() => a.link.friends.isNotEmpty);
      await a.link.chat(scriptId: 'riddle');
      await _wait(() => b.link.talking);
      expect(b.link.talking, isTrue);
      b.link.interrupt();
      await _wait(() => !a.link.talking);
      expect(a.link.talking, isFalse);
      expect(b.link.talking, isFalse);
      await a.link.stop();
      await b.link.stop();
    });

    test('a friend that leaves is forgotten', () async {
      final air = _Air();
      final a = _Robot(air, 'A', '00000008', mayStart: () => false);
      final b = _Robot(air, 'B', '00000009', mayStart: () => false);
      await a.link.start();
      await b.link.start();
      await _wait(() => a.link.friends.isNotEmpty);
      await b.link.stop(); // says bye
      await _wait(() => a.link.friends.isEmpty, ms: 1000);
      expect(a.link.friends, isEmpty);
      await a.link.stop();
    });
  });

  test('Line type is what the scripts produce', () {
    final l = friendScripts.first.turns.first.line('A', 'B', 0);
    expect(l, isA<Line>());
  });
}
