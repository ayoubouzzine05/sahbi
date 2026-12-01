import 'dart:async';

import 'package:flutter/foundation.dart';

import '../body/body_hub.dart';
import '../body/link_body.dart';
import '../personality/companion_controller.dart';
import 'protocol.dart';
import 'robot_transport.dart';

/// Connects a robot over BLE / Wi-Fi. Once connected the robot becomes a
/// [LinkBody] in the [BodyHub]: the brain then drives it like the phone
/// (face, mood, head, motors) and its senses (touch, presence, IMU…) reach
/// the brain through the hub (BodySync).
class RobotLinkController extends ChangeNotifier {
  RobotLinkController({required this.companion, BodyHub? hub}) : _hub = hub;

  final CompanionController companion;
  final BodyHub? _hub;
  LinkBody? _body;
  RobotTransport? transport;
  RobotConnection connection = RobotConnection.disconnected;
  final List<String> eventLog = [];
  String? lastError;
  StreamSubscription<RobotMessage>? _events;
  StreamSubscription<RobotConnection>? _conn;

  void _detachBody() {
    final b = _body;
    _body = null;
    if (b != null) _hub?.detach(b.id);
  }

  Future<void> use(RobotTransport t) async {
    await disconnect();
    transport = t;
    _conn = t.connectionChanges.listen((c) {
      connection = c;
      // Link lost: the brain stops driving that body at once.
      if (c != RobotConnection.connected && c != RobotConnection.connecting) {
        _detachBody();
      }
      notifyListeners();
    });
    _events = t.events.listen((m) {
      eventLog.insert(
        0,
        '${DateTime.now().toIso8601String().substring(11, 19)} ${m.type} ${m.payload}',
      );
      if (eventLog.length > 50) eventLog.removeLast();
      // Without a hub (tests), touch / presence still wake the brain.
      if (_hub == null &&
          (m.type == 'sensor.touch' ||
              (m.type == 'sensor.presence' && m.payload['present'] == true))) {
        companion.interact();
      }
      notifyListeners();
    });
    notifyListeners();
  }

  Future<void> connect() async {
    final t = transport;
    if (t == null) return;
    lastError = null;
    try {
      await t.connect();
      if (t.connection == RobotConnection.connected) {
        final b = _body = LinkBody(t);
        _hub?.attach(b);
      }
    } catch (e) {
      lastError = '$e';
    }
    connection = t.connection;
    notifyListeners();
  }

  Future<RobotMessage?> send(RobotMessage m) async {
    final t = transport;
    if (t == null) return null;
    try {
      return await t.send(m, awaitAck: true);
    } catch (e) {
      lastError = '$e';
      notifyListeners();
      return null;
    }
  }

  Future<void> disconnect() async {
    _detachBody();
    await transport?.disconnect();
    await _events?.cancel();
    await _conn?.cancel();
    connection = RobotConnection.disconnected;
    notifyListeners();
  }

  @override
  void dispose() {
    _detachBody();
    _events?.cancel();
    _conn?.cancel();
    super.dispose();
  }
}
