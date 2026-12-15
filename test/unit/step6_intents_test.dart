import 'package:flutter_test/flutter_test.dart';
import 'package:sahbi/features/focus/focus_session.dart';
import 'package:sahbi/features/together/together_intents.dart';
import 'package:sahbi/features/together/together_skills.dart';

void main() {
  const p = TogetherParser();

  group('focus commands', () {
    for (final t in [
      'yallah nrkkzo',
      'bghit nrkkez',
      'pomodoro',
      'dir lia pomodoro',
      'نركزو شوية',
      'بغيت نقرا',
      'bghit n9ra',
      '3awni nraje3',
      'khdem m3aya',
      'on se concentre',
      'lets focus',
    ]) {
      test('"$t" starts a session', () {
        final i = p.parse(t);
        expect(i, isA<FocusStart>(), reason: t);
        expect((i as FocusStart).work, isNull);
      });
    }

    test('a length is taken from the sentence', () {
      final i = p.parse('nrkkzo 50 d9i9a') as FocusStart;
      expect(i.work, const Duration(minutes: 50));
      final j = p.parse('pomodoro 3 sa3at') as FocusStart;
      expect(j.work, isNull, reason: 'more than 2 hours: default');
    });

    for (final t in [
      'w9ef tterkiz',
      'stop focus',
      'safi pomodoro',
      'وقف التركيز',
    ]) {
      test('"$t" stops', () => expect(p.parse(t), isA<FocusStop>()));
    }

    for (final t in ['ch7al ba9i f pomodoro', 'شحال باقي فالتركيز']) {
      test('"$t" asks the status', () {
        expect(p.parse(t), isA<FocusStatus>());
      });
    }

    test('"chno howa pomodoro?" is a question for the AI', () {
      expect(p.parse('chno howa pomodoro?'), isNull);
      expect(p.parse("c'est quoi la concentration"), isNull);
    });

    test('"ch7al b9a?" alone', () {
      expect(TogetherParser.asksLeft('ch7al b9a?'), isTrue);
      expect(TogetherParser.asksLeft('شحال باقي'), isTrue);
      expect(
        TogetherParser.asksLeft('ch7al b9a mn flous f lbanka dyali daba'),
        isFalse,
      );
    });
  });

  group('the other MIMO', () {
    FriendChat chat(String t) => p.parse(t) as FriendChat;
    test('scripts by topic', () {
      expect(chat('hder m3a sa7bek').script, isNull);
      expect(chat('l3eb m3a mimo lakhor').script, isNull);
      expect(chat('goul l sa7bek nokta').script, 'joke');
      expect(chat('dir 7ajitek m3a sa7bek').script, 'riddle');
      expect(chat('chte7 m3a sa7bek').script, 'dance');
      expect(chat('hder m3a sa7bek 3la lkoura').script, 'football');
      expect(chat('3red 3la sa7bek atay').script, 'tea');
      expect(chat('sallem 3la sa7bek').script, 'greet');
      expect(chat('هضر مع صاحبك').script, isNull);
      expect(chat('parle à ton ami').script, isNull);
      expect(chat('talk to your friend').script, isNull);
    });

    test('who is around', () {
      expect(p.parse('fin sa7bek?'), isA<FriendWho>());
      expect(p.parse('wach kayn mimo lakhor?'), isA<FriendWho>());
    });

    test('unrelated sentences are left alone', () {
      for (final t in [
        'chno smitek',
        'ch7al sa3a',
        'wach nta sa7bi',
        'safi',
        'minuteur 5 d9aye9',
        'fiqni f 7',
        'chno l jaw lyoum',
        'bghit nchouf match dyal raja',
      ]) {
        expect(p.parse(t), isNull, reason: t);
      }
    });
  });

  group('sums', () {
    double? r(String t) => (p.parse(t) as Calc).result;
    test('Darija, Arabic, French, English', () {
      expect(r('ch7al 7 f 8'), 56);
      expect(r('ch7al 12 zayd 30'), 42);
      expect(r('12+30'), 42);
      expect(r('شحال 9 ضرب 6'), 54);
      expect(r('شحال ١٠٠ ناقص ٣٧'), 63);
      expect(r('combien 10 fois 3'), 30);
      expect(r('what is 81 / 9'), 9);
      expect(r('7seb 2,5 x 4'), 10);
      expect(r('ch7al 10 3la 4'), 2.5);
    });

    test('division by zero has no result', () {
      expect((p.parse('ch7al 5 3la 0') as Calc).result, isNull);
      final l = TogetherSkills.calc(p.parse('ch7al 5 3la 0') as Calc);
      expect(l.darijaLatin, contains('sifr'));
    });

    test('the answer line reads well', () {
      final l = TogetherSkills.calc(p.parse('ch7al 7 f 8') as Calc);
      expect(l.darijaAr, contains('56'));
      expect(l.ttsDarija, contains('ضرب'));
      final h = TogetherSkills.calc(p.parse('ch7al 10 3la 3') as Calc);
      expect(h.darijaLatin, contains('3.33'));
    });
  });

  test('what works without internet', () {
    expect(p.parse('chno t9der dir bla internet?'), isA<OfflineWhat>());
    expect(p.parse('شنو تقدر دير بلا انترنيت'), isA<OfflineWhat>());
    expect(p.parse('what can you do offline'), isA<OfflineWhat>());
  });

  group('skills', () {
    late FocusSession focus;
    late bool timers;
    TogetherSkills make() {
      focus = FocusSession();
      timers = false;
      addTearDown(focus.dispose);
      return TogetherSkills(
        focus: focus,
        friends: () => null,
        focusMinutes: () => 20,
        breakMinutes: () => 4,
        friendsEnabled: () => false,
        timersRunning: () => timers,
      );
    }

    test('start, status, stop', () {
      final s = make();
      final a = s.handle('yallah nrkkzo')!;
      expect(a.line, isNotNull);
      expect(focus.active, isTrue);
      expect(focus.work, const Duration(minutes: 20));
      expect(focus.rest, const Duration(minutes: 4));
      expect(s.handle('ch7al b9a?')!.line!.en, contains('20'));
      timers = true;
      expect(s.handle('ch7al b9a?'), isNull, reason: 'the timer answers');
      expect(s.handle('w9ef tterkiz')!.line, isNotNull);
      expect(focus.active, isFalse);
      expect(s.handle('ch7al b9a?'), isNull);
    });

    test('friends switched off', () {
      final s = make();
      expect(
        s.handle('hder m3a sa7bek')!.line,
        same(TogetherSkills.friendsOff),
      );
      expect(s.handle('fin sa7bek?'), isNull, reason: 'the AI answers');
    });

    test('no friend on the Wi-Fi: MIMO talks for real to the one in front', () {
      focus = FocusSession();
      addTearDown(focus.dispose);
      var inPerson = 0;
      var possible = true;
      final s = TogetherSkills(
        focus: focus,
        friends: () => null,
        focusMinutes: () => 25,
        breakMinutes: () => 5,
        friendsEnabled: () => true,
        timersRunning: () => false,
        talkInPerson: () {
          inPerson++;
          return possible;
        },
      );
      final r = s.handle('hder m3a sa7bek')!;
      expect(r.line, isNull, reason: 'the opener is the answer');
      expect(inPerson, 1);
      possible = false;
      expect(
        s.handle('hder m3a mimo lakhor')!.line,
        same(TogetherSkills.noFriend),
      );
    });

    test('anything else goes on to the normal pipeline', () {
      final s = make();
      expect(s.handle('3awd lia chi 7ikaya'), isNull);
    });
  });
}
