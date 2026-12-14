import 'dart:math' as math;

import '../brain/fast_path.dart' show darijaNumber;
import '../personality/emotion.dart';
import '../personality/personality_responses.dart';

/// What MIMO says around a focus session (Darija first; MSA, French and
/// English for the other reply languages).
abstract final class FocusLines {
  static final _r = math.Random();

  static ({String ar, String latin}) _n(int n) => darijaNumber(n);

  static String _minAr(int m) => m == 1
      ? 'دقيقة'
      : m == 2
      ? 'دقيقتين'
      : '${_n(m).ar} ${m <= 10 ? 'دقايق' : 'دقيقة'}';
  static String _minLa(int m) => m == 1
      ? 'd9i9a'
      : m == 2
      ? 'd9i9tin'
      : '${_n(m).latin} ${m <= 10 ? 'd9aye9' : 'd9i9a'}';

  static Line started(int workMin, int restMin, int rounds) => Line(
    darijaAr:
        '🎯 يالاه! ${_minAr(workMin)} د التركيز. أنا غادي نسكت ونبقى معاك، ومن بعد ${_minAr(restMin)} د الراحة.',
    darijaLatin:
        '🎯 Yallah! ${_minLa(workMin)} d tterkiz. Ana ghadi nskt w nb9a m3ak, w mn b3d ${_minLa(restMin)} d rra7a.',
    msa:
        '🎯 هيا! $workMin دقيقة من التركيز. سأبقى صامتا بجانبك، ثم $restMin دقائق راحة.',
    fr: '🎯 C’est parti ! $workMin min de concentration. Je reste silencieux à côté de toi, puis $restMin min de pause.',
    en: '🎯 Let’s go! $workMin minutes of focus. I’ll stay quiet next to you, then a $restMin-minute break.',
    emotion: Emotion.happy,
    intensity: 0.6,
  );

  static Line workDone(int round, int rounds, int restMin) {
    final lines = [
      Line(
        darijaAr:
            '🎉 برافو عليك! كملتي الراوند ${_n(round).ar} من ${_n(rounds).ar}. دابا ${_minAr(restMin)} د الراحة: شرب شوية د الما وتحرك شوية.',
        darijaLatin:
            '🎉 Bravo 3lik! Kmmlti round ${_n(round).latin} mn ${_n(rounds).latin}. Daba ${_minLa(restMin)} d rra7a: chrb chwiya d lma w t7rrek chwiya.',
        msa:
            '🎉 أحسنت! أنهيت الجولة $round من $rounds. الآن $restMin دقائق راحة: اشرب الماء وتحرك قليلا.',
        fr: '🎉 Bravo ! Round $round sur $rounds terminé. Pause de $restMin min : bois un peu d’eau et bouge.',
        en: '🎉 Well done! Round $round of $rounds finished. $restMin-minute break now: drink some water and stretch.',
        emotion: Emotion.happy,
        intensity: 0.9,
      ),
      Line(
        darijaAr:
            '🎉 صافي، سالا الراوند ${_n(round).ar}! نتا واعر. نوض تمشى شوية، ${_minAr(restMin)} ونرجعو.',
        darijaLatin:
            '🎉 Safi, sala round ${_n(round).latin}! Nta wa3er. Noud tmcha chwiya, ${_minLa(restMin)} w nrj3o.',
        msa:
            '🎉 انتهت الجولة $round! أنت رائع. قم وتمش قليلا، $restMin دقائق ونعود.',
        fr: '🎉 Round $round terminé ! T’es fort. Lève-toi, marche un peu, on reprend dans $restMin min.',
        en: '🎉 Round $round done! You rock. Get up and walk a bit, back in $restMin minutes.',
        emotion: Emotion.happy,
        intensity: 0.9,
      ),
    ];
    return lines[_r.nextInt(lines.length)];
  }

  static Line restDone(int round, int workMin) => Line(
    darijaAr:
        '⏰ سالات الراحة! يالاه نرجعو، الراوند ${_n(round).ar}: ${_minAr(workMin)} د التركيز.',
    darijaLatin:
        '⏰ Salat rra7a! Yallah nrj3o, round ${_n(round).latin}: ${_minLa(workMin)} d tterkiz.',
    msa: '⏰ انتهت الراحة! هيا نعود، الجولة $round: $workMin دقيقة من التركيز.',
    fr: '⏰ Fin de la pause ! On reprend, round $round : $workMin min de concentration.',
    en: '⏰ Break’s over! Back to it, round $round: $workMin minutes of focus.',
    emotion: Emotion.curious,
    intensity: 0.6,
  );

  static Line allDone(int rounds, int minutes) => Line(
    darijaAr:
        '🏆 ${_n(rounds).ar} د الراوندات! ركزتي ${_minAr(minutes)}. نتا بطل اليوم، تستاهل شي أتاي زوين!',
    darijaLatin:
        '🏆 ${_n(rounds).latin} d rawndat! Rkkzti ${_minLa(minutes)}. Nta batal lyoum, tsthel chi atay zwin!',
    msa: '🏆 $rounds جولات! ركزت $minutes دقيقة. أنت بطل اليوم، تستحق كأس شاي!',
    fr: '🏆 $rounds rounds ! $minutes minutes de concentration. Champion du jour, tu mérites un bon thé !',
    en: '🏆 $rounds rounds! $minutes minutes of focus. Champion of the day, you deserve a nice tea!',
    emotion: Emotion.happy,
    intensity: 1.0,
  );

  static Line stopped(int minutes) => minutes <= 0
      ? const Line(
          darijaAr: 'صافي، وقفنا التركيز. ملي تبغي نعاودو، غير قول ليا.',
          darijaLatin: 'Safi, w9fna tterkiz. Mli tbghi n3awdo, ghir goul lia.',
          msa: 'حسنا، أوقفنا التركيز. عندما تريد نعيد، قل لي فقط.',
          fr: 'OK, on arrête. Quand tu veux recommencer, dis-le-moi.',
          en: 'OK, focus stopped. Tell me when you want to go again.',
          emotion: Emotion.neutral,
          intensity: 0.4,
        )
      : Line(
          darijaAr:
              'صافي، وقفنا. ركزتي ${_minAr(minutes)}، ماشي خايب! ملي تبغي نكملو، أنا هنا.',
          darijaLatin:
              'Safi, w9fna. Rkkzti ${_minLa(minutes)}, machi khayb! Mli tbghi nkmmlo, ana hna.',
          msa: 'حسنا، توقفنا. ركزت $minutes دقيقة، ليس سيئا! أنا هنا متى أردت.',
          fr: 'OK, on arrête. $minutes minutes de concentration, pas mal ! Je suis là quand tu veux.',
          en: 'OK, stopped. $minutes minutes of focus, not bad! I’m here when you want more.',
          emotion: Emotion.happy,
          intensity: 0.5,
        );

  static Line status(String phase, int leftMin, int round, int rounds) {
    final rest = phase == 'rest';
    final m = leftMin < 1 ? 1 : leftMin;
    return Line(
      darijaAr: rest
          ? '☕ باقي ${_minAr(m)} د الراحة.'
          : '🎯 باقي ${_minAr(m)} فالراوند ${_n(round).ar} من ${_n(rounds).ar}. صبر شوية!',
      darijaLatin: rest
          ? '☕ Ba9i ${_minLa(m)} d rra7a.'
          : '🎯 Ba9i ${_minLa(m)} f round ${_n(round).latin} mn ${_n(rounds).latin}. Sber chwiya!',
      msa: rest
          ? '☕ بقيت $m دقائق من الراحة.'
          : '🎯 بقيت $m دقيقة في الجولة $round من $rounds.',
      fr: rest
          ? '☕ Encore $m min de pause.'
          : '🎯 Encore $m min dans le round $round sur $rounds.',
      en: rest
          ? '☕ $m minutes of break left.'
          : '🎯 $m minutes left in round $round of $rounds.',
      emotion: Emotion.curious,
      intensity: 0.4,
    );
  }

  static const notRunning = Line(
    darijaAr: 'ما كاين حتى تركيز دابا. قول ليا "يالاه نركزو" ونبداو.',
    darijaLatin: 'Ma kayn 7ta terkiz daba. Goul lia "yallah nrkkzo" w nbdaw.',
    msa: 'لا توجد جلسة تركيز الآن. قل "هيا نركز" ونبدأ.',
    fr: 'Pas de session en cours. Dis « on se concentre » pour commencer.',
    en: 'No focus session right now. Say “let’s focus” to start one.',
    emotion: Emotion.neutral,
    intensity: 0.3,
  );

  static Line today(int rounds) => rounds == 0
      ? notRunning
      : Line(
          darijaAr: 'اليوم درنا ${_n(rounds).ar} د الراوندات د التركيز. زوين!',
          darijaLatin:
              'Lyoum derna ${_n(rounds).latin} d rawndat d tterkiz. Zwin!',
          msa: 'اليوم أنجزنا $rounds جولات تركيز. رائع!',
          fr: 'Aujourd’hui : $rounds rounds de concentration. Super !',
          en: 'Today: $rounds focus rounds. Nice!',
          emotion: Emotion.happy,
          intensity: 0.6,
        );
}
