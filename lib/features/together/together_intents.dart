import '../brain/fast_path.dart' show FastPath;

/// Step 6 voice commands, answered on the phone (no AI, no internet):
/// focus sessions, the other MIMO, small sums and "what can you do offline".
sealed class TogetherIntent {
  const TogetherIntent();
}

class FocusStart extends TogetherIntent {
  const FocusStart([this.work]);
  final Duration? work;
}

class FocusStop extends TogetherIntent {
  const FocusStop();
}

class FocusStatus extends TogetherIntent {
  const FocusStatus();
}

class FriendChat extends TogetherIntent {
  const FriendChat([this.script]);

  /// A [friendScripts] id, or null = any.
  final String? script;
}

class FriendWho extends TogetherIntent {
  const FriendWho();
}

class Calc extends TogetherIntent {
  const Calc(this.a, this.op, this.b);
  final double a;

  /// One of + - * /.
  final String op;
  final double b;

  double? get result => switch (op) {
    '+' => a + b,
    '-' => a - b,
    '*' => a * b,
    '/' => b == 0 ? null : a / b,
    _ => null,
  };
}

class OfflineWhat extends TogetherIntent {
  const OfflineWhat();
}

String _light(String raw) {
  var s = raw.toLowerCase();
  const indic = '٠١٢٣٤٥٦٧٨٩';
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll(indic[i], '$i');
  }
  return s
      .replaceAll(RegExp('[\u064B-\u0652\u0670\u0640]'), '')
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll(RegExp('[éèêë]'), 'e')
      .replaceAll(RegExp('[àâä]'), 'a')
      .replaceAll(RegExp('[ôö]'), 'o')
      .replaceAll(RegExp("[’'`]"), ' ')
      .replaceAll('×', ' x ')
      .replaceAll('÷', ' / ')
      .replaceAll(RegExp(r'[^a-z0-9\u0621-\u064A\s+\-*/x.,]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

class TogetherParser {
  const TogetherParser();

  static final _focus = RegExp(
    r'(?:focus|pomodoro|lpomodoro|terkiz|tterkiz|trkiz|ttrkiz|tarkiz|ttarkiz|pomodoru|bomodoro|بومودورو|تركيز|التركيز|concentration|concentrer|concentre|rkkez|rekkez|rakkez|nrkkez|nrekkez|nrkkzo|nrkzo|nrekzo|nrekkzo|نركز|نركزو|ركز)(?=\s|$)',
  );
  static final _study = RegExp(
    r'(?:^|\s)(?:bghit|baghi|bghina|yallah|yalah|aji|ajiw|3awni|3awenni|يالاه|بغيت|باغي|اجي|عاوني)\s+(?:n9ra|nqra|n9raw|nqraw|nraje3|nraj3|nrajaa|nkhdem|nkhedmo|نقرا|نراجع|نخدم|نقراو)(?=\s|$)',
  );
  static final _workWithMe = RegExp(
    r'(?:khdem|khdm|9ra|qra|خدم|قرا)\s+(?:m3aya|m3ana|معايا|معانا)(?=\s|$)',
  );
  static final _stop = RegExp(
    r'(?:^|\s)(?:w9ef|w9f|wqef|wa9ef|7bes|7bs|safi|salit|salina|sali|stop|arrete|arreter|annule|fini|termine|وقف|حبس|صافي|ساليت|سالينا)(?=\s|$)',
  );
  static final _left = RegExp(
    r'(?:ch7al ba9i|chhal ba9i|ch7al b9a|chhal b9a|ch7al baqi|ba9i ch7al|combien.*reste|il reste combien|how much time|how long|time left|شحال باقي|شحال بقا|قداش باقي|باقي شحال)',
  );

  static final _friend = RegExp(
    r'(?:sa7bek|sahbek|sa7bk|sa7ebek|s7abek|sahebek|صاحبك|صحابك|mimo (?:lakhor|l akhor|akhor|tani|lokhra|lakher)|robot (?:lakhor|akhor|tani)|ميمو (?:لاخر|الاخر|اخر|تاني)|الروبو (?:لاخر|الاخر|التاني)|ton ami|ton copain|ton pote|l autre (?:mimo|robot)|your friend|other (?:mimo|robot)|the other one)(?=\s|$)',
  );
  static final _who = RegExp(
    r'(?:^|\s)(?:fin|fayn|wach kayn|wach kain|kayn chi|chkoun|chkon|ch7al|واش كاين|فين|شكون|كاين شي|ou est|ou sont|il y a|where|is there|who)(?=\s|$)',
  );
  static final _joke = RegExp(
    r'(?:nokta|nkta|nokat|blague|joke|نكته|نكتة|ضحك)',
  );
  static final _riddle = RegExp(
    r'(?:7ajitek|7jitek|7ajita|7ajiti|devinette|riddle|لغز|حجيتك|حاجيتك)',
  );
  static final _dance = RegExp(
    r'(?:chte7|chet7o|nchet7o|chta7|ch7te|rqs|reqs|re9s|danse|dance|شطح|شطحو|رقص)',
  );
  static final _foot = RegExp(
    r'(?:koura|kora|match|foot|football|كوره|الكوره|wydad|widad|raja|mountakhab|المنتخب|الوداد|الرجا)',
  );
  static final _tea = RegExp(
    r'(?:atay|lattay|attay|tea|اتاي|the a la menthe)(?=\s|$)',
  );
  static final _greet = RegExp(
    r'(?:sallem|slem|sellem|salam|slm|salut|hello|dis bonjour|say hi|سلم|سلام)',
  );
  static final _talk = RegExp(
    r'(?:hder|hdr|tkellem|tkelem|dwi|parle|discute|talk|chat|play|joue|l3eb|l3bo|هضر|تكلم|دوي|لعب)',
  );

  static final _num = r'(-?\d+(?:[.,]\d+)?)';
  static final _calc = RegExp(
    '$_num\\s*(\\+|plus|zayd|zid|zaid|zayed|زائد|زايد|زيد|-|moins|minus|na9es|n9es|ناقص|\\*|x|fois|times|drb|darb|ضرب|f|fi|ف|في|/|sur|divise par|divided by|3la|على|9sm|قسم)\\s*$_num(?=\\s|\$)',
  );
  static final _calcAsk = RegExp(
    r'(?:^|\s)(?:ch7al|chhal|sh7al|chal|شحال|قداش|كم|combien|how much|what s|whats|what is|calcule|7seb|احسب|حسب)(?=\s|$)',
  );

  static final _offline = RegExp(
    r'(?:bla internet|bla intrnet|bla anternet|bla rizo|bla reseau|بلا انترنيت|بلا انترنت|بلا ريزو|sans internet|without internet|offline|hors ligne)',
  );
  static final _what = RegExp(
    r'(?:chno|achno|ach|wach|شنو|اشنو|اش|واش|que|quoi|what|can you)(?=\s|$)',
  );

  static final _whatIs = RegExp(
    r'(?:chno howa|chno hiya|achno howa|achno hiya|chnou howa|ach howa|ach hiya|what is|what s|whats|c est quoi|qu est ce|explique|explain|شنو هو|شنو هي|اشنو هو|اشنو هي|اش هو|اش هي|اشرح|شرح)(?=\s|$)',
  );

  static double? _d(String s) => double.tryParse(s.replaceAll(',', '.'));

  TogetherIntent? parse(String raw) {
    final t = _light(raw);
    if (t.isEmpty) return null;

    // ---- focus
    final focus = _focus.hasMatch(t);
    if (focus && _left.hasMatch(t)) return const FocusStatus();
    if (focus && _stop.hasMatch(t)) return const FocusStop();
    // "chno howa pomodoro?" is a question for the AI, not a start.
    if (focus && _whatIs.hasMatch(t)) return null;
    if (focus || _study.hasMatch(t) || _workWithMe.hasMatch(t)) {
      final d = FastPath.durationIn(raw);
      final ok = d != null && d >= const Duration(minutes: 1);
      return FocusStart(ok && d <= const Duration(hours: 2) ? d : null);
    }

    // ---- the other MIMO
    if (_friend.hasMatch(t)) {
      if (_joke.hasMatch(t)) return const FriendChat('joke');
      if (_riddle.hasMatch(t)) return const FriendChat('riddle');
      if (_dance.hasMatch(t)) return const FriendChat('dance');
      if (_foot.hasMatch(t)) return const FriendChat('football');
      if (_tea.hasMatch(t)) return const FriendChat('tea');
      if (_greet.hasMatch(t)) return const FriendChat('greet');
      if (_talk.hasMatch(t)) return const FriendChat();
      if (_who.hasMatch(t)) return const FriendWho();
      return null;
    }

    // ---- sums ("ch7al 7 f 8", "12 + 30", "شحال 9 ضرب 6")
    final m = _calc.firstMatch(t);
    if (m != null) {
      final words = t.split(' ').length;
      // "f" alone is also "in": only with a question word or a bare sum.
      if (_calcAsk.hasMatch(t) || words <= 3) {
        final a = _d(m.group(1)!), b = _d(m.group(3)!);
        final op = switch (m.group(2)!) {
          '+' || 'plus' || 'zayd' || 'zid' || 'zaid' || 'zayed' => '+',
          'زائد' || 'زايد' || 'زيد' => '+',
          '-' || 'moins' || 'minus' || 'na9es' || 'n9es' || 'ناقص' => '-',
          '/' || 'sur' || 'divise par' || 'divided by' || '3la' => '/',
          'على' || '9sm' || 'قسم' => '/',
          _ => '*',
        };
        if (a != null && b != null && a.abs() < 1e9 && b.abs() < 1e9) {
          return Calc(a, op, b);
        }
      }
    }

    // ---- "what can you do without internet?"
    if (_offline.hasMatch(t) && _what.hasMatch(t)) return const OfflineWhat();
    return null;
  }

  /// "ch7al b9a?" alone (no timer word): the focus countdown when a session
  /// runs and no kitchen timer does.
  static bool asksLeft(String raw) {
    final t = _light(raw);
    return _left.hasMatch(t) && t.split(' ').length <= 4;
  }
}
