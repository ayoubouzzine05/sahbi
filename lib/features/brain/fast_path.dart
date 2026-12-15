import '../morocco/prayer_times.dart';
import '../personality/emotion.dart';
import '../personality/personality_responses.dart';

/// Things MIMO answers at once on the phone, without the AI brain or the
/// internet (v3 §4 fast path): the time, the date and kitchen timers.
/// Stop / volume / music are already local in [CommandParser].
sealed class FastIntent {
  const FastIntent();
}

class AskTime extends FastIntent {
  const AskTime();
}

class AskDate extends FastIntent {
  const AskDate();
}

class SetTimer extends FastIntent {
  const SetTimer(this.duration);
  final Duration duration;
}

class CancelTimer extends FastIntent {
  const CancelTimer();
}

class TimerLeft extends FastIntent {
  const TimerLeft();
}

/// Moroccan pack (step 4): prayer times, Ramadan, Hijri date, proverb, old
/// word of the day — answered on the phone.
class AskPrayer extends FastIntent {
  const AskPrayer(this.prayer);

  /// Null = the next prayer.
  final Prayer? prayer;
}

class AskAllPrayers extends FastIntent {
  const AskAllPrayers();
}

class AskFtour extends FastIntent {
  const AskFtour();
}

class AskS7our extends FastIntent {
  const AskS7our();
}

class AskRamadan extends FastIntent {
  const AskRamadan();
}

class AskHijri extends FastIntent {
  const AskHijri();
}

class AskProverb extends FastIntent {
  const AskProverb();
}

class AskWord extends FastIntent {
  const AskWord();
}

/// Memory (step 5): dreams, the diary, family faces.
class AskDream extends FastIntent {
  const AskDream();
}

class AskDiary extends FastIntent {
  const AskDiary();
}

/// "chkoun ana?" / "wach 3reftini?"
class WhoAmI extends FastIntent {
  const WhoAmI();
}

/// "3a9el 3lia, ana Ayoub" / "hada khoya Amine": learn the face in front.
class RememberFace extends FastIntent {
  const RememberFace({this.name, this.relation});
  final String? name;

  /// A key of familyRelations, or null.
  final String? relation;
}

/// Relation words → familyRelations keys.
const relationWords = <String, String>{
  'mama': 'mama', 'mami': 'mama', 'ماما': 'mama', 'مامي': 'mama', //
  'mimti': 'mama', 'ميمتي': 'mama', 'maman': 'mama', 'mom': 'mama',
  'baba': 'baba', 'بابا': 'baba', 'papa': 'baba', 'dad': 'baba',
  'khoya': 'khoya', 'khouya': 'khoya', 'خويا': 'khoya', 'frere': 'khoya',
  'brother': 'khoya',
  'khti': 'khti', 'ختي': 'khti', 'soeur': 'khti', 'sister': 'khti',
  'jeddi': 'jeddi', 'جدي': 'jeddi', 'papi': 'jeddi', 'grandpa': 'jeddi',
  'jedda': 'jedda', 'جدتي': 'jedda', 'mi': 'jedda', 'مي': 'jedda',
  'mamie': 'jedda', 'grandma': 'jedda',
  '3ammi': '3ammi', 'khali': '3ammi', 'عمي': '3ammi', 'خالي': '3ammi',
  '3amti': '3amti', 'khalti': '3amti', 'عمتي': '3amti', 'خالتي': '3amti',
  'wldi': 'wld', 'ولدي': 'wld', 'bnti': 'bnt', 'بنتي': 'bnt',
  'sa7bi': 'sa7bi', 'sa7bti': 'sa7bi', 'صاحبي': 'sa7bi', 'صاحبتي': 'sa7bi',
  'rajli': 'zawj', 'mrati': 'zawj', 'راجلي': 'zawj', 'مراتي': 'zawj',
};

/// Light normalisation for this parser only: unlike [normalizeText] it keeps
/// a lone "5" as a digit ("5 d9aye9" is five minutes, not "kh d9aye9").
String _light(String raw) {
  var s = raw.toLowerCase();
  const indic = '٠١٢٣٤٥٦٧٨٩';
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll(indic[i], '$i');
  }
  s = s
      .replaceAll(RegExp('[\u064B-\u0652\u0670\u0640]'), '')
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll(RegExp('[éèêë]'), 'e')
      .replaceAll(RegExp('[àâä]'), 'a')
      .replaceAll(RegExp('[îï]'), 'i')
      .replaceAll(RegExp('[ôö]'), 'o')
      .replaceAll(RegExp('[ùûü]'), 'u')
      .replaceAll('ç', 'c')
      .replaceAll(RegExp("[’'`]"), ' ')
      .replaceAll(RegExp(r'[^a-z0-9\u0621-\u064A\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return s;
}

class FastPath {
  const FastPath();

  static const _timerWord =
      r'(?:minuteur|minuterie|minuteri|minutor|minutour|minutar|timer|taymer|tayma|مينوتير|مينوتور|مينيتور|المينوتير|المينوتور|تايمر|التايمر|عداد|العداد|chrono|compte a rebours)';
  static const _remindVerb =
      r'(?:fakarni|fakkarni|fekkerni|fkarni|fakrni|fkerni|fakarnI|3ayet lia|3ayt lia|3iyet lia|3ayet liya|3ayet li|nbehni|nabhni|nebhni|rappelle moi|rappelle-moi|previens moi|remind me|tell me|wake me|فكرني|عيط ليا|عيطلي|عيط لي|نبهني|ذكرني)';

  static final _timer = RegExp(_timerWord);
  static final _remind = RegExp(_remindVerb);
  static final _cancel = RegExp(
    r'(?:7ayed|7ayd|7yed|hayed|lghi|lgh?i|annule|annuler|arrete|cancel|stop|wqef|w9ef|w9f|7bes|7bs|حيد|لغي|الغي|وقف|حبس)',
  );
  static final _left = RegExp(
    r'(?:ch7al ba9i|chhal ba9i|sh7al ba9i|ch7al b9a|chhal b9a|ch7al baqi|combien.*reste|il reste combien|how much time|how long left|time left|remaining|شحال باقي|شحال بقا|قداش باقي|كم بقي|كم باقي)',
  );

  static final _time = RegExp(
    r'(?:(?:ch7al|chhal|sh7al|ch7l|chal|chno|achno|ach|7al|شحال|شنو|اشنو|اش|قداش|كم)\s*(?:f|fi|ف|في|فال|فل)?\s*(?:l|el|ال)?\s*(?:sa3a|sa3|sa3at|ساعه|الساعه|lwe9t|lwa9t|الوقت)(?=\s|$))|(?:quelle heure|l heure qu il est|il est quelle heure|what time|the time\b|time is it)',
  );
  static final _date = RegExp(
    r'(?:(?:chno|achno|ach|ach men|ashmen|achmen|chmen|ch7al|شنو|اشنو|اش|اشمن|اش من|شحال)\s*(?:men|mn|من)?\s*(?:nhar|nhar lyoum|l?youm|ennhar|النهار|نهار|اليوم|تاريخ|التاريخ)(?=\s|$))|(?:lyoum ch7al|lyoum chno|lyoum ach|اليوم شحال|اليوم شنو|tarikh|ttarikh|تاريخ اليوم|التاريخ)|(?:quel jour|quelle date|la date|on est quel jour|what day|what s the date|whats the date|today s date|what is the date)',
  );

  static const _numbers = <String, int>{
    'wa7d': 1, 'wahd': 1, 'wa7ed': 1, 'wahed': 1, 'we7da': 1, 'wa7da': 1, //
    'واحد': 1, 'وحده': 1, 'un': 1, 'une': 1, 'one': 1, 'a': 1, 'an': 1,
    'jouj': 2, 'jooj': 2, 'joj': 2, 'zouj': 2, 'zoj': 2, 'جوج': 2,
    'زوج': 2, 'deux': 2, 'two': 2,
    'tlata': 3, 'tlat': 3, 'tlate': 3, 'تلاته': 3, 'ثلاثه': 3, 'trois': 3,
    'three': 3,
    'rb3a': 4, 'reb3a': 4, 'rab3a': 4, 'arb3a': 4, 'ربعه': 4, 'اربعه': 4,
    'quatre': 4, 'four': 4,
    'khamsa': 5, 'khmsa': 5, '5amsa': 5, 'خمسه': 5, 'cinq': 5, 'five': 5,
    'stta': 6, 'setta': 6, 'sta': 6, 'سته': 6, 'six': 6,
    'sb3a': 7, 'seb3a': 7, 'saba3a': 7, 'سبعه': 7, 'sept': 7, 'seven': 7,
    'tmnya': 8, 'tmenya': 8, 'tmanya': 8, 'تمنيه': 8, 'ثمانيه': 8, 'huit': 8,
    'eight': 8,
    'ts3oud': 9, 'tes3oud': 9, 'tsa3od': 9, 'تسعود': 9, 'تسعه': 9,
    'neuf': 9, 'nine': 9,
    '3achra': 10, '3ashra': 10, '3chra': 10, 'عشره': 10, 'dix': 10, 'ten': 10,
    '7dach': 11, 'حداش': 11, 'onze': 11, 'eleven': 11,
    'tnach': 12, 'طناش': 12, 'douze': 12, 'twelve': 12,
    'khmstach': 15, 'khamstach': 15, 'خمسطاش': 15, 'quinze': 15,
    'fifteen': 15,
    '3chrin': 20, '3echrin': 20, '3ichrin': 20, 'عشرين': 20, 'vingt': 20,
    'twenty': 20,
    'tlatin': 30, 'tlatine': 30, 'تلاتين': 30, 'ثلاثين': 30, 'trente': 30,
    'thirty': 30,
    'arb3in': 40, 'rb3in': 40, 'ربعين': 40, 'quarante': 40, 'forty': 40,
    'khamsin': 50, 'خمسين': 50, 'cinquante': 50, 'fifty': 50,
  };

  static const _sec =
      r'(?:tanya|tania|thanya|tawani|twani|seconde|secondes|second|seconds|sec|secs|s|ثانيه|ثواني|تانيه|تواني)';
  static const _min =
      r'(?:d9i9a|d9i9at|d9a9i|d9aye9|d9ay9|dqiqa|dqayeq|d9i9tin|minute|minutes|min|mins|mn|دقيقه|دقايق|دقائق|دقيقتين|دقيقات)';
  static const _hour =
      r'(?:sa3a|sa3at|sa3tin|swaye3|heure|heures|hour|hours|h|ساعه|ساعات|ساعتين|سوايع)';

  static final _durNum = RegExp(
    '(\\d{1,3}|[a-z0-9\u0621-\u064A]+)\\s*(?:dyal\\s+|d\\s+|ديال\\s+|de\\s+)?($_sec|$_min|$_hour)(?=\\s|\$)',
  );

  /// Parses a duration in Darija, French, English or Arabic.
  static Duration? durationIn(String text) {
    final t = _light(text);
    if (RegExp(
          r'(?:rbe3|rob3|rba3|ربع|quart d heure|quarter of an hour|quarter hour)',
        ).hasMatch(t) &&
        RegExp(r'(?:sa3a|ساعه|heure|hour|quart d heure)').hasMatch(t) &&
        !_durNum.hasMatch(
          t.replaceAll(RegExp(r'(?:rbe3|rob3|rba3|ربع)\s*(?:sa3a|ساعه)'), ''),
        )) {
      return const Duration(minutes: 15);
    }
    if (RegExp(
      r'(?:nss|nos|ness|نص|نصف)\s*(?:sa3a|ساعه)|demi heure|demi-heure|half an hour|half hour',
    ).hasMatch(t)) {
      return const Duration(minutes: 30);
    }
    var total = Duration.zero;
    for (final m in _durNum.allMatches(t)) {
      final w = m.group(1)!;
      final n = int.tryParse(w) ?? _numbers[w];
      final unit = m.group(2)!;
      final isSec = RegExp('^$_sec\$').hasMatch(unit);
      final isHour = RegExp('^$_hour\$').hasMatch(unit);
      // Duals: "d9i9tin", "sa3tin", "دقيقتين", "ساعتين" = 2.
      final dual = RegExp(r'(?:tin|تين)$').hasMatch(unit);
      final c = n ?? (dual ? 2 : null);
      if (c == null) continue;
      total += isSec
          ? Duration(seconds: c)
          : isHour
          ? Duration(hours: c)
          : Duration(minutes: c);
    }
    if (total > Duration.zero) return total;
    // A unit alone: "d9i9a", "une minute", "sa3a", "دقيقتين".
    if (RegExp(r'(?:^|\s)(?:d9i9tin|دقيقتين)(?:\s|$)').hasMatch(t)) {
      return const Duration(minutes: 2);
    }
    if (RegExp(r'(?:^|\s)(?:sa3tin|ساعتين)(?:\s|$)').hasMatch(t)) {
      return const Duration(hours: 2);
    }
    if (RegExp(
      r'(?:^|\s)(?:d9i9a|دقيقه|une minute|a minute|one minute)(?:\s|$)',
    ).hasMatch(t)) {
      return const Duration(minutes: 1);
    }
    if (RegExp(r'(?:^|\s)(?:une heure|an hour|one hour)(?:\s|$)').hasMatch(t)) {
      return const Duration(hours: 1);
    }
    return null;
  }

  static const _pre = r'(?:^|\s)(?:l|f|fl|ل|لل|ف|فال|فل|ب|بال)?';
  static const _post = r'(?=\s|$)';
  static final _askWhen = RegExp(
    r'(?:fo9ach|fu9ach|foqach|f9ach|w9tach|wqtach|we9tach|wa9tach|imta|imata|emta|mta|ch7al|chhal|sh7al|ba9i|فوقاش|وقتاش|امتى|امتا|ايمتى|شحال|قداش|باقي|quelle heure|a quelle heure|quand|when|what time)',
  );
  static final _adhan = RegExp(
    '$_pre(?:s|ss)?(?:wdan|wden|adan|adhan|wdden|adden|wdden|sla|salat|sala|slat|الاذان|اذان|الوذان|وذان|ذان|وذن|اذن|صلاه|الصلاه|priere|prayer)$_post',
  );
  static final _prayerNames = <Prayer, RegExp>{
    Prayer.fajr: RegExp('$_pre(?:fjer|fajr|fejr|sob7|الفجر|فجر|الصبح)$_post'),
    Prayer.dhuhr: RegExp(
      '$_pre(?:dhor|dohr|duhr|dhuhr|ddhor|ddohr|tohr|الظهر|الضهر|ظهر|ضهر)$_post',
    ),
    Prayer.asr: RegExp('$_pre(?:3asr|3sr|asr|العصر|عصر)$_post'),
    Prayer.maghrib: RegExp('$_pre(?:maghrib|maghreb|mghrib|المغرب|مغرب)$_post'),
    Prayer.isha: RegExp('$_pre(?:3cha|3icha|isha|العشا|عشا|العشاء|عشاء)$_post'),
  };
  static final _allPrayers = RegExp(
    r'(?:(?:mwa9it|mawa9it|mwaqit|awqat|aw9at|lw9at|مواقيت|اوقات|المواقيت|الاوقات)\s*(?:d|dyal|ديال)?\s*(?:s?salat|sla|الصلاه|صلاه|الصلوات))|horaires? (?:de |des )?prieres?|prayer times',
  );
  static final _nextPrayer = RegExp(
    r'(?:(?:salat|sla|الصلاه|صلاه|wdan|adan|الاذان|lwdan|الوذان)\s*(?:l|ال)?\s*(?:jaya|ljaya|الجايه|جايه|jayia))|prochaine priere|next prayer|(?:(?:ch7al|chhal|شحال|قداش)\s*(?:ba9i|باقي)\s*(?:l|ل|لل)?\s*(?:salat|sla|الصلاه|صلاه|wdan|adan|الاذان|lwdan|الوذان|لوذان|ladan))',
  );
  static final _ftour = RegExp(
    '$_pre(?:ftour|ftor|iftar|الفطور|فطور|الافطار|افطار)$_post',
  );
  static final _s7our = RegExp(
    '$_pre(?:s7our|s7or|sahour|suhoor|imsak|السحور|سحور|الامساك|امساك)$_post',
  );
  static final _ramadan = RegExp(r'(?:ramadan|ramdan|رمضان)');
  static final _hijri = RegExp(
    r'(?:hijri|lhijri|الهجري|هجري|hegire|islamic date)|(?:(?:chhar|chher|شهر|الشهر)\s*(?:l3arbi|3arbi|العربي|عربي))',
  );
  static final _proverb = RegExp(
    '$_pre(?:mtel|mthel|mtal|amthal|متل|مثل|المثل|المتل|امثال|الامثال|proverbe|proverb|dicton)$_post',
  );
  static final _word = RegExp(
    r'(?:(?:kelma|kelmat|الكلمه|كلمه)\s*(?:d|dyal|ديال|د)?\s*(?:lyoum|lyom|l?youm|اليوم|ليوم))|mot du jour|word of the day',
  );

  /// Moroccan pack questions (null = none).
  // ---- memory (step 5)
  static final _dreamWord = RegExp(
    r'(?:7lamti|7lemti|7lmti|7lamt|حلمتي|حلمت|l7olm|l7lem|الحلم|7olm|حلم|reve|rever|dream|dreamt|dreamed)(?=\s|$)',
  );
  static final _dreamAsk = RegExp(
    r'(?:^|\s)(?:chno|achno|ach|wach|b ach|bach|chi|شنو|اشنو|اش|واش|باش|شي|3awed|3awd|عاود|7ki|7ky|حكي|احكي|qu|quoi|what|did you|tu as|as tu|have you)(?=\s|$)',
  );
  static final _diary = RegExp(
    r'(?:(?:chno|achno|ach|شنو|اشنو|اش)\s+(?:drna|derna|dirna|درنا|dra|w9e3|wqe3|وقع|درا)\s+(?:lyoum|lyouma|l?youm|اليوم))|(?:nharna|نهارنا|nhar dyalna|journal|diary|notre journee|ma journee|our day|my day)|(?:(?:3awed|3awd|عاود|7ki|7ky|حكي|احكي|tell me about)\s+(?:lia|liya|ليا|li)?\s*(?:3la|على)?\s*(?:nhar|نهار|today|lyoum|اليوم)(?=\s|$))',
  );
  static final _whoAmI = RegExp(
    r'(?:(?:chkoun|chkon|chkun|chkoune|شكون|شكون)\s+(?:ana|انا)(?=\s|$))|(?:(?:wach|واش)\s+(?:3reftini|3raftini|3arfni|3arefni|kat3rafni|kat3refni|kat3arfni|عرفتيني|عارفني|كتعرفني)(?=\s|$))|(?:^(?:3reftini|عرفتيني)(?=\s|$))|(?:qui suis je|tu me reconnais|tu sais qui je suis|who am i|do you know me|do you recognize me|do you recognise me)',
  );
  static final _rememberMe = RegExp(
    r'(?:(?:3[q9]el|3a[q9]el|t3a[q9]el|tfekker|tfker|tfkker|7fed|7fd|عقل|تعقل|تفكر|حفظ)\s+(?:3lia|3liya|3liyya|3la wjhi|3la wjh|wjhi|عليا|عليه|على وجهي|وجهي))|(?:souviens toi de moi|rappelle toi de moi|retiens mon visage|souviens toi de mon visage|remember me|remember my face|learn my face)',
  );
  static final _rememberThis = RegExp(
    r'(?:3[q9]el|3a[q9]el|t3a[q9]el|7fed|عقل|تعقل|حفظ)\s+(?:3la|على)\s+(\S+)',
  );
  static const _thisWords = {'hada', 'hadi', 'هادا', 'هادي', 'هذا', 'هذه'};
  static final _thisIs = RegExp(
    r'^(?:hada|hadi|هادا|هادي|هذا|هذه|c est|voici|this is)\s+(\S+)(?:\s+(\S+))?$',
  );
  static final _nameAfter = RegExp(
    r'(?:^|\s)(?:ana|ana smiti|smiti|smiyti|انا|سميتي|je suis|je m appelle|moi c est|i am|i m|my name is|im)\s+(\S+)',
  );
  static const _notNames = {
    'hna',
    'هنا',
    'mzyan',
    'bikhir',
    'labas',
    'هو',
    'hiya',
    'howa',
    'nta',
    'nti',
    'here',
    'fine',
    'ok',
    'wakha',
    'b',
    'f',
    'm3ak',
    'معاك',
    'smiti',
    'سميتي',
    'ana',
    'انا',
    'ghadi',
    'baghi',
    'bghit',
    'kan',
    'لي',
  };

  static String? _cleanName(String? w) {
    if (w == null) return null;
    final n = w.trim();
    if (n.isEmpty || n.length > 24 || _notNames.contains(n)) return null;
    if (RegExp(r'^[0-9]+$').hasMatch(n)) return null;
    return RegExp(r'^[a-z]').hasMatch(n)
        ? '${n[0].toUpperCase()}${n.substring(1)}'
        : n;
  }

  /// Memory intents (dreams, diary, faces), or null.
  FastIntent? memory(String raw) {
    final t = _light(raw);
    if (t.isEmpty) return null;
    if (_whoAmI.hasMatch(t)) return const WhoAmI();
    final me = _rememberMe.hasMatch(t);
    final rt = _rememberThis.firstMatch(t)?.group(1);
    final thisOne =
        rt != null &&
        (_thisWords.contains(rt) || relationWords.containsKey(rt));
    if (me || thisOne) {
      String? rel;
      String? name;
      final words = t.split(' ');
      for (var i = 0; i < words.length; i++) {
        final r = relationWords[words[i]];
        if (r != null) {
          rel = r;
          if (i + 1 < words.length) name = _cleanName(words[i + 1]);
          break;
        }
      }
      name ??= _cleanName(_nameAfter.firstMatch(t)?.group(1));
      return RememberFace(name: name, relation: me && rel == null ? 'me' : rel);
    }
    final ti = _thisIs.firstMatch(t);
    if (ti != null) {
      final rel = relationWords[ti.group(1)!];
      if (rel != null) {
        return RememberFace(name: _cleanName(ti.group(2)), relation: rel);
      }
    }
    if (_diary.hasMatch(t)) return const AskDiary();
    if (_dreamWord.hasMatch(t) &&
        (_dreamAsk.hasMatch(t) || t.split(' ').length <= 3)) {
      return const AskDream();
    }
    return null;
  }

  FastIntent? _morocco(String t) {
    if (_word.hasMatch(t)) return const AskWord();
    if (_proverb.hasMatch(t)) return const AskProverb();
    if (_hijri.hasMatch(t)) return const AskHijri();
    if (_allPrayers.hasMatch(t)) return const AskAllPrayers();
    if (_nextPrayer.hasMatch(t)) return const AskPrayer(null);
    final when = _askWhen.hasMatch(t);
    if (when && _s7our.hasMatch(t)) return const AskS7our();
    if (when && _ftour.hasMatch(t)) return const AskFtour();
    if (when && _ramadan.hasMatch(t)) return const AskRamadan();
    final adhan = _adhan.hasMatch(t);
    for (final e in _prayerNames.entries) {
      if (!e.value.hasMatch(t)) continue;
      // "l3cha" is also dinner: Isha only with a prayer word.
      if (e.key == Prayer.isha ? adhan : (adhan || when)) {
        return AskPrayer(e.key);
      }
    }
    return null;
  }

  FastIntent? parse(String raw) {
    final t = _light(raw);
    if (t.isEmpty) return null;
    final timerWord = _timer.hasMatch(t);
    if (timerWord && _cancel.hasMatch(t)) return const CancelTimer();
    if (timerWord && _left.hasMatch(t)) return const TimerLeft();
    if (timerWord || _remind.hasMatch(t)) {
      final d = durationIn(raw);
      if (d != null && d <= const Duration(hours: 24)) {
        // "fakarni mn b3d 10 d9aye9", "minuteur 5 min", "مينوتير ديال ربع ساعة"
        if (timerWord ||
            RegExp(
              r'(?:mn b3d|men b3d|mn ba3d|mn daba|men daba|من بعد|من دابا|من هنا|dans|in)(?=\s|$)',
            ).hasMatch(t)) {
          return SetTimer(d);
        }
      }
    }
    // Moroccan pack (before "ch7al ba9i…": "ch7al ba9i l lmaghrib").
    if (!timerWord && !_time.hasMatch(t)) {
      final m = _morocco(t);
      if (m != null) return m;
    }
    if (!timerWord && _left.hasMatch(t) && t.split(' ').length <= 4) {
      return const TimerLeft();
    }
    if (_time.hasMatch(t) && !timerWord) return const AskTime();
    if (_date.hasMatch(t)) return const AskDate();
    if (!timerWord) return memory(raw);
    return null;
  }
}

// ---------------------------------------------------------------- lines ---

const _hoursAr = [
  'طناش', 'الوحدة', 'جوج', 'تلاتة', 'ربعة', 'خمسة', 'ستة', 'سبعة', //
  'تمنية', 'تسعود', 'عشرة', 'حداش',
];
const _hoursLatin = [
  'tnach', 'lwe7da', 'jouj', 'tlata', 'rb3a', 'khamsa', 'setta', 'seb3a', //
  'tmnya', 'ts3oud', '3achra', '7dach',
];

/// Darija number words 1..31 (Arabic script, then Latin).
const _numAr = [
  '', 'واحد', 'جوج', 'تلاتة', 'ربعة', 'خمسة', 'ستة', 'سبعة', 'تمنية', //
  'تسعود', 'عشرة', 'حداش', 'طناش', 'تلطاش', 'ربعطاش', 'خمسطاش', 'سطاش',
  'سبعطاش', 'تمنطاش', 'تسعطاش', 'عشرين', 'واحد وعشرين', 'تنين وعشرين',
  'تلاتة وعشرين', 'ربعة وعشرين', 'خمسة وعشرين', 'ستة وعشرين',
  'سبعة وعشرين', 'تمنية وعشرين', 'تسعود وعشرين', 'تلاتين', 'واحد وتلاتين',
];
const _numLatin = [
  '', 'wa7d', 'jouj', 'tlata', 'rb3a', 'khamsa', 'setta', 'seb3a', //
  'tmnya', 'ts3oud', '3achra', '7dach', 'tnach', 'tlettach', 'rb3tach',
  'khmstach', 'settach', 'sb3tach', 'tmentach', 'ts3tach', '3chrin',
  'wa7d w 3chrin', 'tnin w 3chrin', 'tlata w 3chrin', 'rb3a w 3chrin',
  'khamsa w 3chrin', 'setta w 3chrin', 'seb3a w 3chrin', 'tmnya w 3chrin',
  'ts3oud w 3chrin', 'tlatin', 'wa7d w tlatin',
];

/// Darija days, Monday = 1 (DateTime.weekday).
const _daysAr = [
  '',
  'التنين',
  'التلات',
  'لاربع',
  'الخميس',
  'الجمعة',
  'السبت',
  'الحد',
];
const _daysLatin = [
  '',
  'tnin',
  'tlat',
  'larb3',
  'lkhmis',
  'jjem3a',
  'ssebt',
  'l7ed',
];
const _daysMsa = [
  '',
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];
const _daysFr = [
  '',
  'lundi',
  'mardi',
  'mercredi',
  'jeudi',
  'vendredi',
  'samedi',
  'dimanche',
];
const _daysEn = [
  '',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// Moroccan month names (Arabic script and Latin).
const _monthsAr = [
  '', 'يناير', 'فبراير', 'مارس', 'أبريل', 'ماي', 'يونيو', 'يوليوز', //
  'غشت', 'شتنبر', 'أكتوبر', 'نونبر', 'دجنبر',
];
const _monthsLatin = [
  '', 'yanayer', 'febrayer', 'mars', 'abril', 'may', 'younyou', //
  'youlyouz', 'ghocht', 'chtenber', 'oktober', 'nonber', 'dojanber',
];
const _monthsMsa = [
  '', 'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', //
  'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];
const _monthsFr = [
  '', 'janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', //
  'août', 'septembre', 'octobre', 'novembre', 'décembre',
];
const _monthsEn = [
  '', 'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

String _two(int n) => n.toString().padLeft(2, '0');

/// Darija number words 1..31 (digits beyond).
({String ar, String latin}) darijaNumber(int n) => n >= 1 && n < 32
    ? (ar: _numAr[n], latin: _numLatin[n])
    : (ar: '$n', latin: '$n');

/// Darija day names, Monday = 1.
({String ar, String latin}) darijaWeekday(int weekday) =>
    (ar: _daysAr[weekday], latin: _daysLatin[weekday]);

/// "تلاتة ونص وقسم د العشية" — the Moroccan way (5-minute "qsam" steps).
({String ar, String latin, bool approx}) darijaClock(DateTime t) {
  var h = t.hour;
  final m5 = ((t.minute + 2) ~/ 5) * 5; // nearest 5 minutes
  final approx = t.minute % 5 != 0;
  var mm = m5;
  if (mm == 60) {
    mm = 0;
    h = (h + 1) % 24;
  }
  // From 40 minutes on: "next hour minus …" ("ربعة غير ربع").
  final next = mm >= 40;
  final hh = next ? (h + 1) % 24 : h;
  final ar = _hoursAr[hh % 12];
  final la = _hoursLatin[hh % 12];
  final (minAr, minLa) = switch (mm) {
    0 => ('', ''),
    5 => (' وقسم', ' w 9sem'),
    10 => (' وعشرة', ' w 3achra'),
    15 => (' وربع', ' w rbe3'),
    20 => (' وتلت', ' w tolt'),
    25 => (' ونص غير قسم', ' w nss ghir 9sem'),
    30 => (' ونص', ' w nss'),
    35 => (' ونص وقسم', ' w nss w 9sem'),
    40 => (' غير تلت', ' ghir tolt'),
    45 => (' غير ربع', ' ghir rbe3'),
    50 => (' غير عشرة', ' ghir 3achra'),
    _ => (' غير قسم', ' ghir 9sem'),
  };
  final (partAr, partLa) = switch (hh) {
    >= 5 && < 12 => ('د الصباح', 'dyal sba7'),
    >= 12 && < 14 => ('د النهار', 'dyal nhar'),
    >= 14 && < 19 => ('د العشية', 'dyal l3chiya'),
    _ => ('د الليل', 'dyal lil'),
  };
  return (ar: '$ar$minAr $partAr', latin: '$la$minLa $partLa', approx: approx);
}

class FastLines {
  const FastLines._();

  static Line time(DateTime t) {
    final c = darijaClock(t);
    final hm = '${_two(t.hour)}:${_two(t.minute)}';
    final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return Line(
      darijaAr: '⏰ $hm — دابا ${c.ar}${c.approx ? ' تقريبا' : ''}',
      darijaLatin: '⏰ $hm — daba ${c.latin}${c.approx ? ' ta9riban' : ''}',
      msa: '⏰ الساعة الآن $hm',
      fr: '⏰ Il est ${t.hour} h ${_two(t.minute)}.',
      en: "⏰ It's $h12:${_two(t.minute)} ${t.hour < 12 ? 'AM' : 'PM'}.",
      emotion: Emotion.happy,
      intensity: 0.4,
      ttsDarija: 'الساعة دابا ${c.ar}${c.approx ? ' تقريبا' : ''}',
    );
  }

  static Line date(DateTime t) {
    final wd = t.weekday;
    return Line(
      darijaAr:
          '📅 اليوم ${_daysAr[wd]} ${t.day} ${_monthsAr[t.month]} ${t.year}',
      darijaLatin:
          '📅 lyoum ${_daysLatin[wd]} ${t.day} ${_monthsLatin[t.month]} ${t.year}',
      msa: '📅 اليوم ${_daysMsa[wd]} ${t.day} ${_monthsMsa[t.month]} ${t.year}',
      fr: "📅 Aujourd'hui, c'est ${_daysFr[wd]} ${t.day} ${_monthsFr[t.month]} ${t.year}.",
      en: '📅 Today is ${_daysEn[wd]}, ${t.day} ${_monthsEn[t.month]} ${t.year}.',
      emotion: Emotion.happy,
      intensity: 0.4,
      ttsDarija: 'اليوم ${_daysAr[wd]}، ${_numAr[t.day]} ${_monthsAr[t.month]}',
    );
  }

  /// "5 دقايق", "ربع ساعة", "ساعة ونص"… (Arabic script, Latin, fr, en, msa).
  static ({String ar, String latin, String fr, String en, String msa}) duration(
    Duration d,
  ) {
    final s = d.inSeconds;
    if (s < 60) {
      final n = s < 32 ? _numAr[s] : '$s';
      final nl = s < 32 ? _numLatin[s] : '$s';
      return (
        ar: s == 1 ? 'تانية' : '$n تواني',
        latin: s == 1 ? 'tanya' : '$nl tawani',
        fr: '$s seconde${s > 1 ? 's' : ''}',
        en: '$s second${s > 1 ? 's' : ''}',
        msa: '$s ثانية',
      );
    }
    final mins = (s / 60).round();
    if (mins == 15) {
      return (
        ar: 'ربع ساعة',
        latin: 'rbe3 sa3a',
        fr: "un quart d'heure",
        en: 'a quarter of an hour',
        msa: 'ربع ساعة',
      );
    }
    if (mins == 30) {
      return (
        ar: 'نص ساعة',
        latin: 'nss sa3a',
        fr: 'une demi-heure',
        en: 'half an hour',
        msa: 'نصف ساعة',
      );
    }
    if (mins % 60 == 0) {
      final h = mins ~/ 60;
      return (
        ar: h == 1
            ? 'ساعة'
            : h == 2
            ? 'ساعتين'
            : '${h < 32 ? _numAr[h] : '$h'} سوايع',
        latin: h == 1
            ? 'sa3a'
            : h == 2
            ? 'sa3tin'
            : '${h < 32 ? _numLatin[h] : '$h'} swaye3',
        fr: '$h heure${h > 1 ? 's' : ''}',
        en: '$h hour${h > 1 ? 's' : ''}',
        msa: '$h ساعة',
      );
    }
    if (mins == 90) {
      return (
        ar: 'ساعة ونص',
        latin: 'sa3a w nss',
        fr: 'une heure et demie',
        en: 'an hour and a half',
        msa: 'ساعة ونصف',
      );
    }
    final n = mins < 32 ? _numAr[mins] : '$mins';
    final nl = mins < 32 ? _numLatin[mins] : '$mins';
    return (
      ar: mins == 1
          ? 'دقيقة'
          : mins == 2
          ? 'دقيقتين'
          : mins <= 10
          ? '$n دقايق'
          : '$n دقيقة',
      latin: mins == 1
          ? 'd9i9a'
          : mins == 2
          ? 'd9i9tin'
          : mins <= 10
          ? '$nl d9aye9'
          : '$nl d9i9a',
      fr: '$mins minute${mins > 1 ? 's' : ''}',
      en: '$mins minute${mins > 1 ? 's' : ''}',
      msa: '$mins دقيقة',
    );
  }

  /// "05:00" / "1:30:00": the countdown shown on screen.
  static String clock(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  static Line timerSet(Duration d) {
    final w = duration(d);
    final c = clock(d);
    return Line(
      darijaAr:
          'واخا! درت ليك مينوتير ديال ${w.ar} (⏱ $c)، ملي يسالي نعيط ليك ⏳',
      darijaLatin:
          'wakha! dert lik minuteur dyal ${w.latin} (⏱ $c), mli ysali n3ayet lik ⏳',
      msa: 'حسنا، ضبطت مؤقتا لمدة ${w.msa} (⏱ $c) ⏳',
      fr: "C'est parti : minuteur de ${w.fr} (⏱ $c). Je t'appelle quand c'est fini ⏳",
      en: "Done: a ${w.en} timer (⏱ $c). I'll call you when it's over ⏳",
      emotion: Emotion.happy,
      intensity: 0.5,
      // Spoken without the digits.
      ttsDarija: 'واخا! درت ليك مينوتير ديال ${w.ar}، ملي يسالي نعيط ليك',
    );
  }

  static Line timerDone(Duration d) {
    final w = duration(d);
    return Line(
      darijaAr: '⏰ سالا المينوتير ديال ${w.ar}! يالاه أ صاحبي!',
      darijaLatin: '⏰ sala l-minuteur dyal ${w.latin}! yallah a sahbi!',
      msa: '⏰ انتهى المؤقت (${w.msa})!',
      fr: '⏰ Le minuteur de ${w.fr} est terminé !',
      en: '⏰ Your ${w.en} timer is done!',
      emotion: Emotion.surprised,
      intensity: 0.9,
    );
  }

  static Line timerLeft(Duration? left) {
    if (left == null) return noTimer;
    final w = duration(
      left.inSeconds >= 60
          ? Duration(minutes: (left.inSeconds / 60).ceil())
          : left,
    );
    return Line(
      darijaAr: 'باقي ${w.ar} ⏳',
      darijaLatin: 'ba9i ${w.latin} ⏳',
      msa: 'بقي ${w.msa} ⏳',
      fr: 'Il reste ${w.fr} ⏳',
      en: '${w.en} left ⏳',
      emotion: Emotion.curious,
      intensity: 0.4,
    );
  }

  static const timerCancelled = Line(
    darijaAr: 'صافي، حيدت المينوتير.',
    darijaLatin: 'safi, 7ayedt l-minuteur.',
    msa: 'حسنا، ألغيت المؤقت.',
    fr: "C'est bon, j'ai annulé le minuteur.",
    en: 'OK, timer cancelled.',
    emotion: Emotion.neutral,
    intensity: 0.4,
  );

  static const noTimer = Line(
    darijaAr: 'ماكاين حتى مينوتير دابا.',
    darijaLatin: 'makayn 7ta minuteur daba.',
    msa: 'لا يوجد أي مؤقت الآن.',
    fr: "Il n'y a aucun minuteur en cours.",
    en: 'There is no timer running.',
    emotion: Emotion.neutral,
    intensity: 0.3,
  );
}
