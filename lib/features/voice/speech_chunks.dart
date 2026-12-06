import 'dart:typed_data';

/// Splits an answer into sentences so the first one can be synthesised and
/// played while the rest is still being made (v3 §4 "speak the first
/// sentence early"). Very short pieces are glued to their neighbour so the
/// voice does not stutter, and the first chunk is kept short.
List<String> splitForSpeech(
  String text, {
  int minChars = 18,
  int firstMax = 90,
  int maxChars = 220,
}) {
  final t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) return const [];
  // Sentence ends: . ! ? ؟ … ; ؛ and Arabic full stop, followed by a space.
  final raw = <String>[];
  final re = RegExp(r'[^.!?؟…;؛\n]+(?:[.!?؟…;؛]+|$)');
  for (final m in re.allMatches(t)) {
    final s = m.group(0)!.trim();
    if (s.isNotEmpty) raw.add(s);
  }
  if (raw.isEmpty) return [t];
  // Long sentences: cut at a comma near the limit.
  final pieces = <String>[];
  for (final s in raw) {
    var rest = s;
    final limit = pieces.isEmpty ? firstMax : maxChars;
    while (rest.length > limit) {
      final cut = _commaBefore(rest, limit);
      if (cut <= 0) break;
      pieces.add(rest.substring(0, cut + 1).trim());
      rest = rest.substring(cut + 1).trim();
    }
    if (rest.isNotEmpty) pieces.add(rest);
  }
  // Glue tiny pieces ("Ah!", "Wakha.") to the next one.
  final out = <String>[];
  var buf = '';
  for (final p in pieces) {
    buf = buf.isEmpty ? p : '$buf $p';
    final cap = out.isEmpty ? firstMax : maxChars;
    if (buf.length >= minChars || buf.length >= cap) {
      out.add(buf);
      buf = '';
    }
  }
  if (buf.isNotEmpty) {
    if (out.isNotEmpty && buf.length < minChars) {
      out[out.length - 1] = '${out.last} $buf';
    } else {
      out.add(buf);
    }
  }
  return out;
}

int _commaBefore(String s, int limit) {
  for (var i = limit.clamp(0, s.length - 1); i > limit ~/ 3; i--) {
    final c = s[i];
    if (c == ',' || c == '،' || c == ':') return i;
  }
  return -1;
}

/// Small in-memory LRU cache of synthesised audio, so lines MIMO says often
/// (greetings, the "wait a bit" filler, error lines, timers) play at once.
class TtsCache {
  TtsCache({this.maxEntries = 48, this.maxBytes = 12 * 1024 * 1024});
  final int maxEntries;
  final int maxBytes;
  final _map = <String, Uint8List>{}; // insertion-ordered
  int _bytes = 0;
  int hits = 0;
  int misses = 0;

  int get length => _map.length;
  int get bytes => _bytes;

  static String key(
    String text,
    String locale,
    String gender,
    double rate,
    double pitch,
  ) =>
      '$locale|$gender|${rate.toStringAsFixed(2)}|${pitch.toStringAsFixed(2)}'
      '|${text.trim()}';

  Uint8List? get(String key) {
    final v = _map.remove(key);
    if (v == null) {
      misses++;
      return null;
    }
    hits++;
    _map[key] = v; // most recently used
    return v;
  }

  void put(String key, Uint8List bytes) {
    if (bytes.length > maxBytes ~/ 3) return; // one huge clip: not worth it
    final old = _map.remove(key);
    if (old != null) _bytes -= old.length;
    _map[key] = bytes;
    _bytes += bytes.length;
    while (_map.length > maxEntries || _bytes > maxBytes) {
      final first = _map.keys.first;
      _bytes -= _map.remove(first)!.length;
    }
  }

  void clear() {
    _map.clear();
    _bytes = 0;
  }
}
