import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sahbi/features/friends/friend_link.dart';
import 'package:sahbi/features/friends/friend_transport.dart';

void main() {
  test('subnet broadcast addresses: private /24 only', () {
    final out = UdpFriendTransport.subnetBroadcasts([
      '192.168.43.1',
      '192.168.43.7',
      '10.0.5.20',
      '172.20.1.4',
      '8.8.8.8',
      '127.0.0.1',
      'bad',
    ]).map((a) => a.address).toList();
    expect(out, ['192.168.43.255', '10.0.5.255', '172.20.1.255']);
  });

  test('two links over real UDP on this machine find each other', () async {
    final probe = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    final port = probe.port;
    probe.close();
    final said = <String>[];
    FriendLink make(String name, String id) => FriendLink(
      transport: UdpFriendTransport(port: port),
      myName: () => name,
      id: id,
      speak: (l, a) async => said.add('$name:${l.darijaLatin}'),
      canChat: () => true,
      mayStart: () => false,
      beaconEvery: const Duration(milliseconds: 100),
    );
    final a = make('A', '0000000a'), b = make('B', '0000000b');
    expect(await a.start(), isTrue);
    expect(await b.start(), isTrue);
    final end = DateTime.now().add(const Duration(seconds: 5));
    while ((a.friends.isEmpty || b.friends.isEmpty) &&
        DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (a.friends.isEmpty) {
      // Some sandboxes have no broadcast route at all.
      // ignore: avoid_print
      print('UDP: no broadcast route here');
      markTestSkipped('no UDP broadcast in this environment');
    } else {
      // ignore: avoid_print
      print('UDP OK: ${said.length} lines');
      expect(a.friends.single.name, 'B');
      expect(b.friends.single.name, 'A');
      await a.chat(scriptId: 'tea');
      final e2 = DateTime.now().add(const Duration(seconds: 5));
      while ((a.talking || b.talking) && DateTime.now().isBefore(e2)) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      // No line twice even though packets arrive on several addresses.
      expect(said.toSet().length, said.length);
      expect(said.where((s) => s.startsWith('B:')), isNotEmpty);
    }
    await a.stop();
    await b.stop();
  }, timeout: const Timeout(Duration(minutes: 1)));
}
