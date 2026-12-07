import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/encrypted_box.dart';
import 'face_math.dart';

/// A person MIMO knows by face (roadmap step 5).
class FamilyMember {
  FamilyMember({
    required this.id,
    required this.name,
    this.relation = '',
    List<Float32List>? samples,
    DateTime? createdAt,
    this.lastSeen,
  }) : samples = samples ?? [],
       createdAt = createdAt ?? DateTime.now();

  final String id;
  String name;

  /// A key of [familyRelations] ('' = none).
  String relation;

  /// Unit embeddings (at most [FamilyStore.maxSamples]).
  final List<Float32List> samples;
  final DateTime createdAt;
  DateTime? lastSeen;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'relation': relation,
    'createdAt': createdAt.toIso8601String(),
    'lastSeen': lastSeen?.toIso8601String(),
    'samples': [for (final s in samples) base64Encode(embeddingToBytes(s))],
  };

  static FamilyMember fromJson(Map<String, dynamic> j) => FamilyMember(
    id: '${j['id']}',
    name: '${j['name']}',
    relation: '${j['relation'] ?? ''}',
    createdAt: DateTime.tryParse('${j['createdAt']}'),
    lastSeen: DateTime.tryParse('${j['lastSeen']}'),
    samples: [
      for (final s in (j['samples'] as List? ?? const []))
        if (s is String) embeddingFromBytes(base64Decode(s)),
    ],
  );
}

/// The family faces: names + face embeddings (numbers, never photos),
/// encrypted on the phone, never sent anywhere.
class FamilyStore extends ChangeNotifier {
  FamilyStore(this._box);

  final EncryptedBox _box;
  final List<FamilyMember> _people = [];
  bool loaded = false;
  String? loadError;

  static const maxPeople = 12;
  static const maxSamples = 12;

  List<FamilyMember> get people => List.unmodifiable(_people);
  bool get isEmpty => _people.isEmpty;

  FamilyMember? byId(String id) {
    for (final p in _people) {
      if (p.id == id) return p;
    }
    return null;
  }

  FamilyMember? byName(String name) {
    final n = name.trim().toLowerCase();
    for (final p in _people) {
      if (p.name.toLowerCase() == n) return p;
    }
    return null;
  }

  /// id → samples, for [bestMatch].
  Map<String, List<List<double>>> get gallery => {
    for (final p in _people)
      if (p.samples.isNotEmpty) p.id: p.samples,
  };

  Future<void> load() async {
    try {
      final j = await _box.read();
      _people
        ..clear()
        ..addAll([
          for (final p in (j?['people'] as List? ?? const []))
            FamilyMember.fromJson(p as Map<String, dynamic>),
        ]);
      loadError = null;
    } catch (_) {
      loadError = 'family_unreadable';
      _people.clear();
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    await _box.write({
      'v': 1,
      'people': [for (final p in _people) p.toJson()],
    });
    notifyListeners();
  }

  String _id() =>
      '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 20)}';

  /// Adds a person, or more face samples to the person with that name.
  /// Returns null when the family is full or the name is empty.
  Future<FamilyMember?> enroll(
    String name,
    List<Float32List> samples, {
    String relation = '',
  }) async {
    final n = name.trim();
    if (n.isEmpty) return null;
    var p = byName(n);
    if (p == null) {
      if (_people.length >= maxPeople) return null;
      p = FamilyMember(id: _id(), name: n, relation: relation);
      _people.add(p);
    } else if (relation.isNotEmpty) {
      p.relation = relation;
    }
    p.samples.addAll(samples);
    while (p.samples.length > maxSamples) {
      // Keep the first (enrolment) ones and the newest.
      p.samples.removeAt(maxSamples ~/ 2);
    }
    await _save();
    return p;
  }

  Future<void> update(String id, {String? name, String? relation}) async {
    final p = byId(id);
    if (p == null) return;
    if (name != null && name.trim().isNotEmpty) p.name = name.trim();
    if (relation != null) p.relation = relation;
    await _save();
  }

  /// Seen now (kept in memory; saved with the next change).
  void seen(String id, DateTime at) => byId(id)?.lastSeen = at;

  Future<void> delete(String id) async {
    _people.removeWhere((p) => p.id == id);
    await _save();
  }

  Future<void> deleteAll() async {
    _people.clear();
    await _box.delete();
    notifyListeners();
  }
}
