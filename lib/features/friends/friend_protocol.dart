import 'dart:convert';
import 'dart:typed_data';

/// UDP port two MIMOs use on the same Wi-Fi (or one phone's hotspot).
const friendPort = 47820;

/// Protocol version. A MIMO ignores packets of another version (its
/// scripts may differ).
const friendProtocol = 1;

/// Packet types:
/// - `hi`: "I am here" beacon (every few seconds), carries the robot name.
/// - `say`: "your turn: say step [step] of script [script]".
/// - `end`: the conversation is over (or the other one is busy).
/// - `bye`: the app is closing / friends switched off.
abstract final class FriendType {
  static const hi = 'hi';
  static const say = 'say';
  static const end = 'end';
  static const bye = 'bye';
  static const all = {hi, say, end, bye};
}

/// One packet between two MIMOs. Privacy: only the robot's name, a random
/// id made at app start, and numbers of pre-written scripts travel — never
/// anything the user said, saw or stored.
class FriendPacket {
  const FriendPacket({
    required this.id,
    required this.name,
    required this.type,
    this.conv,
    this.script,
    this.step,
    this.seed,
    this.to,
  });

  /// Random id of the sender (8 hex chars, new on every app start).
  final String id;
  final String name;
  final String type;

  /// Conversation id (random), for `say` / `end`.
  final String? conv;
  final int? script;
  final int? step;

  /// Picks the riddle / joke inside a script so both phones agree.
  final int? seed;

  /// Addressee id (`say` / `end`); null = everybody (`hi`, `bye`).
  final String? to;

  static final _idRe = RegExp(r'^[0-9a-f]{8}$');

  Map<String, Object?> toJson() => {
    'mimo': friendProtocol,
    'id': id,
    'n': name,
    't': type,
    'c': ?conv,
    's': ?script,
    'k': ?step,
    'r': ?seed,
    'to': ?to,
  };

  Uint8List encode() => Uint8List.fromList(utf8.encode(jsonEncode(toJson())));

  /// Robot names are shown and spoken: keep them short and printable.
  static String cleanName(String raw) {
    final s = raw
        .replaceAll(RegExp(r'[\u0000-\u001f\u007f<>{}\[\]\\]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final short = s.length > 20 ? s.substring(0, 20).trim() : s;
    return short.isEmpty ? 'MIMO' : short;
  }

  /// Parses a datagram; null for anything that is not a valid MIMO packet.
  static FriendPacket? decode(List<int> bytes) {
    if (bytes.isEmpty || bytes.length > 512) return null;
    try {
      final m = jsonDecode(utf8.decode(bytes));
      if (m is! Map || m['mimo'] != friendProtocol) return null;
      final id = m['id'], type = m['t'];
      if (id is! String || !_idRe.hasMatch(id)) return null;
      if (type is! String || !FriendType.all.contains(type)) return null;
      int? num(Object? v, int max) => v is int && v >= 0 && v <= max ? v : null;
      final conv = m['c'];
      final to = m['to'];
      return FriendPacket(
        id: id,
        name: cleanName(m['n'] is String ? m['n'] as String : ''),
        type: type,
        conv: conv is String && _idRe.hasMatch(conv) ? conv : null,
        script: num(m['s'], 99),
        step: num(m['k'], 49),
        seed: num(m['r'], 9999),
        to: to is String && _idRe.hasMatch(to) ? to : null,
      );
    } catch (_) {
      return null;
    }
  }
}
