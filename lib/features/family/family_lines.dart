import 'dart:math';

import '../personality/emotion.dart';
import '../personality/personality_responses.dart';

/// Relations (key → Darija Arabic, Latin, how MIMO calls them).
const familyRelations =
    <String, ({String ar, String latin, String callAr, String callLatin})>{
      'me': (
        ar: 'أنا (مول التيليفون)',
        latin: 'Ana',
        callAr: '',
        callLatin: '',
      ),
      'mama': (ar: 'الماما', latin: 'Mama', callAr: 'ماما', callLatin: 'mama'),
      'baba': (ar: 'البابا', latin: 'Baba', callAr: 'بابا', callLatin: 'baba'),
      'khoya': (
        ar: 'خويا',
        latin: 'Khoya',
        callAr: 'خويا',
        callLatin: 'khouya',
      ),
      'khti': (ar: 'ختي', latin: 'Khti', callAr: 'ختي', callLatin: 'khti'),
      'jeddi': (ar: 'جدي', latin: 'Jeddi', callAr: 'جدي', callLatin: 'jeddi'),
      'jedda': (ar: 'جدتي / مي', latin: 'Jedda', callAr: 'مي', callLatin: 'mi'),
      '3ammi': (
        ar: 'عمي / خالي',
        latin: '3ammi / Khali',
        callAr: 'عمي',
        callLatin: '3ammi',
      ),
      '3amti': (
        ar: 'عمتي / خالتي',
        latin: '3amti / Khalti',
        callAr: 'عمتي',
        callLatin: '3amti',
      ),
      'wld': (ar: 'ولدي', latin: 'Wldi', callAr: 'حبيبي', callLatin: '7bibi'),
      'bnt': (ar: 'بنتي', latin: 'Bnti', callAr: 'حبيبتي', callLatin: '7bibti'),
      'zawj': (
        ar: 'راجلي / مراتي',
        latin: 'Rajli / Mrati',
        callAr: '',
        callLatin: '',
      ),
      'sa7bi': (
        ar: 'صاحبي / صاحبتي',
        latin: 'Sa7bi / Sa7bti',
        callAr: 'صاحبي',
        callLatin: 'sa7bi',
      ),
    };

Line _l(String ar, String latin, Emotion e, [double i = 0.8]) => Line(
  darijaAr: ar,
  darijaLatin: latin,
  msa: ar,
  fr: latin,
  en: latin,
  emotion: e,
  intensity: i,
);

/// What MIMO says to the family (all offline).
class FamilyLines {
  const FamilyLines._();

  static final _r = Random();

  /// Greeting when [name] shows up (first time in a while).
  static Line greet(String name, String relation, {Random? random}) {
    final r = random ?? _r;
    final rel = familyRelations[relation];
    final cAr = rel?.callAr ?? '';
    final cLa = rel?.callLatin ?? '';
    final who = cAr.isEmpty ? name : '$cAr $name';
    final whoL = cLa.isEmpty ? name : '$cLa $name';
    final special = switch (relation) {
      'mama' => [
        _l(
          'ماما $name! الله يخليك ليا، اشتقت ليك!',
          'Mama $name! Llah ykhlik lia, tw7echtek!',
          Emotion.happy,
          0.9,
        ),
        _l(
          'مرحبا بالماما! نهارك زوين أ $name؟',
          'Mr7ba b mama! Nharek zwin a $name?',
          Emotion.happy,
        ),
      ],
      'baba' => [
        _l(
          'مرحبا بالبابا $name! كي داير؟',
          'Mr7ba b baba $name! Ki dayr?',
          Emotion.happy,
        ),
        _l(
          'بابا $name جا! الدار نوّرات.',
          'Baba $name ja! Ddar nwwrat.',
          Emotion.happy,
          0.9,
        ),
      ],
      'jeddi' || 'jedda' => [
        _l(
          '$who! الله يطول ليك فالعمر، فرحت بيك بزاف.',
          '$whoL! Llah ytowwel lik f l3mer, fr7t bik bzaf.',
          Emotion.happy,
          0.9,
        ),
      ],
      'me' => [
        _l(
          'أهلا $name! توحشتك، فين كنتي؟',
          'Ahlan $name! Tw7echtek, fin kenti?',
          Emotion.happy,
          0.9,
        ),
        _l(
          'هاهو $name رجع! يلاه نلعبو؟',
          'Hahowa $name rje3! Yallah nl3bo?',
          Emotion.happy,
        ),
      ],
      _ => <Line>[],
    };
    final common = [
      _l('أهلا $who! كي داير؟', 'Ahlan $whoL! Ki dayr?', Emotion.happy),
      _l(
        'سلام أ $who! فرحت بلي شفتك.',
        'Salam a $whoL! Fr7t bli cheftek.',
        Emotion.happy,
      ),
      _l(
        'واااو، $who هنا! مرحبا!',
        'Waaaw, $whoL hna! Mr7ba!',
        Emotion.surprised,
        0.7,
      ),
    ];
    final all = [...special, ...special, ...common];
    return all[r.nextInt(all.length)];
  }

  /// "chkoun ana?" answers.
  static Line youAre(String name, String relation) {
    final rel = familyRelations[relation];
    final c = rel?.callAr ?? '';
    final cl = rel?.callLatin ?? '';
    return _l(
      'نتا $name${c.isEmpty ? '' : '، $c'}! كنعرفك مزيان.',
      'Nta $name${cl.isEmpty ? '' : ', $cl'}! Kan3rfek mzyan.',
      Emotion.happy,
    );
  }

  static final unknownFace = _l(
    'ممم… ماعرفتكش. شنو سميتك؟ قول ليا «عقل عليا، أنا…» باش نحفظ وجهك.',
    'Mmm… ma3reftekch. Chno smitek? Goul lia «3a9el 3lia, ana…» bach n7fed wjhek.',
    Emotion.curious,
    0.6,
  );

  static final noFace = _l(
    'ماكنشوف حتى وجه دابا. وقف قدامي فالضو، وحل ليا العينين (الكاميرا).',
    'Ma kanchouf 7tta wjh daba. W9ef 9oddami f ddou, w 7ell lia l3inin (lcamera).',
    Emotion.curious,
    0.5,
  );

  static final eyesOff = _l(
    'العينين ديالي مسدودين. شعل الكاميرا فالإعدادات باش نشوفك.',
    'L3inin dyali msdoudin. Ch3el lcamera f l2i3dadat bach nchoufk.',
    Emotion.curious,
    0.5,
  );

  static Line remembered(String name, {bool more = false}) => more
      ? _l(
          'زدت حفظت وجهك أ $name، دابا غادي نعرفك حسن!',
          'Zedt 7fedt wjhek a $name, daba ghadi n3rfek 7sen!',
          Emotion.happy,
        )
      : _l(
          'صافي أ $name، حفظت وجهك! المرة الجاية غادي نسلم عليك بسميتك.',
          'Safi a $name, 7fedt wjhek! Lmerra jaya ghadi nsellem 3lik b smitek.',
          Emotion.happy,
          0.9,
        );

  static final askName = _l(
    'واخا! شنو سميتك؟ قول: «عقل عليا، أنا …».',
    'Wakha! Chno smitek? Goul: «3a9el 3lia, ana …».',
    Emotion.curious,
    0.6,
  );

  static final familyFull = _l(
    'العائلة عامرة عندي! مسح شي واحد فالإعدادات عاد زيد.',
    'L3a2ila 3amra 3ndi! Mse7 chi wa7d f l2i3dadat 3ad zid.',
    Emotion.curious,
    0.5,
  );

  static final recognitionOff = _l(
    'التعرف على الوجوه طافي فالإعدادات.',
    'Tta3rrof 3la lwjouh tafi f l2i3dadat.',
    Emotion.neutral,
    0.4,
  );
}
