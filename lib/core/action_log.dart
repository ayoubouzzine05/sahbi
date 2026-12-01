import 'package:flutter/foundation.dart';

class ActionEntry {
  ActionEntry(this.source, this.action, this.detail, {DateTime? at})
    : at = at ?? DateTime.now();
  final DateTime at;

  /// brain | command | body | initiative | perception
  final String source;
  final String action;
  final String detail;

  Map<String, Object> toJson() => {
    'at': at.toIso8601String(),
    'source': source,
    'action': action,
    if (detail.isNotEmpty) 'detail': detail,
  };

  @override
  String toString() => '[$source] $action $detail';
}

/// The last [capacity] things MIMO decided or did (brain replies, local
/// commands, body actuator calls, initiatives, perception reactions).
/// Shown on the Debug screen and in its export. Never uploaded.
class ActionLog extends ChangeNotifier {
  ActionLog({this.capacity = 50});
  final int capacity;
  final List<ActionEntry> _items = [];

  /// Newest first.
  List<ActionEntry> get items => List.unmodifiable(_items.reversed);

  void add(String source, String action, [String detail = '']) {
    _items.add(
      ActionEntry(
        source,
        action,
        detail.length > 80 ? '${detail.substring(0, 80)}…' : detail,
      ),
    );
    if (_items.length > capacity) _items.removeAt(0);
    notifyListeners();
  }

  void clear() {
    _items.clear();
    notifyListeners();
  }
}
