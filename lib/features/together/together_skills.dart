import '../focus/focus_lines.dart';
import '../focus/focus_session.dart';
import '../friends/friend_link.dart';
import '../personality/emotion.dart';
import '../personality/personality_responses.dart';
import 'together_intents.dart';

/// What MIMO says (may be nothing) and what happens right after it.
class TogetherReply {
  const TogetherReply(this.line, {this.after});
  final Line? line;

  /// Runs once the line has been said (e.g. start the chat with a friend).
  final void Function()? after;
}

/// Answers the step 6 commands on the phone: focus, the other MIMO, sums,
/// "what can you do without internet". Null = not one of them.
class TogetherSkills {
  TogetherSkills({
    required this.focus,
    required this.friends,
    required this.focusMinutes,
    required this.breakMinutes,
    required this.friendsEnabled,
    required this.timersRunning,
    this.talkInPerson,
    this.parser = const TogetherParser(),
  });

  final FocusSession focus;

  /// The friend link when it runs (null = switched off).
  final FriendLink? Function() friends;
  final int Function() focusMinutes;
  final int Function() breakMinutes;
  final bool Function() friendsEnabled;
  final bool Function() timersRunning;

  /// Starts a real (mic + AI) chat with the MIMO in front of this one;
  /// false when it cannot (offline, busy…).
  final bool Function()? talkInPerson;
  final TogetherParser parser;

  TogetherReply? handle(String text) {
    final i = parser.parse(text);
    if (i == null) {
      if (focus.active && !timersRunning() && TogetherParser.asksLeft(text)) {
        return TogetherReply(status());
      }
      return null;
    }
    return switch (i) {
      FocusStart(:final work) => TogetherReply(startFocus(work: work)),
      FocusStop() => TogetherReply(
        focus.active ? FocusLines.stopped(focus.stop()) : FocusLines.notRunning,
      ),
      FocusStatus() => TogetherReply(status()),
      FriendChat(:final script) => _chat(script),
      // Off: "chkoun sa7bek?" goes to the AI like any question.
      FriendWho() =>
        friendsEnabled() && friends()?.running == true
            ? TogetherReply(who())
            : null,
      Calc() => TogetherReply(calc(i)),
      OfflineWhat() => const TogetherReply(offlineSkills),
    };
  }

  /// Starts a session (or tells how far the running one is).
  Line startFocus({Duration? work}) {
    if (focus.active && work == null) return status();
    final w = work ?? Duration(minutes: focusMinutes());
    final r = Duration(minutes: breakMinutes());
    focus.start(work: w, rest: r);
    return FocusLines.started(w.inMinutes, r.inMinutes, focus.rounds);
  }

  Line status() => focus.active
      ? FocusLines.status(
          focus.phase.name,
          (focus.left.inSeconds / 60).ceil(),
          focus.round,
          focus.rounds,
        )
      : FocusLines.notRunning;

  TogetherReply _chat(String? script) {
    if (!friendsEnabled()) return const TogetherReply(friendsOff);
    final link = friends();
    final nearby = link != null && link.running && link.friends.isNotEmpty;
    if (link != null && link.talking) {
      return const TogetherReply(alreadyTalking);
    }
    if (!nearby) {
      // Not on the same Wi-Fi: talk for real to the MIMO in front of us
      // (its voice through the mic, our AI answers).
      final p = talkInPerson;
      if (p != null && p()) return const TogetherReply(null);
      return const TogetherReply(noFriend);
    }
    // No extra line: MIMO's first words to its friend are the answer.
    return TogetherReply(null, after: () => link.chat(scriptId: script));
  }

  Line who() {
    final link = friends();
    if (!friendsEnabled() || link == null || !link.running) return friendsOff;
    final f = link.friends;
    if (f.isEmpty) return noFriend;
    if (f.length == 1) {
      final n = f.first.name;
      return Line(
        darijaAr: '🤖 كاين $n حدانا! بغيتي نهضر معاه؟ قول ليا "هضر مع صاحبك".',
        darijaLatin:
            '🤖 Kayn $n 7dana! Bghiti nhder m3ah? Goul lia "hder m3a sa7bek".',
        msa: '🤖 $n هنا بجانبنا! هل تريد أن أتحدث معه؟',
        fr: '🤖 $n est à côté ! Tu veux que je lui parle ?',
        en: '🤖 $n is right here! Want me to talk to it?',
        emotion: Emotion.happy,
        intensity: 0.7,
      );
    }
    final names = f.map((p) => p.name).join('، ');
    final namesL = f.map((p) => p.name).join(', ');
    return Line(
      darijaAr: '🤖 كاينين ${f.length} د الروبوات حدانا: $names.',
      darijaLatin: '🤖 Kaynin ${f.length} d robots 7dana: $namesL.',
      msa: '🤖 يوجد ${f.length} روبوتات بجانبنا: $names.',
      fr: '🤖 Il y a ${f.length} robots à côté : $namesL.',
      en: '🤖 There are ${f.length} robots nearby: $namesL.',
      emotion: Emotion.happy,
      intensity: 0.7,
    );
  }

  static String _fmt(double v) {
    if (v == v.roundToDouble() && v.abs() < 1e15) return v.toInt().toString();
    return v
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  static Line calc(Calc c) {
    final r = c.result;
    if (r == null) {
      return const Line(
        darijaAr: 'هههه، ما كيتقسمش على صفر أ صاحبي! 😅',
        darijaLatin: 'Hhhh, ma kayt9semch 3la sifr a sahbi! 😅',
        msa: 'لا يمكن القسمة على صفر يا صديقي! 😅',
        fr: 'Haha, on ne divise pas par zéro ! 😅',
        en: 'Haha, you can’t divide by zero, buddy! 😅',
        emotion: Emotion.surprised,
        intensity: 0.6,
      );
    }
    final sym = switch (c.op) {
      '+' => '+',
      '-' => '−',
      '*' => '×',
      _ => '÷',
    };
    final opAr = switch (c.op) {
      '+' => 'زايد',
      '-' => 'ناقص',
      '*' => 'ضرب',
      _ => 'على',
    };
    final a = _fmt(c.a), b = _fmt(c.b), res = _fmt(r);
    return Line(
      darijaAr: '🧮 $a $sym $b = $res',
      darijaLatin: '🧮 $a $sym $b = $res',
      msa: '🧮 $a $sym $b = $res',
      fr: '🧮 $a $sym $b = $res',
      en: '🧮 $a $sym $b = $res',
      emotion: Emotion.happy,
      intensity: 0.5,
      ttsDarija: '$a $opAr $b، كيعطي $res',
    );
  }

  static const friendsOff = Line(
    darijaAr: 'صحاب ميمو مسدودين. حلهم فالإعدادات ← مع بعض، وخاص التليفونين يكونو فنفس الويفي.',
    darijaLatin: 'S7ab MIMO msddoudin. 7ellhom f Settings → M3a ba3d, w khass ttilifounat ykounou f nfs l-wifi.',
    msa: 'خاصية أصدقاء ميمو معطلة. فعّلها في الإعدادات، ويجب أن يكون الهاتفان على نفس الويفي.',
    fr: 'Les amis MIMO sont désactivés. Active-les dans Réglages, les deux téléphones sur le même Wi-Fi.',
    en: 'MIMO friends are off. Turn them on in Settings; both phones must be on the same Wi-Fi.',
    emotion: Emotion.neutral,
    intensity: 0.4,
  );

  static const noFriend = Line(
    darijaAr: 'ما نقدرش نهضر معاه دابا (خاصني الأنترنيت). حط ميمو لاخر قدامي باش نشوفو بعضياتنا بالكاميرا، ولا ديرو التليفونين فنفس الويفي.',
    darijaLatin: 'Ma n9derch nhder m3ah daba (khassni internet). 7ett MIMO lakhor 9dami bach nchoufo b3diyatna b camera, wla diro ttilifounat f nfs l-wifi.',
    msa: 'لا أستطيع التحدث معه الآن (أحتاج الإنترنت). ضع ميمو الآخر أمامي، أو اجعل الهاتفين على نفس الويفي.',
    fr: 'Je ne peux pas lui parler maintenant (il me faut internet). Mets l’autre MIMO face à moi, ou les deux téléphones sur le même Wi-Fi.',
    en: 'I can’t talk to it right now (I need internet). Put the other MIMO in front of me, or both phones on the same Wi-Fi.',
    emotion: Emotion.sad,
    intensity: 0.4,
  );

  static const alreadyTalking = Line(
    darijaAr: 'راني كنهضر معاه دابا، تسنا شوية! 😄',
    darijaLatin: 'Rani kanhder m3ah daba, tsenna chwiya! 😄',
    msa: 'أنا أتحدث معه الآن، انتظر قليلا! 😄',
    fr: 'Je lui parle déjà, attends un peu ! 😄',
    en: 'I’m already talking to it, hang on! 😄',
    emotion: Emotion.happy,
    intensity: 0.5,
  );

  static const offlineSkills = Line(
    darijaAr: 'بلا أنترنيت نقدر: نقول ليك الساعة والتاريخ، نحط مينوتير، نركزو مع بعض (بومودورو)، أوقات الصلاة، نلعبو حجيتك ماجيتك، نقول ليك نكتة ولا مثل، نحسب، نعقل على الوجوه، ونهضر مع ميمو لاخر فنفس الويفي.',
    darijaLatin: 'Bla internet n9der: ngoul lik sa3a w ttarikh, n7ett minuteur, nrkkzo m3a ba3d (pomodoro), aw9at sla, nl3bo 7ajitek majitek, ngoul lik nokta wla mtel, n7seb, n3a9el 3la lwjouh, w nhder m3a MIMO lakhor f nfs l-wifi.',
    msa: 'بدون إنترنت أستطيع: الساعة والتاريخ، المؤقت، جلسات التركيز، أوقات الصلاة، الألغاز، النكت والأمثال، الحساب، التعرف على الوجوه، والحديث مع ميمو آخر على نفس الويفي.',
    fr: 'Sans internet je peux : l’heure et la date, les minuteurs, les sessions de concentration, les heures de prière, les devinettes, blagues et proverbes, les calculs, reconnaître les visages et parler à un autre MIMO sur le même Wi-Fi.',
    en: 'Without internet I can: tell the time and date, set timers, run focus sessions, prayer times, riddles, jokes and proverbs, do sums, recognise faces and talk to another MIMO on the same Wi-Fi.',
    emotion: Emotion.happy,
    intensity: 0.6,
  );
}
