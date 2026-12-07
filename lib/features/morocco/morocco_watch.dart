import '../personality/personality_responses.dart';
import '../settings/app_settings.dart';
import 'morocco_day.dart';
import 'prayer_times.dart';

/// Something MIMO should say now, with the key that marks it done.
typedef DueLine = ({String key, Line line});

/// When MIMO speaks up about Moroccan life (roadmap step 4):
/// - timed: prayer call (if switched on), Ramadan "10 minutes to ftour" and
///   "sa77a ftourkoum" (Ramadan mode);
/// - daily (in a free moment): today's holiday greeting, the old word of the
///   day (from 10:00), the proverb of the day (from 16:00).
/// Each is said once a day; the caller marks it done after speaking.
class MoroccoWatch {
  MoroccoWatch({
    required this.day,
    required this.settings,
    Map<String, dynamic>? saved,
  }) {
    final d = saved?['date'];
    final k = saved?['done'];
    if (d is String && k is List) {
      _date = d;
      _done.addAll(k.whereType<String>());
    }
  }

  final MoroccoDay day;
  final AppSettings Function() settings;

  /// A timed line is still said this long after its moment (MIMO may be
  /// busy right then).
  static const window = Duration(minutes: 4);

  String _date = '';
  final Set<String> _done = {};

  static String _ymd(DateTime t) => '${t.year}-${t.month}-${t.day}';

  void _roll(DateTime now) {
    final d = _ymd(now);
    if (d != _date) {
      _date = d;
      _done.clear();
    }
  }

  bool isDone(String key, DateTime now) {
    _roll(now);
    return _done.contains(key);
  }

  void markDone(String key, DateTime now) {
    _roll(now);
    _done.add(key);
  }

  Map<String, dynamic> toJson() => {
    'date': _date,
    'done': [..._done],
  };

  bool _inWindow(DateTime now, DateTime at) =>
      !now.isBefore(at) && now.isBefore(at.add(window));

  /// A timed line due now (prayer call, ftour), or null.
  DueLine? timed(DateTime now) {
    _roll(now);
    final s = settings();
    final pr = day.prayers(now);
    final ramadan = s.ramadanMode && day.hijri(now).month == 9;
    if (ramadan) {
      final ftour = pr[Prayer.maghrib]!;
      final soon = ftour.subtract(const Duration(minutes: 10));
      if (_inWindow(now, soon) && !_done.contains('ftour-soon')) {
        return (key: 'ftour-soon', line: MoroccoDay.ftourSoon);
      }
      if (_inWindow(now, ftour) && !_done.contains('ftour')) {
        return (key: 'ftour', line: MoroccoDay.ftourNow);
      }
    }
    if (s.prayerReminders) {
      for (final p in const [
        Prayer.fajr,
        Prayer.dhuhr,
        Prayer.asr,
        Prayer.maghrib,
        Prayer.isha,
      ]) {
        final key = 'pray-${p.name}';
        // In Ramadan the ftour line already marks maghrib.
        if (ramadan && p == Prayer.maghrib && _done.contains('ftour')) {
          continue;
        }
        if (_inWindow(now, pr[p]!) && !_done.contains(key)) {
          return (key: key, line: MoroccoDay.prayerCall(p));
        }
      }
    }
    return null;
  }

  /// A daily line for a free moment (holiday, word, proverb), or null.
  DueLine? daily(DateTime now) {
    _roll(now);
    if (!settings().dailyMorocco) return null;
    final e = day.event(now);
    if (e != null && !_done.contains('event') && now.hour >= 8) {
      return (key: 'event', line: e.line);
    }
    if (now.hour >= 10 && !_done.contains('kelma')) {
      return (key: 'kelma', line: day.kelmaLine());
    }
    if (now.hour >= 16 && !_done.contains('mtel')) {
      return (key: 'mtel', line: day.mtelLine(ofTheDay: true));
    }
    return null;
  }
}
