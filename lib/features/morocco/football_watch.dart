import '../brain/fast_path.dart';
import '../personality/emotion.dart';
import '../personality/personality_responses.dart';

/// Teams MIMO can follow (keys = backend `/v1/football` team keys).
const footballTeams = <String, ({String ar, String latin})>{
  'morocco': (ar: 'الأسود', latin: 'Lions'),
  'wydad': (ar: 'الوداد', latin: 'Lwidad'),
  'raja': (ar: 'الرجاء', latin: 'Raja'),
  'far': (ar: 'الجيش الملكي', latin: 'Jaych'),
  'berkane': (ar: 'نهضة بركان', latin: 'Berkane'),
  'fus': (ar: 'الفتح', latin: 'Lfat7'),
  'mas': (ar: 'المغرب الفاسي', latin: 'MAS'),
  'tetouan': (ar: 'المغرب التطواني', latin: 'MAT'),
  'tanger': (ar: 'اتحاد طنجة', latin: 'IRT'),
  'husa': (ar: 'حسنية أكادير', latin: 'Hassania'),
  'kacm': (ar: 'الكوكب المراكشي', latin: 'Lkawkab'),
  'codm': (ar: 'النادي المكناسي', latin: 'CODM'),
  'dhj': (ar: 'الدفاع الجديدي', latin: 'Difa3'),
  'touarga': (ar: 'اتحاد تواركة', latin: 'Touarga'),
};

/// One match from the backend.
class Match {
  const Match({
    required this.id,
    required this.date,
    required this.timeUtc,
    required this.home,
    required this.away,
    required this.homeId,
    required this.awayId,
    required this.homeScore,
    required this.awayScore,
    required this.finished,
  });

  factory Match.fromJson(Map<String, dynamic> j) => Match(
    id: '${j['id'] ?? ''}',
    date: '${j['date'] ?? ''}',
    timeUtc: j['time_utc'] as String?,
    home: '${j['home'] ?? ''}',
    away: '${j['away'] ?? ''}',
    homeId: '${j['home_id'] ?? ''}',
    awayId: '${j['away_id'] ?? ''}',
    homeScore: (j['home_score'] as num?)?.toInt(),
    awayScore: (j['away_score'] as num?)?.toInt(),
    finished: j['finished'] == true,
  );

  final String id;
  final String date;
  final String? timeUtc;
  final String home, away, homeId, awayId;
  final int? homeScore, awayScore;
  final bool finished;

  /// Kick-off as a UTC instant (null when unknown).
  DateTime? get kickoff {
    final d = DateTime.tryParse('${date}T${timeUtc ?? '00:00'}:00Z');
    return d;
  }
}

Line _l(String ar, String latin, Emotion e, double i) => Line(
  darijaAr: ar,
  darijaLatin: latin,
  msa: ar,
  fr: latin,
  en: latin,
  emotion: e,
  intensity: i,
);

/// Follows the user's favourite team (roadmap step 4): reacts once to each
/// new result (only recent ones) and says on match day that there is a
/// match. Data from the backend (TheSportsDB), checked every few hours.
class FootballWatch {
  FootballWatch({
    required this.fetch,
    required this.team,
    Map<String, dynamic>? saved,
    DateTime Function()? clock,
    this.every = const Duration(hours: 2),
  }) : _clock = clock ?? DateTime.now {
    _seen = saved?['seen'] as String?;
    _announced = saved?['announced'] as String?;
  }

  final Future<Map<String, dynamic>> Function(String team) fetch;
  final String Function() team;
  final Duration every;
  final DateTime Function() _clock;

  String? _seen; // last result reacted to (or skipped)
  String? _announced; // match-day announcement done for this match
  DateTime? _fetchedAt;
  String? _fetchedTeam;
  Line? _pending;
  String? lastError;
  Match? lastResult;
  Match? nextMatch;

  Map<String, dynamic> toJson() => {'seen': _seen, 'announced': _announced};

  /// Fetches when due; queues at most one line. True when it fetched.
  Future<bool> check({bool force = false}) async {
    final t = team();
    if (t.isEmpty) return false;
    final now = _clock();
    final at = _fetchedAt;
    if (!force &&
        _fetchedTeam == t &&
        at != null &&
        now.difference(at) < every) {
      return false;
    }
    _fetchedAt = now;
    if (_fetchedTeam != t) {
      // A new team: do not react to its old results.
      _fetchedTeam = t;
      _seen = null;
      _announced = null;
    }
    try {
      final j = await fetch(t);
      lastError = null;
      final ourId = '${(j['team'] as Map?)?['id'] ?? ''}';
      final last = [
        for (final m in (j['last'] as List? ?? const []))
          if (m is Map<String, dynamic>) Match.fromJson(m),
      ].where((m) => m.finished).toList();
      final next = [
        for (final m in (j['next'] as List? ?? const []))
          if (m is Map<String, dynamic>) Match.fromJson(m),
      ];
      lastResult = last.isEmpty ? null : last.first;
      nextMatch = next.isEmpty ? null : next.first;
      final r = lastResult;
      if (r != null && r.id != _seen) {
        final k = r.kickoff;
        final recent =
            k != null && now.toUtc().difference(k) < const Duration(days: 3);
        if (recent) _pending = resultLine(t, ourId, r);
        _seen = r.id;
      }
      final n = nextMatch;
      if (n != null && n.id != _announced && _pending == null) {
        final k = n.kickoff?.toLocal();
        final local = now;
        if (k != null &&
            k.year == local.year &&
            k.month == local.month &&
            k.day == local.day &&
            k.isAfter(local)) {
          _pending = matchDayLine(t, ourId, n);
          _announced = n.id;
        }
      }
    } catch (e) {
      lastError = '$e';
    }
    return true;
  }

  /// The queued line, once.
  Line? takePending() {
    final p = _pending;
    _pending = null;
    return p;
  }

  static ({String ar, String latin}) _score(int n) =>
      n == 0 ? (ar: 'زيرو', latin: 'zero') : darijaNumber(n);

  /// "Ouuuh! The Lions beat Niger 5 to 1!"
  static Line resultLine(String team, String ourId, Match m) {
    final name = footballTeams[team] ?? (ar: team, latin: team);
    final home = m.homeId.isNotEmpty ? m.homeId == ourId : true;
    final us = (home ? m.homeScore : m.awayScore) ?? 0;
    final them = (home ? m.awayScore : m.homeScore) ?? 0;
    final opp = home ? m.away : m.home;
    final a = _score(us), b = _score(them);
    final lions = team == 'morocco';
    if (us > them) {
      return _l(
        'وووووه! ${name.ar} ربحو $opp، ${a.ar} ل ${b.ar}! ${lions ? 'ديما مغرب!' : 'مبروك علينا!'}',
        'Wouuuh! ${name.latin} rb7o $opp, ${a.latin} l ${b.latin}! ${lions ? 'Dima Maghrib!' : 'Mabrouk 3lina!'}',
        Emotion.happy,
        0.95,
      );
    }
    if (us == them) {
      return _l(
        '${name.ar} تعادلو مع $opp، ${a.ar} ل ${b.ar}. ماشي خايب، المرة الجاية إن شاء الله!',
        '${name.latin} t3adlo m3a $opp, ${a.latin} l ${b.latin}. Machi khayb, lmerra jaya inchallah!',
        Emotion.neutral,
        0.5,
      );
    }
    return _l(
      'أوف… ${name.ar} خسرو قدام $opp، ${a.ar} ل ${b.ar}. ماعليش، الكورة هكاك، غادي نرجعو أقوى!',
      'Ouf… ${name.latin} khesro 9eddam $opp, ${a.latin} l ${b.latin}. Ma3lich, lkoura hakak, ghadi nrj3o a9wa!',
      Emotion.sad,
      0.6,
    );
  }

  /// "Today the Lions play Gabon at 18:00!"
  static Line matchDayLine(String team, String ourId, Match m) {
    final name = footballTeams[team] ?? (ar: team, latin: team);
    final home = m.homeId.isNotEmpty ? m.homeId == ourId : true;
    final opp = home ? m.away : m.home;
    final k = m.kickoff?.toLocal();
    final hm = k == null
        ? ''
        : '${k.hour.toString().padLeft(2, '0')}:${k.minute.toString().padLeft(2, '0')}';
    return _l(
      'اليوم كاين الماتش ديال ${name.ar} مع $opp${hm.isEmpty ? '' : ' مع $hm'}! غادي نتفرجو؟',
      'Lyoum kayn lmatch dyal ${name.latin} m3a $opp${hm.isEmpty ? '' : ' m3a $hm'}! Ghadi ntferrjo?',
      Emotion.happy,
      0.8,
    );
  }
}
