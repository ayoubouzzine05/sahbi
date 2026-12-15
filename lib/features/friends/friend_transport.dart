import 'dart:async';
import 'dart:io';

import 'friend_protocol.dart';

/// Moves [FriendPacket]s between MIMOs (tests use a fake).
abstract class FriendTransport {
  Stream<FriendPacket> get incoming;

  /// Returns false when the network is not usable (e.g. port taken).
  Future<bool> start();
  void send(FriendPacket p);
  Future<void> stop();

  /// Short state for the settings screen ("192.168.1.23" / an error).
  String get info;
}

/// UDP broadcast on the local network: works on the same Wi-Fi or when one
/// phone shares a hotspot to the other. Some routers block traffic between
/// Wi-Fi clients ("AP isolation"); a phone hotspot always works.
class UdpFriendTransport implements FriendTransport {
  UdpFriendTransport({this.port = friendPort, this.onLock});

  final int port;

  /// Android filters broadcast packets unless a Wi-Fi multicast lock is
  /// held: called with true on start and false on stop.
  final Future<void> Function(bool on)? onLock;

  RawDatagramSocket? _socket;
  final _ctrl = StreamController<FriendPacket>.broadcast();

  @override
  Stream<FriendPacket> get incoming => _ctrl.stream;

  List<String> _ips = const [];
  String? _error;

  @override
  String get info {
    if (_error != null) return _error!;
    if (_socket == null) return 'off';
    return _ips.isEmpty ? 'no Wi-Fi address' : _ips.join(', ');
  }

  @override
  Future<bool> start() async {
    if (_socket != null) return true;
    _error = null;
    try {
      await onLock?.call(true);
    } catch (_) {}
    try {
      final s = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        port,
        reuseAddress: true,
      );
      s.broadcastEnabled = true;
      s.listen((e) {
        if (e != RawSocketEvent.read) return;
        Datagram? d;
        while ((d = s.receive()) != null) {
          final p = FriendPacket.decode(d!.data);
          if (p != null && !_ctrl.isClosed) _ctrl.add(p);
        }
      });
      _socket = s;
      _subnetsAt = null;
      unawaited(_refreshSubnets());
      return true;
    } catch (e) {
      _error = 'socket: $e'.split('\n').first;
      return false;
    }
  }

  static final _broadcast = InternetAddress('255.255.255.255');

  /// Subnet broadcasts (x.y.z.255) of the phone's Wi-Fi / hotspot
  /// interfaces: a hotspot often drops 255.255.255.255.
  List<InternetAddress> _subnets = const [];
  DateTime? _subnetsAt;

  /// x.y.z.255 for each private IPv4 address (Wi-Fi and hotspots use /24).
  static List<InternetAddress> subnetBroadcasts(Iterable<String> ips) {
    final out = <String>{};
    for (final ip in ips) {
      final p = ip.split('.');
      if (p.length != 4) continue;
      final a = int.tryParse(p[0]) ?? -1, b = int.tryParse(p[1]) ?? -1;
      final private =
          a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168);
      if (private) out.add('${p[0]}.${p[1]}.${p[2]}.255');
    }
    return [for (final o in out) InternetAddress(o)];
  }

  Future<void> _refreshSubnets() async {
    final now = DateTime.now();
    final at = _subnetsAt;
    if (at != null && now.difference(at) < const Duration(seconds: 20)) {
      return;
    }
    _subnetsAt = now;
    try {
      final list = await NetworkInterface.list(type: InternetAddressType.IPv4);
      final all = [
        for (final i in list)
          for (final a in i.addresses) a.address,
      ];
      _subnets = subnetBroadcasts(all);
      _ips = [
        for (final a in all)
          if (subnetBroadcasts([a]).isNotEmpty) a,
      ];
    } catch (_) {
      _subnets = const [];
    }
  }

  @override
  void send(FriendPacket p) {
    final s = _socket;
    if (s == null) return;
    unawaited(_refreshSubnets());
    final bytes = p.encode();
    for (final to in [_broadcast, ..._subnets]) {
      try {
        s.send(bytes, to, port);
      } catch (_) {
        // No network right now: the next beacon tries again.
      }
    }
  }

  @override
  Future<void> stop() async {
    _socket?.close();
    _socket = null;
    try {
      await onLock?.call(false);
    } catch (_) {}
  }
}
