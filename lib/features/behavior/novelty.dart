import 'dart:convert';
import 'dart:math' as math;

import '../face/face_act.dart';
import '../personality/emotion.dart';
import '../personality/personality_responses.dart';

/// Remembers what MIMO did lately so it does not repeat itself (roadmap
/// step 3, idea 2: the top complaint about desk robots is that they get
/// repetitive after a few weeks). Saved on the phone.
class NoveltyBook {
  NoveltyBook({math.Random? random}) : _r = random ?? math.Random();
  final math.Random _r;
  final Map<String, List<String>> _recent = {};

  /// Picks from [pool] something not used recently in [category] (the
  /// last half of the pool is avoided), and records it.
  T pick<T>(String category, List<T> pool, String Function(T) id) {
    assert(pool.isNotEmpty);
    final recent = _recent.putIfAbsent(category, () => []);
    final avoid = math.max(0, math.min(recent.length, pool.length ~/ 2));
    final skip = recent.sublist(recent.length - avoid).toSet();
    final fresh = [
      for (final p in pool)
        if (!skip.contains(id(p))) p,
    ];
    final from = fresh.isEmpty ? pool : fresh;
    final chosen = from[_r.nextInt(from.length)];
    use(category, id(chosen));
    return chosen;
  }

  /// Records that [id] was used (also when chosen elsewhere).
  void use(String category, String id) {
    final recent = _recent.putIfAbsent(category, () => [])
      ..remove(id)
      ..add(id);
    if (recent.length > 40) recent.removeAt(0);
  }

  /// The last [n] used in [category], newest last.
  List<String> last(String category, [int n = 8]) {
    final r = _recent[category] ?? const [];
    return r.sublist(math.max(0, r.length - n));
  }

  String toJson() => jsonEncode(_recent);

  void restore(String? json) {
    if (json == null) return;
    try {
      final m = jsonDecode(json) as Map<String, dynamic>;
      for (final e in m.entries) {
        _recent[e.key] = [for (final v in e.value as List) '$v'];
      }
    } catch (_) {}
  }
}

/// A small routine of face skits with a line (or a hum in Calm mode).
class Trick {
  const Trick(this.id, this.steps, this.line);
  final String id;
  final List<FaceAct> steps;
  final Line line;

  Duration get duration => steps.fold(Duration.zero, (d, a) => d + a.duration);
}

/// One new trick a week (roadmap step 3): the first four are known from
/// day one, then one more is learned every 7 days since install. The
/// newest one is shown off once.
class WeeklyTricks {
  WeeklyTricks({required this.installedAt, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime installedAt;
  final DateTime Function() _clock;
  String? announced;

  static const startWith = 4;

  int get week => math.max(0, _clock().difference(installedAt).inDays ~/ 7);

  List<Trick> get unlocked =>
      all.take(math.min(all.length, startWith + week)).toList();

  /// The trick learned this week, if it has not been shown off yet.
  Trick? get toAnnounce {
    if (week == 0) return null;
    final newest = unlocked.last;
    return newest.id == announced ? null : newest;
  }

  Trick? byId(String id) {
    for (final t in all) {
      if (t.id == id) return t;
    }
    return null;
  }

  static const newTrickIntro = Line(
    darijaAr: 'سمع! هاد السيمانة تعلمت واحد الحركة جديدة، شوف!',
    darijaLatin: 'sme3! had simana t3llemt wa7d l7araka jdida, chouf!',
    msa: 'اسمع! تعلمت حركة جديدة هذا الأسبوع، انظر!',
    fr: "Écoute ! Cette semaine j'ai appris un nouveau tour, regarde !",
    en: 'Hey! I learned a new trick this week, watch!',
    emotion: Emotion.happy,
    intensity: 0.8,
  );

  static const all = <Trick>[
    Trick(
      'tea',
      [FaceAct.drink, FaceAct.love],
      Line(
        darijaAr: 'أتاي بالنعناع… والله ما كاين حسن من هادا!',
        darijaLatin: 'atay b na3na3… wallah ma kayn 7sen mn hada!',
        msa: 'شاي بالنعناع… لا شيء أفضل من هذا!',
        fr: 'Un thé à la menthe… rien de meilleur !',
        en: 'Mint tea… nothing beats this!',
        emotion: Emotion.happy,
      ),
    ),
    Trick(
      'goal',
      [FaceAct.handsUp, FaceAct.dance, FaceAct.sparkle],
      Line(
        darijaAr: 'گووووول! ديما مغرب!',
        darijaLatin: 'goooool! dima maghrib!',
        msa: 'هدف! دائما المغرب!',
        fr: 'Buuuut ! Dima Maghrib !',
        en: 'Gooooal! Dima Maghrib!',
        emotion: Emotion.happy,
        intensity: 0.9,
      ),
    ),
    Trick(
      'magic',
      [FaceAct.peekaboo, FaceAct.sparkle],
      Line(
        darijaAr: 'غمض عينيك… واحد، جوج، تلاتة… ويييه! سحر!',
        darijaLatin: 'ghmmed 3inik… wa7d, jouj, tlata… wiiih! s7or!',
        msa: 'أغمض عينيك… واحد، اثنان، ثلاثة… سحر!',
        fr: 'Ferme les yeux… un, deux, trois… magie !',
        en: 'Close your eyes… one, two, three… magic!',
        emotion: Emotion.surprised,
        intensity: 0.7,
      ),
    ),
    Trick(
      'sneeze',
      [FaceAct.what, FaceAct.squish],
      Line(
        darijaAr: 'هاااا… هاتشييي! سمح ليا، دخلات ليا الغبرة فالبرغي.',
        darijaLatin: 'haaaa… hatchiii! sme7 lia, dkhlat lia lghebra f lberghi.',
        msa: 'هاتشو! عذرا، دخل الغبار في براغيّ.',
        fr: 'Haaa… atchoum ! Pardon, de la poussière dans mes vis.',
        en: 'Haaa… achoo! Sorry, dust in my screws.',
        emotion: Emotion.surprised,
        intensity: 0.6,
      ),
    ),
    Trick(
      'workout',
      [FaceAct.handsUp, FaceAct.handsUp, FaceAct.yawn],
      Line(
        darijaAr: 'سبور! واحد، جوج… واحد، جوج… صافي عييت!',
        darijaLatin: 'sport! wa7d, jouj… wa7d, jouj… safi 3yit!',
        msa: 'رياضة! واحد، اثنان… كفى، تعبت!',
        fr: 'Sport ! Un, deux… un, deux… ça y est, je suis crevé !',
        en: 'Workout! One, two… one, two… okay I’m done!',
        emotion: Emotion.happy,
      ),
    ),
    Trick(
      'chef',
      [FaceAct.eat, FaceAct.sparkle, FaceAct.love],
      Line(
        darijaAr: 'طاجين بالبرقوق… ريحتو واصلة حتى للدرب!',
        darijaLatin: 'tajine b lbr9o9… ri7to wasla 7ta l derb!',
        msa: 'طاجين بالبرقوق… رائحته تصل إلى الحي!',
        fr: 'Un tajine aux pruneaux… ça sent bon jusque dans la rue !',
        en: 'Prune tagine… you can smell it down the street!',
        emotion: Emotion.happy,
        intensity: 0.8,
      ),
    ),
    Trick(
      'ghost',
      [FaceAct.scared, FaceAct.peekaboo],
      Line(
        darijaAr: 'شفت شي حاجة كتحرك… آه، غير الظل ديالي!',
        darijaLatin: 'cheft chi 7aja kat7errek… ah, ghir dell dyali!',
        msa: 'رأيت شيئا يتحرك… آه، إنه ظلي فقط!',
        fr: "J'ai vu un truc bouger… ah, c'est juste mon ombre !",
        en: 'I saw something move… oh, just my shadow!',
        emotion: Emotion.surprised,
        intensity: 0.6,
      ),
    ),
    Trick(
      'detective',
      [FaceAct.suspicious, FaceAct.suspicious, FaceAct.what],
      Line(
        darijaAr: 'شكون اللي كلا كعب غزال ديالي؟ غادي نلقاه!',
        darijaLatin: 'chkoun li kla ka3b ghzal dyali? ghadi nl9ah!',
        msa: 'من أكل كعب الغزال خاصتي؟ سأجده!',
        fr: 'Qui a mangé ma corne de gazelle ? Je vais le trouver !',
        en: 'Who ate my gazelle-horn cookie? I’ll find out!',
        emotion: Emotion.curious,
        intensity: 0.7,
      ),
    ),
    Trick(
      'dj',
      [FaceAct.dance, FaceAct.dance, FaceAct.sparkle],
      Line(
        darijaAr: 'تون تون تس! دي جي ميمو فالدار!',
        darijaLatin: 'toun toun tss! DJ MIMO f dar!',
        msa: 'دي جي ميمو هنا!',
        fr: 'Boum boum tss ! DJ MIMO à la maison !',
        en: 'Boom boom tss! DJ MIMO in the house!',
        emotion: Emotion.happy,
        intensity: 0.9,
      ),
    ),
    Trick(
      'snack',
      [FaceAct.eat, FaceAct.drink, FaceAct.yawn],
      Line(
        darijaAr: 'كعب غزال وكاس أتاي… دابا جاني النعاس.',
        darijaLatin: 'ka3b ghzal w kas atay… daba jani n3as.',
        msa: 'كعب غزال وكأس شاي… الآن أشعر بالنعاس.',
        fr: "Une corne de gazelle et un thé… maintenant j'ai sommeil.",
        en: 'A cookie and a glass of tea… now I’m sleepy.',
        emotion: Emotion.sleepy,
        intensity: 0.6,
      ),
    ),
    Trick(
      'hero',
      [FaceAct.handsUp, FaceAct.sparkle, FaceAct.love],
      Line(
        darijaAr: 'ميمو البطل جا يعتق النهار! تا تا تاااا!',
        darijaLatin: 'MIMO lbatal ja y3te9 nhar! ta ta taaaa!',
        msa: 'ميمو البطل جاء لينقذ اليوم!',
        fr: 'MIMO le héros vient sauver la journée ! Ta ta taaa !',
        en: 'MIMO the hero is here to save the day! Ta-da!',
        emotion: Emotion.happy,
        intensity: 0.9,
      ),
    ),
    Trick(
      'sleepwalk',
      [FaceAct.yawn, FaceAct.suspicious, FaceAct.grumpy],
      Line(
        darijaAr: 'شكون شعل الضو؟ كنت كنحلم بالبحر…',
        darijaLatin: 'chkoun ch3el ddou? kont kan7lem b lb7er…',
        msa: 'من أشعل الضوء؟ كنت أحلم بالبحر…',
        fr: 'Qui a allumé la lumière ? Je rêvais de la mer…',
        en: 'Who turned the light on? I was dreaming of the sea…',
        emotion: Emotion.sleepy,
        intensity: 0.6,
      ),
    ),
  ];
}

/// MIMO asks to play when it is bored and lonely (life engine), and how it
/// takes the answer.
class PlayLines {
  PlayLines._();

  static const ask = [
    Line(
      darijaAr: 'ملّيت شوية… نلعبو شي حاجيتك؟',
      darijaLatin: 'mellit chwiya… nl3bo chi 7ajitek?',
      msa: 'أشعر ببعض الملل… هل نلعب لغزا؟',
      fr: "Je m'ennuie un peu… on joue à une devinette ?",
      en: 'I’m a bit bored… shall we play a riddle?',
      emotion: Emotion.curious,
      intensity: 0.6,
    ),
    Line(
      darijaAr: 'آجي نلعبو! عندي سؤال صعيب ليك، واش واجد؟',
      darijaLatin: 'aji nl3bo! 3ndi so2al s3ib lik, wach wajed?',
      msa: 'تعال نلعب! عندي سؤال صعب لك، هل أنت مستعد؟',
      fr: "Viens on joue ! J'ai une question difficile pour toi, prêt ?",
      en: 'Let’s play! I have a hard question for you, ready?',
      emotion: Emotion.happy,
      intensity: 0.7,
    ),
    Line(
      darijaAr: 'شحال هادي ما لعبنا… بغيتي نلعبو شوية؟',
      darijaLatin: 'ch7al hadi ma l3bna… bghiti nl3bo chwiya?',
      msa: 'لم نلعب منذ مدة… هل تريد أن نلعب قليلا؟',
      fr: "Ça fait longtemps qu'on n'a pas joué… on joue un peu ?",
      en: 'We haven’t played in ages… want to play a bit?',
      emotion: Emotion.curious,
      intensity: 0.6,
    ),
  ];

  static const declined = Line(
    darijaAr: 'واخا، من بعد إن شاء الله.',
    darijaLatin: 'wakha, mn b3d inchallah.',
    msa: 'حسنا، لاحقا إن شاء الله.',
    fr: "D'accord, plus tard alors.",
    en: 'Okay, maybe later.',
    emotion: Emotion.sad,
    intensity: 0.3,
  );

  static const missedYou = Line(
    darijaAr: 'آآه، رجعتي! توحشتك بزاف أ صاحبي!',
    darijaLatin: 'aah, rje3ti! twa7chtek bzaf a sahbi!',
    msa: 'آه، عدت! اشتقت إليك كثيرا!',
    fr: "Ah, tu es revenu ! Tu m'as beaucoup manqué !",
    en: 'Oh, you’re back! I missed you so much!',
    emotion: Emotion.happy,
    intensity: 0.9,
  );

  static final _yes = RegExp(
    r'^(?:ah|aah|ih|iyeh|iyih|eyh|wakha|wakhkha|yallah|yalah|yala|ok|okay|oki|safi|mzyan|oui|ouais|yes|yeah|sure|let s go|lets go|ايه|اه|إيه|واخا|يالاه|يلاه|يالله|اوكي|مزيان|صافي)(?:\s|$)',
  );
  static final _no = RegExp(
    r'^(?:la|lla|lala|mabghitch|ma bghitch|machi daba|non|no|nope|not now|لا|لالا|مابغيتش|ماشي دابا)(?:\s|$)',
  );

  /// true = yes, false = no, null = something else (goes to the brain).
  static bool? answer(String normalized) {
    final t = normalized.trim();
    if (_yes.hasMatch(t)) return true;
    if (_no.hasMatch(t)) return false;
    return null;
  }
}
