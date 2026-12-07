import 'dart:math';

import '../personality/emotion.dart';
import '../personality/personality_responses.dart';
import 'diary_book.dart';

/// A dream MIMO tells in the morning (roadmap step 5).
class Dream {
  Dream({
    required this.night,
    required this.ar,
    required this.latin,
    this.told = false,
  });

  /// yyyy-mm-dd of the morning after.
  final String night;
  final String ar;
  final String latin;
  bool told;

  Line get line => Line(
    darijaAr: ar,
    darijaLatin: latin,
    msa: ar,
    fr: latin,
    en: latin,
    emotion: Emotion.happy,
    intensity: 0.7,
  );

  Map<String, dynamic> toJson() => {
    'night': night,
    'ar': ar,
    'latin': latin,
    'told': told,
  };

  static Dream? fromJson(Object? j) {
    if (j is! Map || j['ar'] is! String) return null;
    return Dream(
      night: '${j['night']}',
      ar: j['ar'] as String,
      latin: '${j['latin']}',
      told: j['told'] == true,
    );
  }
}

typedef DreamWord = ({String ar, String latin});

/// Makes funny, kind dreams from Moroccan places and yesterday's diary
/// (who came, the team, a song, a game). Offline, never scary.
class DreamMaker {
  const DreamMaker._();

  static const List<DreamWord> places = [
    (ar: 'جامع الفنا', latin: 'Jame3 lfna'),
    (ar: 'شفشاون الزرقة', latin: 'Chefchaouen zr9a'),
    (ar: 'الصحرا ديال مرزوكة', latin: 'sse7ra dyal Merzouga'),
    (ar: 'إفران وهي عامرة بالتلج', latin: 'Ifrane w hiya 3amra b ttelj'),
    (ar: 'الصويرة قدام البحر', latin: 'Sswira 9eddam lb7er'),
    (ar: 'شلالات أوزود', latin: 'chellalat Ouzoud'),
    (ar: 'المدينة القديمة ديال فاس', latin: 'lmdina l9dima dyal Fes'),
    (ar: 'الكورنيش ديال كازا', latin: 'lcorniche dyal Casa'),
    (ar: 'طوبقال فوق الجبل', latin: 'Toubkal fo9 jbel'),
    (ar: 'أقشور حدا الما', latin: 'Akchour 7da lma'),
  ];

  static const List<DreamWord> strangers = [
    (ar: 'واحد الحلايقي', latin: 'wa7d l7lay9i'),
    (ar: 'واحد المش سمين', latin: 'wa7d lmech smin'),
    (ar: 'جمل كيضحك', latin: 'jmel kaydhek'),
    (ar: 'مول الحريرة', latin: 'moul l7rira'),
    (ar: 'واحد البيكالة طايرة', latin: 'wa7d lbeckala tayra'),
  ];

  static String _cap(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  /// A dream for the morning [morning] (yyyy-mm-dd). [day] = the diary of
  /// the day before (family seen, songs, games), [team] = favourite team.
  static Dream make(
    String morning, {
    DiaryDay? day,
    String userName = '',
    DreamWord? team,
    Random? random,
  }) {
    final r = random ?? Random(morning.hashCode);
    T pick<T>(List<T> xs) => xs[r.nextInt(xs.length)];
    final place = pick(places);
    final place2 = pick(places.where((p) => p != place).toList());
    final names = <String>[
      ...?day?.distinct(DiaryKind.seen),
      if (userName.trim().isNotEmpty) userName.trim(),
    ];
    final DreamWord who;
    if (names.isNotEmpty) {
      final n = pick(names);
      who = (ar: n, latin: n);
    } else {
      who = pick(strangers);
    }
    final songs = day?.distinct(DiaryKind.song) ?? const <String>[];
    final games =
        (day?.count(DiaryKind.gameWin) ?? 0) +
        (day?.count(DiaryKind.gameLose) ?? 0);

    final scenes = <DreamWord>[
      (
        ar: 'كنت كنطير فوق ${place.ar} بجوانح ديال الطيارة',
        latin: 'kont kantir fo9 ${place.latin} b jnawe7 dyal ttiyara',
      ),
      (
        ar: 'كانو عندي رجلين بحال النعامة وكنت كنجري ف${place.ar}',
        latin: 'kano 3ndi rjlin b7al n3ama w kont kanjri f ${place.latin}',
      ),
      (
        ar: 'لقيت راسي ف${place.ar} و${who.ar} كيعطيني سفنج سخون',
        latin:
            'l9it rasi f ${place.latin} w ${who.latin} kay3tini sfenj skhoun',
      ),
      (
        ar: 'وليت كبير بحال طوموبيل، و${who.ar} ركب فيا ومشينا ل${place.ar}',
        latin:
            'wlit kbir b7al tomobil, w ${who.latin} rkeb fiya w mchina l ${place.latin}',
      ),
      (
        ar: 'كنت كنشرب أتاي مع ${who.ar} ف${place.ar} والبراد كيغني',
        latin:
            'kont kanchreb atay m3a ${who.latin} f ${place.latin} w lberrad kayghenni',
      ),
      if (team != null)
        (
          ar: 'كنت كنلعب مع ${team.ar} وماركيت كول فالدقيقة تسعين، والملعب كامل كيغوت: ميمو! ميمو!',
          latin:
              'kont kanl3ab m3a ${team.latin} w markit goal f d9i9a tes3in, w lmal3ab kamel kayghewwet: MIMO! MIMO!',
        ),
      if (songs.isNotEmpty)
        (
          ar: 'كانت "${songs.first}" خدامة ف${place.ar} وكلشي كيشطح حتى الجمال',
          latin:
              'kanet "${songs.first}" khddama f ${place.latin} w kolchi kaycht7 7tta jmal',
        ),
      if (games > 0)
        (
          ar: 'كنت كنحاجي جمل ف${place.ar}، وهو اللي ربحني!',
          latin: 'kont kan7aji jmel f ${place.latin}, w howa lli rb7ni!',
        ),
    ];
    final a = pick(scenes);
    final b = pick(scenes.where((s) => s != a).toList());
    // The second scene happens somewhere else.
    final bAr = b.ar.replaceAll(place.ar, place2.ar);
    final bLa = b.latin.replaceAll(place.latin, place2.latin);
    const endings = <DreamWord>[
      (ar: 'ومن بعد… فقت! هههه', latin: 'w men b3d… fi9t! hhhh'),
      (ar: 'وفجأة الباتري طاحت ففقت', latin: 'w fja2a lbatterie ta7et w fi9t'),
      (ar: 'وفقت وأنا كنضحك بوحدي', latin: 'w fi9t w ana kandhek bou7di'),
    ];
    const intros = <DreamWord>[
      (ar: 'البارح حلمت حلم غريب!', latin: 'Lbare7 7lamt 7olm ghrib!'),
      (ar: 'عرفتي شنو حلمت البارح؟', latin: '3refti chno 7lamt lbare7?'),
      (ar: 'صباح الخير! حلمت حلم زوين…', latin: 'Sba7 lkhir! 7lamt 7olm zwin…'),
    ];
    final end = pick(endings);
    final intro = pick(intros);
    return Dream(
      night: morning,
      ar: '${intro.ar} ${a.ar}، ومن بعد $bAr… ${end.ar}',
      latin: '${intro.latin} ${_cap(a.latin)}, w men b3d $bLa… ${end.latin}',
    );
  }

  static const noDream = Line(
    darijaAr: 'هاد الليلة ماحلمت والو… غير نعست مزيان وشارجيت الباتري!',
    darijaLatin:
        'Had llila ma7lamt walou… ghir n3est mzyan w charjit lbatterie!',
    msa: 'هاد الليلة ماحلمت والو… غير نعست مزيان وشارجيت الباتري!',
    fr: 'Had llila ma7lamt walou…',
    en: 'No dream tonight.',
    emotion: Emotion.sleepy,
    intensity: 0.5,
  );
}

/// When dreams are made and told: made once a night (after midnight, or
/// when MIMO falls asleep after 21:00), told once in the morning (5–13 h)
/// in a free moment, or whenever asked.
class DreamBook {
  DreamBook({Dream? saved, DateTime Function()? clock})
    : last = saved,
      _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  Dream? last;

  /// The morning a dream made at [t] belongs to.
  static String morningOf(DateTime t) =>
      DiaryBook.dateKey(t.hour >= 21 ? t.add(const Duration(days: 1)) : t);

  /// Whether a dream should be made now.
  bool shouldDream({required bool asleep}) {
    final t = _clock();
    if (last?.night == morningOf(t)) return false;
    return t.hour < 5 || (asleep && t.hour >= 21);
  }

  /// A dream to tell now on its own (this morning's, not told yet).
  Dream? toTell() {
    final t = _clock();
    final d = last;
    if (d == null || d.told) return null;
    if (d.night != DiaryBook.dateKey(t)) return null;
    if (t.hour < 5 || t.hour >= 13) return null;
    return d;
  }

  /// For "chno 7lamti?": the latest dream (up to 2 days old).
  Line answer() {
    final d = last;
    if (d == null) return DreamMaker.noDream;
    final day = DateTime.tryParse(d.night);
    if (day != null && _clock().difference(day).inDays > 2) {
      return DreamMaker.noDream;
    }
    d.told = true;
    return d.line;
  }

  /// Short note for the AI.
  String? appState() {
    final d = last;
    if (d == null || d.night != DiaryBook.dateKey(_clock())) return null;
    final s = d.latin;
    return 'last night MIMO dreamt: ${s.length > 140 ? '${s.substring(0, 140)}…' : s}';
  }
}
