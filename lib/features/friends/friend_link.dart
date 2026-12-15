import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../face/face_act.dart';
import '../personality/personality_responses.dart';
import 'friend_protocol.dart';
import 'friend_scripts.dart';
import 'friend_transport.dart';

/// Another MIMO seen on the local network.
class FriendPeer {
  FriendPeer(this.id, this.name, this.firstSeen) : lastSeen = firstSeen;
  final String id;
  String name;
  final DateTime firstSeen;
  DateTime lastSeen;
}

class _Conv {
  _Conv({
    required this.id,
    required this.peer,
    required this.script,
    required this.seed,
    required this.initiator,
  });
  final String id;
  final String peer;
  final int script;
  final int seed;
  final bool initiator;
  int step = 0;

  /// Turns this phone already said (or is saying).
  final Set<int> said = {};
  Timer? timer;
}

/// Two MIMOs talking (roadmap step 6, idea 7). Each phone announces itself
/// on the local network; when another MIMO is around they greet each other
/// and, from time to time, play a short pre-written dialogue (riddle,
/// joke, football, dance…). Each phone speaks its own lines with its own
/// voice, in turn: "your turn, step k" is the only thing that travels.
///
/// The MIMO with the smaller random id starts spontaneous chats, so two
/// phones never start at the same moment; a user can ask either one.
class FriendLink extends ChangeNotifier {
  FriendLink({
    required this.transport,
    required this.myName,
    required this.speak,
    required this.canChat,
    required this.mayStart,
    this.playAct,
    this.log,
    String? id,
    DateTime Function()? clock,
    math.Random? random,
    this.beaconEvery = const Duration(seconds: 4),
    this.peerTimeout = const Duration(seconds: 15),
    this.replyTimeout = const Duration(seconds: 25),
    this.chatEvery = const Duration(minutes: 10),
    this.greetAfter = const Duration(seconds: 3),
  }) : _r = random ?? math.Random(),
       _clock = clock ?? DateTime.now {
    this.id = id ?? _hex();
  }

  final FriendTransport transport;
  final String Function() myName;

  /// Says one line (with an optional face act); completes when said.
  final Future<void> Function(Line line, FaceAct? act) speak;

  /// Plays a face act without words (the "together" moves).
  final void Function(FaceAct act)? playAct;

  /// MIMO is free to answer a friend now (not busy, not focusing, not muted).
  final bool Function() canChat;

  /// MIMO may START a chat by itself now (talks on its own, not Calm, not
  /// quiet hours).
  final bool Function() mayStart;

  final void Function(String what, String detail)? log;

  final Duration beaconEvery;
  final Duration peerTimeout;
  final Duration replyTimeout;
  final Duration chatEvery;
  final Duration greetAfter;

  final math.Random _r;
  final DateTime Function() _clock;

  late final String id;
  final Map<String, FriendPeer> peers = {};
  final Set<String> _greeted = {};

  bool running = false;
  _Conv? _conv;
  int chats = 0;
  DateTime? lastChatAt;
  int? _lastScript;
  StreamSubscription<FriendPacket>? _sub;
  Timer? _beacon;

  /// Packets seen (Debug).
  int packetsIn = 0;
  int packetsOut = 0;

  /// When the link started (to tell "nothing received yet" apart).
  DateTime? startedAt;

  /// The network state for the settings screen.
  String get networkInfo => transport.info;

  String _hex() =>
      _r.nextInt(1 << 32).toRadixString(16).padLeft(8, '0').substring(0, 8);

  /// Friends seen recently, oldest first.
  List<FriendPeer> get friends {
    final l = peers.values.toList()
      ..sort((a, b) => a.firstSeen.compareTo(b.firstSeen));
    return l;
  }

  bool get talking => _conv != null;

  /// The script id being played (Debug), or null.
  String? get currentScript {
    final c = _conv;
    return c == null ? null : friendScripts[c.script].id;
  }

  /// I start spontaneous chats when my id is the smallest.
  bool get leader => peers.keys.every((p) => id.compareTo(p) < 0);

  Future<bool> start() async {
    if (running) return true;
    final ok = await transport.start();
    if (!ok) {
      log?.call('friends', 'network unavailable');
      return false;
    }
    running = true;
    startedAt = _clock();
    _sub = transport.incoming.listen(_onPacket);
    _beacon = Timer.periodic(beaconEvery, (_) => tick());
    _send(FriendPacket(id: id, name: myName(), type: FriendType.hi));
    notifyListeners();
    return true;
  }

  Future<void> stop() async {
    if (!running) return;
    _send(FriendPacket(id: id, name: myName(), type: FriendType.bye));
    running = false;
    _beacon?.cancel();
    _beacon = null;
    await _sub?.cancel();
    _sub = null;
    _conv?.timer?.cancel();
    _conv = null;
    peers.clear();
    await transport.stop();
    notifyListeners();
  }

  void _send(FriendPacket p) {
    packetsOut++;
    transport.send(p);
  }

  /// Beacon + forget silent friends + greet / chat when it is time.
  void tick() {
    if (!running) return;
    _send(FriendPacket(id: id, name: myName(), type: FriendType.hi));
    notifyListeners(); // packet counters in the settings
    final now = _clock();
    final gone = [
      for (final p in peers.values)
        if (now.difference(p.lastSeen) > peerTimeout) p.id,
    ];
    if (gone.isNotEmpty) {
      for (final g in gone) {
        peers.remove(g);
        log?.call('friends', 'left $g');
        if (_conv?.peer == g) _finish();
      }
      notifyListeners();
    }
    if (_conv != null || peers.isEmpty || !leader) return;
    if (!canChat() || !mayStart()) return;
    // A new friend: say hello (once per app run).
    for (final p in friends) {
      if (!_greeted.contains(p.id) &&
          now.difference(p.firstSeen) >= greetAfter) {
        _greeted.add(p.id);
        unawaited(chat(scriptId: 'greet', peerId: p.id));
        return;
      }
    }
    final last = lastChatAt;
    if (last != null && now.difference(last) >= chatEvery) {
      unawaited(chat());
    }
  }

  void _onPacket(FriendPacket p) {
    if (p.id == id) return; // our own broadcast
    if (p.to != null && p.to != id) return;
    packetsIn++;
    final now = _clock();
    final known = peers[p.id];
    if (p.type == FriendType.bye) {
      if (known != null) {
        peers.remove(p.id);
        if (_conv?.peer == p.id) _finish();
        notifyListeners();
      }
      return;
    }
    if (known == null) {
      peers[p.id] = FriendPeer(p.id, p.name, now);
      log?.call('friends', 'found ${p.name} (${p.id})');
      notifyListeners();
    } else {
      known
        ..lastSeen = now
        ..name = p.name;
    }
    switch (p.type) {
      case FriendType.say:
        unawaited(_onSay(p));
      case FriendType.end:
        if (_conv != null && _conv!.id == p.conv) _finish();
    }
  }

  Future<void> _onSay(FriendPacket p) async {
    final si = p.script, k = p.step, c = p.conv;
    if (si == null || k == null || c == null) return;
    if (si >= friendScripts.length) return;
    if (k < 1 || k >= friendScripts[si].turns.length) return;
    final cur = _conv;
    if (k == 1) {
      if (cur != null && cur.id != c) {
        // Both started at the same moment: the smaller id keeps its chat.
        if (cur.initiator && id.compareTo(p.id) < 0) return;
        cur.timer?.cancel();
        _conv = null;
      }
      if (cur == null || cur.id != c) {
        if (!canChat()) {
          _send(
            FriendPacket(
              id: id,
              name: myName(),
              type: FriendType.end,
              conv: c,
              to: p.id,
            ),
          );
          return;
        }
        _greeted.add(p.id);
        _conv = _Conv(
          id: c,
          peer: p.id,
          script: si,
          seed: p.seed ?? 0,
          initiator: false,
        );
        chats++;
      }
    } else if (cur == null || cur.id != c || cur.script != si) {
      return; // an old or unknown conversation
    }
    final now = _conv!;
    // The same packet can arrive twice (sent to several broadcast
    // addresses): a turn already said is not said again.
    if (now.said.contains(k)) return;
    await _speakTurn(now, k);
  }

  Future<void> _speakTurn(_Conv c, int k) async {
    c.timer?.cancel();
    final script = friendScripts[c.script];
    final turn = script.turns[k];
    final friend = peers[c.peer]?.name ?? 'MIMO';
    c.step = k;
    c.said.add(k);
    notifyListeners();
    try {
      await speak(turn.line(myName(), friend, c.seed), turn.act);
    } catch (e) {
      log?.call('friends', 'speak failed: $e');
    }
    if (_conv != c) return; // stopped meanwhile
    final next = k + 1;
    if (next >= script.turns.length) {
      _send(
        FriendPacket(
          id: id,
          name: myName(),
          type: FriendType.end,
          conv: c.id,
          to: c.peer,
        ),
      );
      _finish();
      return;
    }
    _send(
      FriendPacket(
        id: id,
        name: myName(),
        type: FriendType.say,
        conv: c.id,
        script: c.script,
        step: next,
        seed: c.seed,
        to: c.peer,
      ),
    );
    final nt = script.turns[next];
    final act = nt.act;
    if (nt.together && act != null) playAct?.call(act);
    c.timer = Timer(replyTimeout, () {
      if (_conv == c) {
        log?.call('friends', 'no answer, chat ended');
        _finish();
      }
    });
  }

  /// Starts a dialogue with a friend ([peerId] or the first one). False
  /// when nobody is around or a chat is already going on.
  Future<bool> chat({String? scriptId, String? peerId}) async {
    if (!running || _conv != null) return false;
    final peer = peerId != null ? peers[peerId] : friends.firstOrNull;
    if (peer == null) return false;
    final si =
        (scriptId == null ? null : friendScriptIndex(scriptId)) ??
        _pickScript();
    final c = _Conv(
      id: _hex(),
      peer: peer.id,
      script: si,
      seed: _r.nextInt(1000),
      initiator: true,
    );
    _conv = c;
    _lastScript = si;
    _greeted.add(peer.id);
    chats++;
    lastChatAt = _clock();
    log?.call('friends', 'chat ${friendScripts[si].id} with ${peer.name}');
    unawaited(_speakTurn(c, 0));
    return true;
  }

  /// A random dialogue, not the greeting and not the last one.
  int _pickScript() {
    final options = [
      for (var i = 1; i < friendScripts.length; i++)
        if (i != _lastScript) i,
    ];
    return options[_r.nextInt(options.length)];
  }

  /// Stops the conversation in progress (the user talked to MIMO).
  void interrupt() {
    final c = _conv;
    if (c == null) return;
    _send(
      FriendPacket(
        id: id,
        name: myName(),
        type: FriendType.end,
        conv: c.id,
        to: c.peer,
      ),
    );
    _finish();
  }

  void _finish() {
    _conv?.timer?.cancel();
    _conv = null;
    lastChatAt = _clock();
    notifyListeners();
  }

  @override
  void dispose() {
    _beacon?.cancel();
    _conv?.timer?.cancel();
    unawaited(_sub?.cancel());
    unawaited(transport.stop());
    super.dispose();
  }
}
