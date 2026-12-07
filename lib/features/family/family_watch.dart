import 'dart:async';

import 'package:flutter/foundation.dart';

import 'face_engine.dart';
import 'face_math.dart';
import 'family_store.dart';

/// Recognises the family in the robot's eyes (roadmap step 5): every few
/// seconds the newest camera picture is checked on the phone. Someone known
/// who was not seen for [greetGap] "arrives" (MIMO greets them by name).
/// Two matches within [confirmWithin] are needed, so one odd picture never
/// greets the wrong person.
class FamilyWatch extends ChangeNotifier {
  FamilyWatch({
    required this.store,
    required this.engine,
    required this.enabled,
    DateTime Function()? clock,
    this.every = const Duration(milliseconds: 2500),
    this.greetGap = const Duration(hours: 3),
    this.confirmWithin = const Duration(seconds: 12),
    this.threshold = 0.55,
  }) : _clock = clock ?? DateTime.now;

  final FamilyStore store;
  final FaceEngine engine;
  final bool Function() enabled;
  final Duration every;
  final Duration greetGap;
  final Duration confirmWithin;
  final double threshold;
  final DateTime Function() _clock;

  bool _busy = false;
  DateTime? _lastScan;
  final Map<String, DateTime> _present = {}; // id → last match
  final Map<String, DateTime> _firstHit = {}; // id → first unconfirmed hit
  final Map<String, DateTime> _greeted = {};
  String? _arrival;
  DateTime? _arrivalAt;

  // Debug / status.
  int scans = 0;
  String? lastName;
  double? lastScore;
  String? lastReason;
  FaceScan? lastScan;
  DateTime? lastScanAt;

  /// The newest camera picture (for enrolment by voice, "chkoun ana?").
  Uint8List? Function()? latestFrame;

  /// A frame from the eyes. Cheap when nothing is due.
  Future<void> onFrame(Uint8List jpeg) async {
    if (!enabled() || store.isEmpty || _busy) return;
    final now = _clock();
    final last = _lastScan;
    if (last != null && now.difference(last) < every) return;
    _lastScan = now;
    _busy = true;
    try {
      final scan = await engine.scan(jpeg);
      _record(scan);
      final e = scan.embedding;
      if (e == null) return;
      final m = bestMatch(e, store.gallery, threshold: threshold);
      lastScore = m?.score;
      if (m == null) {
        lastName = null;
        return;
      }
      final p = store.byId(m.id);
      if (p == null) return;
      lastName = p.name;
      final t = _clock();
      final seenBefore = _present[p.id];
      _present[p.id] = t;
      store.seen(p.id, t);
      // Confirm: a second match soon after the first.
      final first = _firstHit[p.id];
      final confirmed =
          (seenBefore != null && t.difference(seenBefore) < confirmWithin) ||
          (first != null && t.difference(first) < confirmWithin);
      if (!confirmed) {
        _firstHit[p.id] = t;
        return;
      }
      _firstHit.remove(p.id);
      final g = _greeted[p.id];
      if (g == null || t.difference(g) >= greetGap) {
        _greeted[p.id] = t;
        _arrival = p.id;
        _arrivalAt = t;
      }
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  void _record(FaceScan s) {
    scans++;
    lastScan = s;
    lastScanAt = _clock();
    lastReason = s.reason;
  }

  /// Someone who just arrived (once; null after 90 s).
  FamilyMember? takeArrival() {
    final id = _arrival, at = _arrivalAt;
    _arrival = null;
    if (id == null || at == null) return null;
    if (_clock().difference(at) > const Duration(seconds: 90)) return null;
    return store.byId(id);
  }

  /// Who is in front of MIMO now (matched in the last minute).
  List<FamilyMember> get presentNow {
    final t = _clock();
    return [
      for (final e in _present.entries)
        if (t.difference(e.value) < const Duration(minutes: 1))
          ?store.byId(e.key),
    ];
  }

  /// Just met (enrolled / asked directly): present, no greeting soon.
  void markGreeted(String id) {
    final t = _clock();
    _present[id] = t;
    _greeted[id] = t;
  }

  /// One scan of [jpeg] now (not throttled): the face embedding, if any.
  Future<FaceScan> scanNow(Uint8List jpeg) async {
    while (_busy) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    _busy = true;
    try {
      final s = await engine.scan(jpeg);
      _record(s);
      return s;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// "chkoun ana?": who is in [jpeg] (null = nobody known / no face).
  Future<({FaceScan scan, FamilyMember? who})> identify(Uint8List jpeg) async {
    final s = await scanNow(jpeg);
    final e = s.embedding;
    if (e == null) return (scan: s, who: null);
    final m = bestMatch(e, store.gallery, threshold: threshold);
    lastScore = m?.score;
    final p = m == null ? null : store.byId(m.id);
    if (p != null) {
      final t = _clock();
      _present[p.id] = t;
      _greeted[p.id] = t; // asked directly: no extra greeting
      store.seen(p.id, t);
    }
    return (scan: s, who: p);
  }

  /// Short note for the AI ("sees: Amine (khoya)").
  String? appState() {
    final p = presentNow;
    if (p.isEmpty) return null;
    return 'sees now: ${p.map((m) => m.relation.isEmpty ? m.name : '${m.name} (${m.relation})').join(', ')}';
  }

  @override
  void dispose() {
    unawaited(engine.dispose());
    super.dispose();
  }
}
