import 'package:flutter/foundation.dart';

/// The stages of one turn, in order.
enum LatencyStage {
  /// The user stopped talking (recogniser end-of-speech).
  speechEnd,

  /// The transcript is ready.
  sttFinal,

  /// The question left for the brain.
  requestSent,

  /// First streamed token / status back from the brain.
  firstToken,

  /// The first sound of the answer is playing.
  firstAudio,
}

class LatencyTurn {
  LatencyTurn(this.startedAt);
  final DateTime startedAt;
  final Map<LatencyStage, DateTime> marks = {};

  /// ms from the first mark of the turn to [s] (null = not reached).
  int? msTo(LatencyStage s) {
    final t = marks[s];
    return t?.difference(startedAt).inMilliseconds;
  }

  /// The headline number: end of speech (or the typed message) to the
  /// first audible word.
  int? get endToEndMs => msTo(LatencyStage.firstAudio);
  bool get voiced => marks.containsKey(LatencyStage.speechEnd);
}

class LatencyStats {
  const LatencyStats(this.n, this.p50, this.p95);
  final int n;
  final int? p50;
  final int? p95;
}

/// Measures where the time goes between the user's last word and MIMO's
/// first sound. A turn starts at its first mark; marking a stage that is
/// already marked (or an earlier one) starts a new turn.
class LatencyTracer extends ChangeNotifier {
  LatencyTracer({DateTime Function()? clock, this.capacity = 50})
    : _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;
  final int capacity;
  final List<LatencyTurn> _turns = [];

  /// Oldest first.
  List<LatencyTurn> get turns => List.unmodifiable(_turns);
  LatencyTurn? get current => _turns.isEmpty ? null : _turns.last;

  void mark(LatencyStage s) {
    final now = _clock();
    var t = current;
    final stale =
        t != null && now.difference(t.startedAt) > const Duration(minutes: 1);
    if (t == null ||
        stale ||
        t.marks.keys.any((k) => k.index >= s.index) ||
        t.marks.containsKey(LatencyStage.firstAudio)) {
      t = LatencyTurn(now);
      _turns.add(t);
      if (_turns.length > capacity) _turns.removeAt(0);
    }
    t.marks[s] = now;
    notifyListeners();
  }

  /// p50 / p95 of "turn start → [s]" over the recorded turns.
  LatencyStats stats(LatencyStage s) {
    final v = [
      for (final t in _turns)
        // Only turns started by the user (spoken or sent); MIMO's own
        // lines (a lone firstAudio) are not a latency.
        if (t.voiced || t.marks.containsKey(LatencyStage.requestSent))
          ?t.msTo(s),
    ]..sort();
    if (v.isEmpty) return const LatencyStats(0, null, null);
    int pct(double p) => v[((v.length - 1) * p).round()];
    return LatencyStats(v.length, pct(0.5), pct(0.95));
  }

  void clear() {
    _turns.clear();
    notifyListeners();
  }
}
