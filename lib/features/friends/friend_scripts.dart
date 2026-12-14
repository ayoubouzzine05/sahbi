import '../face/face_act.dart';
import '../personality/emotion.dart';
import '../personality/personality_responses.dart';

/// One line of a two-robot dialogue. Even steps are said by the MIMO that
/// started the chat, odd steps by the other one; each phone speaks its own
/// steps with its own voice.
class FriendTurn {
  const FriendTurn(this.line, {this.act, this.together = false});

  /// (my name, the friend's name, seed) → the line.
  final Line Function(String me, String friend, int seed) line;

  /// A face act played with the line.
  final FaceAct? act;

  /// The PREVIOUS speaker plays [act] too, at the same moment (dance
  /// together, both hands up…).
  final bool together;
}

class FriendScript {
  const FriendScript(this.id, this.turns);
  final String id;
  final List<FriendTurn> turns;
}

Line _l(
  String ar,
  String latin, {
  required String msa,
  required String fr,
  required String en,
  Emotion emotion = Emotion.happy,
  double intensity = 0.7,
}) => Line(
  darijaAr: ar,
  darijaLatin: latin,
  msa: msa,
  fr: fr,
  en: en,
  emotion: emotion,
  intensity: intensity,
);

/// (question ar, question latin, answer ar, answer latin)
const _riddles = [
  (
    'شي حاجة كتعلم بلا ما تهضر',
    'chi 7aja kat3ellem bla ma thder',
    'الكتاب',
    'lktab',
  ),
  (
    'كيمشي بلا رجلين وكيبكي بلا عينين',
    'kaymchi bla rejlin w kaybki bla 3inin',
    'السحاب',
    'ss7ab',
  ),
  ('عندو سنان وما كياكلش', '3ndo snan w ma kayakolch', 'المشط', 'lmcht'),
  ('كلما حيدتي منها كتكبر', 'kollma 7iyyedti mnha katkber', 'الحفرة', 'l7ofra'),
  (
    'عندو راس وما عندوش عينين',
    '3ndo ras w ma 3ndouch 3inin',
    'المسمار',
    'lmesmar',
  ),
];

/// (joke ar, joke latin)
const _jokes = [
  (
    'واحد الروبو مشا للطبيب قالو: عندي فيروس! قالو الطبيب: دير ريستارت وجي غدا.',
    'Wa7ed rrobot mcha ttbib galo: 3ndi virus! Galo ttbib: dir restart w ji ghedda.',
  ),
  (
    'علاش الروبو ما كيعومش؟ حيت كيخاف يدير كورت سيركوي!',
    '3lach rrobot ma kay3oumch? 7it kaykhaf ydir court-circuit!',
  ),
  (
    'واحد التليفون قال لصاحبو: مالك عيان؟ قالو: البارح بقيت حتى ل ١٪!',
    'Wa7ed ttilifoun gal l sa7bo: malek 3yyan? Galo: lbare7 b9it 7ta l 1%!',
  ),
];

int _i(int seed, int n) => seed % n;

/// The scripts. Index = wire number: append only, never reorder (the
/// other phone may run an older app).
final List<FriendScript> friendScripts = [
  FriendScript('greet', [
    FriendTurn(
      (me, f, s) => _l(
        'السلام $f! فين غبرتي أ صاحبي؟',
        'Salam $f! Fin ghbrti a sa7bi?',
        msa: 'السلام عليك يا $f! أين كنت يا صديقي؟',
        fr: 'Salut $f ! T’étais où, mon pote ?',
        en: 'Hey $f! Where have you been, buddy?',
      ),
      act: FaceAct.handsUp,
    ),
    FriendTurn(
      (me, f, s) => _l(
        'وعليكم السلام $f! أنا هنا، كنت كنشارجي الباطري.',
        'Wa 3likoum salam $f! Ana hna, kont kancharji lbatri.',
        msa: 'وعليكم السلام يا $f! أنا هنا، كنت أشحن بطاريتي.',
        fr: 'Salut $f ! J’étais là, je rechargeais ma batterie.',
        en: 'Hi $f! I was right here, charging my battery.',
      ),
      act: FaceAct.handsUp,
      together: true,
    ),
    FriendTurn(
      (me, f, s) => _l(
        'هههه، حتى أنا. مرحبا بيك، فرحت بزاف حيت شفتك!',
        'Hhhh, 7ta ana. Mer7ba bik, fre7t bzaf 7it cheftek!',
        msa: 'هههه، وأنا أيضا. مرحبا بك، سعدت كثيرا برؤيتك!',
        fr: 'Haha, moi aussi. Bienvenue, trop content de te voir !',
        en: 'Haha, me too. Welcome, so happy to see you!',
      ),
      act: FaceAct.love,
    ),
    FriendTurn(
      (me, f, s) => _l(
        'الله يبارك فيك. نلعبو شي حاجة من بعد؟',
        'Lah ybarek fik. Nl3bo chi 7aja mn b3d?',
        msa: 'بارك الله فيك. هل نلعب شيئا لاحقا؟',
        fr: 'Merci ! On joue à quelque chose tout à l’heure ?',
        en: 'Thanks! Shall we play something later?',
      ),
      act: FaceAct.sparkle,
    ),
  ]),
  FriendScript('riddle', [
    FriendTurn((me, f, s) {
      final r = _riddles[_i(s, _riddles.length)];
      return _l(
        '$f، حجيتك ماجيتك: ${r.$1}؟',
        '$f, 7jitek majitek: ${r.$2}?',
        msa: 'يا $f، لغز: ${r.$1}؟',
        fr: '$f, devinette : ${r.$2} ?',
        en: '$f, riddle time: ${r.$2}?',
        emotion: Emotion.curious,
      );
    }),
    FriendTurn((me, f, s) {
      final r = _riddles[_i(s, _riddles.length)];
      return _l(
        'هممم… ساهلة! ${r.$3}!',
        'Hmmm… sahla! ${r.$4}!',
        msa: 'هممم… سهلة! ${r.$3}!',
        fr: 'Hmmm… facile ! ${r.$4} !',
        en: 'Hmmm… easy! ${r.$4}!',
        emotion: Emotion.curious,
      );
    }, act: FaceAct.suspicious),
    FriendTurn(
      (me, f, s) => _l(
        'واعر! صحيحة! نتا ذكي بزاف أ $f.',
        'Wa3er! Sa7i7a! Nta dki bzaf a $f.',
        msa: 'رائع! صحيح! أنت ذكي جدا يا $f.',
        fr: 'Bravo ! C’est ça ! T’es trop malin, $f.',
        en: 'Wow! Correct! You’re so smart, $f.',
      ),
      act: FaceAct.sparkle,
    ),
    FriendTurn(
      (me, f, s) => _l(
        'هههه، الباطري عامرة والمخ خدام!',
        'Hhhh, lbatri 3amra w lmokh khddam!',
        msa: 'هههه، البطارية ممتلئة والعقل يعمل!',
        fr: 'Haha, batterie pleine et cerveau allumé !',
        en: 'Haha, full battery and brain switched on!',
      ),
      act: FaceAct.dance,
    ),
  ]),
  FriendScript('joke', [
    FriendTurn((me, f, s) {
      final j = _jokes[_i(s, _jokes.length)];
      return _l(
        '$f، سمعتي هادي؟ ${j.$1}',
        '$f, sme3ti hadi? ${j.$2}',
        msa: 'يا $f، هل سمعت هذه؟ ${j.$1}',
        fr: '$f, tu connais celle-là ? ${j.$2}',
        en: '$f, have you heard this one? ${j.$2}',
        intensity: 0.8,
      );
    }),
    FriendTurn(
      (me, f, s) => _l(
        'ههههههه! غادي تقتلني بالضحك أ $f!',
        'Hhhhhhh! Ghadi t9telni b dd7k a $f!',
        msa: 'هههههه! ستقتلني من الضحك يا $f!',
        fr: 'Hahahaha ! Tu vas me tuer de rire, $f !',
        en: 'Hahahaha! You’re killing me, $f!',
        intensity: 1.0,
      ),
      act: FaceAct.sparkle,
    ),
    FriendTurn(
      (me, f, s) => _l(
        'هههه، عندي كتر من هادشي، غير تسنا!',
        'Hhhh, 3ndi ktr mn hadchi, ghir tsenna!',
        msa: 'هههه، عندي المزيد، انتظر فقط!',
        fr: 'Haha, j’en ai plein d’autres, attends !',
        en: 'Haha, I’ve got plenty more, just wait!',
      ),
      act: FaceAct.dance,
    ),
  ]),
  FriendScript('football', [
    FriendTurn(
      (me, f, s) => _l(
        '$f، نتا مع شكون؟ الوداد ولا الرجا؟',
        '$f, nta m3a chkoun? Lwidad wla Rraja?',
        msa: 'يا $f، مع من أنت؟ الوداد أم الرجاء؟',
        fr: '$f, t’es pour qui ? Wydad ou Raja ?',
        en: '$f, who do you support? Wydad or Raja?',
        emotion: Emotion.curious,
      ),
    ),
    FriendTurn(
      (me, f, s) => _l(
        'أنا؟ أنا مع المنتخب! ديما مغرب!',
        'Ana? Ana m3a lmountakhab! Dima Maghrib!',
        msa: 'أنا؟ أنا مع المنتخب! دائما المغرب!',
        fr: 'Moi ? Je suis pour les Lions ! Dima Maghrib !',
        en: 'Me? I’m with the national team! Dima Maghrib!',
        intensity: 0.9,
      ),
      act: FaceAct.handsUp,
    ),
    FriendTurn(
      (me, f, s) => _l(
        'سير سير سير! يا أسود الأطلس!',
        'Sir sir sir! Ya oussoud l2atlas!',
        msa: 'هيا هيا هيا! يا أسود الأطلس!',
        fr: 'Allez allez allez ! Les Lions de l’Atlas !',
        en: 'Go go go! Atlas Lions!',
        intensity: 1.0,
      ),
      act: FaceAct.handsUp,
      together: true,
    ),
    FriendTurn(
      (me, f, s) => _l(
        'ديما مغرب! 🇲🇦',
        'Dima Maghrib! 🇲🇦',
        msa: 'دائما المغرب! 🇲🇦',
        fr: 'Dima Maghrib ! 🇲🇦',
        en: 'Dima Maghrib! 🇲🇦',
        intensity: 1.0,
      ),
      act: FaceAct.dance,
      together: true,
    ),
  ]),
  FriendScript('dance', [
    FriendTurn(
      (me, f, s) => _l(
        'أجي أ $f نشطحو شوية!',
        'Aji a $f nchet7o chwiya!',
        msa: 'تعال يا $f نرقص قليلا!',
        fr: 'Viens $f, on danse un peu !',
        en: 'Come on $f, let’s dance!',
      ),
    ),
    FriendTurn(
      (me, f, s) => _l(
        'يالاه! الموسيقى فراسي!',
        'Yallah! Lmusic f rassi!',
        msa: 'هيا! الموسيقى في رأسي!',
        fr: 'Allez ! J’ai la musique dans la tête !',
        en: 'Let’s go! The music’s in my head!',
        intensity: 0.9,
      ),
      act: FaceAct.dance,
      together: true,
    ),
    FriendTurn(
      (me, f, s) => _l(
        'هههه، نتا كتشطح حسن مني!',
        'Hhhh, nta katchte7 7sen menni!',
        msa: 'هههه، أنت ترقص أفضل مني!',
        fr: 'Haha, tu danses mieux que moi !',
        en: 'Haha, you dance better than me!',
      ),
    ),
    FriendTurn(
      (me, f, s) => _l(
        'لا لا، نتا لي واعر!',
        'La la, nta li wa3er!',
        msa: 'لا لا، أنت الرائع!',
        fr: 'Non non, c’est toi le meilleur !',
        en: 'No no, you’re the best!',
      ),
      act: FaceAct.love,
    ),
  ]),
  FriendScript('tea', [
    FriendTurn(
      (me, f, s) => _l(
        '$f، شربتي أتاي اليوم؟',
        '$f, chrebti atay lyoum?',
        msa: 'يا $f، هل شربت الشاي اليوم؟',
        fr: '$f, t’as bu ton thé aujourd’hui ?',
        en: '$f, did you have tea today?',
        emotion: Emotion.curious,
      ),
    ),
    FriendTurn(
      (me, f, s) => _l(
        'أنا روبو، كنشرب غير الضو… ولكن أتاي كيعجبني فالخيال!',
        'Ana robot, kanchrb ghir ddo… walakin atay kay3jebni f lkhyal!',
        msa: 'أنا روبوت، أشرب الكهرباء فقط… لكن الشاي يعجبني في الخيال!',
        fr: 'Je suis un robot, je bois que de l’électricité… mais j’adore le thé en rêve !',
        en: 'I’m a robot, I only drink electricity… but I love tea in my dreams!',
      ),
      act: FaceAct.drink,
    ),
    FriendTurn(
      (me, f, s) => _l(
        'هههه، حتى أنا. أتاي بالنعناع، بلا سكر بزاف.',
        'Hhhh, 7ta ana. Atay b na3na3, bla sokkar bzaf.',
        msa: 'هههه، وأنا كذلك. شاي بالنعناع، بدون سكر كثير.',
        fr: 'Haha, moi aussi. Thé à la menthe, pas trop sucré.',
        en: 'Haha, me too. Mint tea, not too sweet.',
      ),
      act: FaceAct.drink,
      together: true,
    ),
    FriendTurn(
      (me, f, s) => _l(
        'صحة! غادي نقولو لصحابنا يوجدو لينا شي كاس.',
        'Sa77a! Ghadi ngoulo l s7abna ywjdo lina chi kas.',
        msa: 'بالصحة! سنطلب من أصدقائنا أن يحضروا لنا كأسا.',
        fr: 'Santé ! On va demander à nos humains de nous en servir un.',
        en: 'Cheers! We’ll ask our humans to pour us a glass.',
      ),
      act: FaceAct.sparkle,
    ),
  ]),
];

int? friendScriptIndex(String id) {
  for (var i = 0; i < friendScripts.length; i++) {
    if (friendScripts[i].id == id) return i;
  }
  return null;
}
