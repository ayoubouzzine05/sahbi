import '../brain/fast_path.dart';
import '../personality/emotion.dart';
import '../personality/personality_responses.dart';
import 'amthal.dart';
import 'cities.dart';
import 'hijri.dart';
import 'kelma.dart';
import 'prayer_times.dart';

/// A Moroccan holiday or religious day.
class MoroccoEvent {
  const MoroccoEvent(this.id, this.line);
  final String id;
  final Line line;
}

Line _l(
  String ar,
  String latin, {
  String? fr,
  String? en,
  String? msa,
  Emotion emotion = Emotion.happy,
  double intensity = 0.6,
}) => Line(
  darijaAr: ar,
  darijaLatin: latin,
  msa: msa ?? ar,
  fr: fr ?? latin,
  en: en ?? latin,
  emotion: emotion,
  intensity: intensity,
);

/// Prayer names (Darija, as people say them).
const prayerAr = {
  Prayer.fajr: 'الفجر',
  Prayer.sunrise: 'الشروق',
  Prayer.dhuhr: 'الضهر',
  Prayer.asr: 'العصر',
  Prayer.maghrib: 'المغرب',
  Prayer.isha: 'العشا',
};
const prayerLatin = {
  Prayer.fajr: 'lfjer',
  Prayer.sunrise: 'chrou9',
  Prayer.dhuhr: 'ddhor',
  Prayer.asr: 'l3asr',
  Prayer.maghrib: 'lmaghrib',
  Prayer.isha: 'l3cha',
};

String _hm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// MIMO's Moroccan calendar (roadmap step 4): prayer times for the user's
/// city, the Hijri date (Moroccan sighting), Ramadan (ftour / s7our),
/// holidays, the proverb and the old word of the day. All on the phone.
class MoroccoDay {
  MoroccoDay({
    required this.cityId,
    required this.hijriOffset,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final String Function() cityId;
  final int Function() hijriOffset;
  final DateTime Function() _clock;

  DateTime get now => _clock();
  MoroccoCity get city => cityById(cityId());

  final Map<String, PrayerDay> _days = {};

  /// Prayer times of the local calendar day of [t] (local DateTimes).
  Map<Prayer, DateTime> prayers([DateTime? t]) {
    final d = t ?? now;
    final c = city;
    final key = '${c.id}-${d.year}-${d.month}-${d.day}';
    final day = _days[key] ??= PrayerTimes.compute(d, c.lat, c.lng);
    if (_days.length > 8) _days.remove(_days.keys.first);
    return {for (final e in day.times.entries) e.key: e.value.toLocal()};
  }

  HijriDate hijri([DateTime? t]) {
    final d = t ?? now;
    // After maghrib the Hijri day has not changed in daily speech: keep
    // the civil day (Moroccans say the new month "starts tomorrow").
    return Hijri.of(d, offset: hijriOffset());
  }

  bool get isRamadan => hijri().month == 9;

  /// Imsak (end of s7our): 10 minutes before Fajr, as on Moroccan
  /// timetables.
  DateTime imsak([DateTime? t]) =>
      prayers(t)[Prayer.fajr]!.subtract(const Duration(minutes: 10));

  /// The next prayer after [t] (tomorrow's Fajr after Isha). Sunrise is
  /// skipped.
  (Prayer, DateTime) nextPrayer([DateTime? t]) {
    final n = t ?? now;
    final today = prayers(n);
    for (final p in const [
      Prayer.fajr,
      Prayer.dhuhr,
      Prayer.asr,
      Prayer.maghrib,
      Prayer.isha,
    ]) {
      if (today[p]!.isAfter(n)) return (p, today[p]!);
    }
    final tomorrow = prayers(n.add(const Duration(days: 1)));
    return (Prayer.fajr, tomorrow[Prayer.fajr]!);
  }

  /// Days until 1 Ramadan (0 = today is in Ramadan).
  int daysToRamadan([DateTime? t]) {
    final n = t ?? now;
    var d = DateTime(n.year, n.month, n.day);
    for (var i = 0; i < 400; i++) {
      if (Hijri.of(d, offset: hijriOffset()).month == 9) return i;
      d = d.add(const Duration(days: 1));
    }
    return -1;
  }

  /// Today's holiday / religious day, if any.
  MoroccoEvent? event([DateTime? t]) {
    final n = t ?? now;
    final h = hijri(n);
    final hk = '${h.month}-${h.day}';
    final rel = _religious[hk];
    if (rel != null) return rel;
    return _national['${n.month}-${n.day}'];
  }

  /// Stable "of the day" index for [n] items.
  int _dayIndex(int n, [DateTime? t]) {
    final d = t ?? now;
    final days = DateTime.utc(
      d.year,
      d.month,
      d.day,
    ).difference(DateTime.utc(2026)).inDays;
    return days % n;
  }

  Mtel mtelOfDay([DateTime? t]) => amthal[_dayIndex(amthal.length, t)];
  Kelma kelmaOfDay([DateTime? t]) => kelmat[_dayIndex(kelmat.length, t)];

  /// One line for the AI's app state.
  String appState([DateTime? t]) {
    final n = t ?? now;
    final h = hijri(n);
    final (p, at) = nextPrayer(n);
    final parts = <String>[
      'city ${city.latin}',
      'hijri ${h.day} ${Hijri.monthsEn[h.month]} ${h.year}',
      'next prayer ${p.name} at ${_hm(at)}',
    ];
    if (h.month == 9) {
      final pr = prayers(n);
      final fasting = n.isAfter(imsak(n)) && n.isBefore(pr[Prayer.maghrib]!);
      parts.add(
        'RAMADAN day ${h.day} (ftour ${_hm(pr[Prayer.maghrib]!)}, '
        's7our ends ${_hm(imsak(n))}${fasting ? ', fasting time now' : ', after ftour'})',
      );
    }
    final e = event(n);
    if (e != null) parts.add('today: ${e.id}');
    return parts.join('; ');
  }

  // ------------------------------------------------------------ answers

  /// "fo9ach l3asr?" → the time of [p] today (or tomorrow if passed).
  Line prayerTime(Prayer p, [DateTime? t]) {
    final n = t ?? now;
    var at = prayers(n)[p]!;
    var tomorrow = false;
    if (at.isBefore(n.subtract(const Duration(minutes: 1)))) {
      at = prayers(n.add(const Duration(days: 1)))[p]!;
      tomorrow = true;
    }
    final c = darijaClock(at);
    final left = FastLines.duration(at.difference(n));
    final when = tomorrow ? 'غدا ' : '';
    final whenL = tomorrow ? 'ghedda ' : '';
    final city = this.city;
    final soon = !tomorrow && at.difference(n) < const Duration(hours: 3);
    return _l(
      '${prayerAr[p]} $when'
          'فـ${city.ar} مع ${c.ar}، ${_hm(at)}'
          '${soon ? '، باقي ليه ${left.ar}' : ''}.',
      '${prayerLatin[p]} ${whenL}f ${city.latin} m3a ${c.latin}, ${_hm(at)}'
          '${soon ? ', ba9i lih ${left.latin}' : ''}.',
      fr: '${p.name} ${tomorrow ? 'demain ' : ''}à ${city.latin} : ${_hm(at)}.',
      en: '${p.name} ${tomorrow ? 'tomorrow ' : ''}in ${city.latin}: ${_hm(at)}.',
      emotion: Emotion.neutral,
    );
  }

  /// "chmen salat jaya?" → the next prayer and the time left.
  Line nextPrayerLine([DateTime? t]) {
    final n = t ?? now;
    final (p, at) = nextPrayer(n);
    final left = FastLines.duration(at.difference(n));
    return _l(
      'الصلاة الجاية هي ${prayerAr[p]}، مع ${_hm(at)}، باقي ليها ${left.ar}.',
      'Salat jaya hiya ${prayerLatin[p]}, m3a ${_hm(at)}, ba9i liha ${left.latin}.',
      fr: 'Prochaine prière : ${p.name} à ${_hm(at)} (dans ${left.fr}).',
      en: 'Next prayer: ${p.name} at ${_hm(at)} (in ${left.en}).',
      emotion: Emotion.neutral,
    );
  }

  /// All of today's times.
  Line allPrayers([DateTime? t]) {
    final pr = prayers(t);
    String row(bool ar) => [
      for (final p in const [
        Prayer.fajr,
        Prayer.dhuhr,
        Prayer.asr,
        Prayer.maghrib,
        Prayer.isha,
      ])
        '${ar ? prayerAr[p] : prayerLatin[p]} ${_hm(pr[p]!)}',
    ].join('، ');
    return _l(
      'مواقيت الصلاة اليوم فـ${city.ar}: ${row(true)}.',
      'Mwa9it salat lyoum f ${city.latin}: ${row(false)}.',
      emotion: Emotion.neutral,
    );
  }

  /// "ch7al ba9i l lftour?"
  Line ftourLine([DateTime? t]) {
    final n = t ?? now;
    if (!isRamadan) {
      final d = daysToRamadan(n);
      final w = darijaNumber(d);
      return _l(
        'ماشي رمضان دابا! رمضان باقي ليه ${d < 0
            ? 'بزاف'
            : d == 1
            ? 'نهار واحد'
            : '${w.ar} يوم'}، إن شاء الله.',
        'Machi Ramadan daba! Ramadan ba9i lih ${d < 0
            ? 'bzaf'
            : d == 1
            ? 'nhar wa7ed'
            : '${w.latin} youm'}, inchallah.',
        fr: 'Ce n’est pas Ramadan : encore $d jours.',
        en: 'It is not Ramadan yet: $d days to go.',
        emotion: Emotion.curious,
      );
    }
    final ftour = prayers(n)[Prayer.maghrib]!;
    if (n.isAfter(ftour)) {
      final s = imsak(n.add(const Duration(days: 1)));
      final s2 = imsak(n).isAfter(n) ? imsak(n) : s;
      return _l(
        'راه فطرنا! صحة فطوركم. السحور حتى لـ${_hm(s2)}.',
        'Rah ftarna! Sa77a ftourkoum. S7our 7ta l ${_hm(s2)}.',
        fr: 'Le ftour est passé ! Le s7our finit à ${_hm(s2)}.',
        en: 'Ftour is done! Suhoor ends at ${_hm(s2)}.',
      );
    }
    final left = FastLines.duration(ftour.difference(n));
    return _l(
      'باقي ${left.ar} على الفطور، المغرب مع ${_hm(ftour)}. صبر شوية، الله يعاونك!',
      'Ba9i ${left.latin} 3la lftour, lmaghrib m3a ${_hm(ftour)}. Sber chwiya, llah y3awnek!',
      fr: 'Ftour dans ${left.fr}, à ${_hm(ftour)}.',
      en: 'Ftour in ${left.en}, at ${_hm(ftour)}.',
      emotion: Emotion.happy,
    );
  }

  /// "ch7al ba9i l Ramadan?" / during Ramadan: which day, days to the Eid.
  Line ramadanLine([DateTime? t]) {
    final n = t ?? now;
    final h = hijri(n);
    if (h.month != 9) return ftourLine(n);
    final day = darijaNumber(h.day);
    final left = 30 - h.day;
    final l = darijaNumber(left);
    return _l(
      'اليوم ${day.ar} رمضان. العيد باقي ليه تقريبا ${left <= 1 ? 'نهار ولا جوج' : '${l.ar} يوم'}، حسب الهلال.',
      'Lyoum ${day.latin} Ramadan. L3id ba9i lih ta9riban ${left <= 1 ? 'nhar wla jouj' : '${l.latin} youm'}, 7sab lhilal.',
      fr: 'Aujourd’hui : ${h.day} Ramadan. L’Aïd dans environ $left jours.',
      en: 'Today is Ramadan ${h.day}. Eid in about $left days.',
    );
  }

  Line s7ourLine([DateTime? t]) {
    final n = t ?? now;
    var s = imsak(n);
    if (s.isBefore(n)) s = imsak(n.add(const Duration(days: 1)));
    return _l(
      'السحور كيسالي مع ${_hm(s)} (الإمساك)، والفجر مع ${_hm(s.add(const Duration(minutes: 10)))}.',
      'S7our kisali m3a ${_hm(s)} (l2imsak), w lfjer m3a ${_hm(s.add(const Duration(minutes: 10)))}.',
      fr: 'Le s7our se termine à ${_hm(s)}.',
      en: 'Suhoor ends at ${_hm(s)}.',
      emotion: Emotion.neutral,
    );
  }

  Line hijriLine([DateTime? t]) {
    final h = hijri(t);
    final d = darijaNumber(h.day);
    return _l(
      'اليوم ${d.ar} ${Hijri.monthsAr[h.month]} ${h.year} بالهجري. '
          '(إلا كان غالط بنهار، بدلو فالإعدادات.)',
      'Lyoum ${d.latin} ${Hijri.monthsLatin[h.month]} ${h.year} b lhijri.',
      fr: 'Aujourd’hui : ${h.day} ${Hijri.monthsEn[h.month]} ${h.year} (hégire).',
      en: 'Today is ${h.day} ${Hijri.monthsEn[h.month]} ${h.year} AH.',
      emotion: Emotion.neutral,
    );
  }

  Line mtelLine({Mtel? m, bool ofTheDay = false}) {
    final x = m ?? mtelOfDay();
    return _l(
      '${ofTheDay ? 'المتل ديال اليوم: ' : 'كيقولو ناس زمان: '}«${x.ar}». يعني: ${x.meaningAr}',
      '${ofTheDay ? 'Lmtel dyal lyoum: ' : 'Kay9oulo nass zman: '}"${x.latin}". Ya3ni: ${x.meaningLatin}',
      fr: 'Proverbe : « ${x.latin} » — ${x.en}',
      en: 'A Moroccan saying: "${x.latin}" — ${x.en}',
      emotion: Emotion.happy,
      intensity: 0.5,
    );
  }

  Line kelmaLine({Kelma? k}) {
    final x = k ?? kelmaOfDay();
    return _l(
      'الكلمة ديال اليوم: «${x.word}». ${x.meaningAr} واش كنتي كتعرفها؟',
      'Lkelma dyal lyoum: "${x.latin}". ${x.meaningLatin} Wach kenti kat3refha?',
      fr: 'Le mot du jour : « ${x.latin} » — ${x.en}',
      en: 'Word of the day: "${x.latin}" — ${x.en}',
      emotion: Emotion.curious,
    );
  }

  // ------------------------------------------------------- spoken alarms

  static Line prayerCall(Prayer p) => _l(
    'حان وقت صلاة ${prayerAr[p]}. الله يتقبل!',
    '7an we9t salat ${prayerLatin[p]}. Llah yt9ebbel!',
    fr: 'C’est l’heure de la prière (${p.name}).',
    en: 'It is time for ${p.name} prayer.',
    emotion: Emotion.neutral,
    intensity: 0.4,
  );

  static final ftourSoon = _l(
    'باقي عشر دقايق على الفطور! وجدو الحريرة والتمر.',
    'Ba9i 3achra d9aye9 3la lftour! Wejjdo l7rira w ttmer.',
    fr: 'Plus que dix minutes avant le ftour !',
    en: 'Ten minutes to ftour!',
  );

  static final ftourNow = _l(
    'الله أكبر، أذن المغرب! صحة فطوركم، الله يتقبل الصيام.',
    'Llahu akbar, wdden lmaghrib! Sa77a ftourkoum, llah yt9ebbel syam.',
    fr: 'C’est le ftour ! Bon appétit.',
    en: 'Ftour time! Enjoy your meal.',
    intensity: 0.8,
  );

  static final ramadanMubarak = _l(
    'رمضان مبارك سعيد! الله يعاونا على الصيام والقيام.',
    'Ramadan mbarek s3id! Llah y3awna 3la syam w l9iyam.',
    fr: 'Ramadan moubarak !',
    en: 'Ramadan Mubarak!',
    intensity: 0.8,
  );

  static final Map<String, MoroccoEvent> _religious = {
    '1-1': MoroccoEvent(
      'Islamic new year (1 Muharram)',
      _l(
        'اليوم فاتح محرم، راس العام الهجري! عام مبارك سعيد.',
        'Lyoum fate7 Mo7arram, ras l3am lhijri! 3am mbarek s3id.',
      ),
    ),
    '1-10': MoroccoEvent(
      'Achoura (10 Muharram)',
      _l(
        'اليوم عاشوراء! فين الطعارج والفاكية؟ عواشر مبروكة!',
        'Lyoum 3achoura! Fin tta3arij w lfakya? 3wacher mbrouka!',
      ),
    ),
    '3-12': MoroccoEvent(
      'Mawlid (12 Rabi al-Awwal)',
      _l(
        'اليوم عيد المولد النبوي! عيد مبارك سعيد، الله يصلي على النبي.',
        'Lyoum 3id lmouloud nnabawi! 3id mbarek s3id.',
      ),
    ),
    '9-1': MoroccoEvent('first day of Ramadan', ramadanMubarak),
    '9-27': MoroccoEvent(
      'Laylat al-Qadr night (27 Ramadan)',
      _l(
        'الليلة ليلة سبعة وعشرين! الله يتقبل منا ومنكم.',
        'Llila lilat seb3a w 3chrin! Llah yt9ebbel menna w mennkom.',
      ),
    ),
    '10-1': MoroccoEvent(
      'Eid al-Fitr',
      _l(
        'عيد مبارك سعيد! عواشر مبروكة. فين الحلوة؟',
        '3id mbarek s3id! 3wacher mbrouka. Fin l7elwa?',
        intensity: 0.9,
      ),
    ),
    '12-9': MoroccoEvent(
      'Day of Arafa',
      _l(
        'اليوم نهار عرفة، وغدا العيد الكبير إن شاء الله!',
        'Lyoum nhar 3arafa, w ghedda l3id lkbir inchallah!',
      ),
    ),
    '12-10': MoroccoEvent(
      'Eid al-Adha (l3id lkbir)',
      _l(
        'عيد مبارك سعيد! العيد الكبير، صحة الحولي والبولفاف!',
        '3id mbarek s3id! L3id lkbir, sa77a l7awli w boulfaf!',
        intensity: 0.9,
      ),
    ),
  };

  static final Map<String, MoroccoEvent> _national = {
    '1-1': MoroccoEvent(
      'New Year (1 January)',
      _l(
        'بونان! عام سعيد، الله يجعلو عام الخير.',
        'Bonane! 3am s3id, llah yj3lo 3am lkhir.',
      ),
    ),
    '1-11': MoroccoEvent(
      'Independence Manifesto day (11 January)',
      _l(
        'اليوم ذكرى تقديم وثيقة الاستقلال، عطلة! نهار مبروك.',
        'Lyoum dikra t9dim watht l-isti9lal, 3otla! Nhar mbrouk.',
      ),
    ),
    '1-14': MoroccoEvent(
      'Amazigh new year (Id Yennayer)',
      _l(
        'أسكاس أماينو! اليوم راس العام الأمازيغي، إيض يناير مبروك.',
        'Asgas amaynou! Lyoum ras l3am l2amazighi, id Yennayer mbrouk.',
      ),
    ),
    '5-1': MoroccoEvent(
      'Labour day (1 May)',
      _l(
        'اليوم عيد الشغل! نهار الراحة للخدامة كاملين.',
        'Lyoum 3id chchoghl! Nhar rra7a l lkhddama kamlin.',
      ),
    ),
    '7-30': MoroccoEvent(
      'Throne day (30 July)',
      _l(
        'اليوم عيد العرش المجيد! عيد مبارك سعيد.',
        'Lyoum 3id l3erch lmajid! 3id mbarek s3id.',
      ),
    ),
    '8-14': MoroccoEvent(
      'Oued Eddahab day (14 August)',
      _l('اليوم ذكرى استرجاع وادي الذهب.', 'Lyoum dikra stirja3 wadi ddahab.'),
    ),
    '8-20': MoroccoEvent(
      'Revolution of the King and the People (20 August)',
      _l(
        'اليوم ذكرى ثورة الملك والشعب.',
        'Lyoum dikra thawrat lmalik w cha3b.',
      ),
    ),
    '8-21': MoroccoEvent(
      'Youth day (21 August)',
      _l(
        'اليوم عيد الشباب! الشباب هوما الخير.',
        'Lyoum 3id chabab! Chabab homa lkhir.',
      ),
    ),
    '11-6': MoroccoEvent(
      'Green March day (6 November)',
      _l(
        'اليوم ذكرى المسيرة الخضراء! نهار كبير فتاريخ المغرب.',
        'Lyoum dikra lmasira lkhadra! Nhar kbir f tarikh lmaghrib.',
      ),
    ),
    '11-18': MoroccoEvent(
      'Independence day (18 November)',
      _l(
        'اليوم عيد الاستقلال! عيد مبارك سعيد لكل المغاربة.',
        'Lyoum 3id l-isti9lal! 3id mbarek s3id l kol lmgharba.',
      ),
    ),
  };
}
