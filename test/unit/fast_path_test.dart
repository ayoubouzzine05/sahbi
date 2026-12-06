import 'package:flutter_test/flutter_test.dart';
import 'package:sahbi/features/brain/fast_path.dart';
import 'package:sahbi/features/timers/timer_service.dart';

void main() {
  const p = FastPath();

  group('fast path: time and date', () {
    for (final q in [
      'ch7al f sa3a?',
      'chhal fsa3a',
      'sh7al sa3a daba',
      'شحال الساعة؟',
      'شحال فالساعة',
      'quelle heure il est',
      'what time is it',
    ]) {
      test('time: $q', () => expect(p.parse(q), isA<AskTime>()));
    }
    for (final q in [
      'chno nhar lyoum?',
      'ach men nhar lyoum',
      'شنو النهار اليوم',
      'اشمن نهار اليوم',
      'quel jour on est',
      'what is the date today',
    ]) {
      test('date: $q', () => expect(p.parse(q), isA<AskDate>()));
    }
    test('ordinary sentences are not fast-path', () {
      for (final q in [
        'kifach dayr?',
        'chno rayk f lmatch?',
        'شنو سميتك؟',
        'tell me a joke',
        'شحال من نجمة كاينة فالسما',
      ]) {
        expect(p.parse(q), isNull, reason: q);
      }
    });
  });

  group('fast path: timers', () {
    Duration? set(String q) => switch (p.parse(q)) {
      SetTimer(:final duration) => duration,
      _ => null,
    };
    test('digits and Darija number words', () {
      expect(set('dir minuteur 5 d9aye9'), const Duration(minutes: 5));
      expect(set('minuteur 10 min'), const Duration(minutes: 10));
      expect(set('timer khamsa d9aye9'), const Duration(minutes: 5));
      expect(
        set('دير ليا مينوتير ديال خمسة دقايق'),
        const Duration(minutes: 5),
      );
      expect(set('مينوتير ٣ دقايق'), const Duration(minutes: 3));
      expect(set('fakarni mn b3d 20 d9i9a'), const Duration(minutes: 20));
      expect(set('فكرني من بعد ربع ساعة'), const Duration(minutes: 15));
      expect(set('minuteur nss sa3a'), const Duration(minutes: 30));
      expect(set('timer 30 seconds'), const Duration(seconds: 30));
      expect(set('mets un minuteur de 2 minutes'), const Duration(minutes: 2));
      expect(set('minuteur d9i9tin'), const Duration(minutes: 2));
      expect(set('timer 1 hour'), const Duration(hours: 1));
    });
    test('cancel and time left', () {
      expect(p.parse('7ayed l minuteur'), isA<CancelTimer>());
      expect(p.parse('حيد المينوتير'), isA<CancelTimer>());
      expect(p.parse('annule le minuteur'), isA<CancelTimer>());
      expect(p.parse('ch7al ba9i f minuteur?'), isA<TimerLeft>());
      expect(p.parse('شحال باقي؟'), isA<TimerLeft>());
    });
    test('a reminder verb without a duration is left to the AI', () {
      expect(p.parse('fakarni nchri lkhobz'), isNull);
    });
  });

  group('lines', () {
    test('Moroccan clock: qsam steps, "ghir" from 40 minutes, part of day', () {
      expect(
        darijaClock(DateTime(2026, 11, 16, 15, 30)).ar,
        'تلاتة ونص د العشية',
      );
      expect(
        darijaClock(DateTime(2026, 11, 16, 15, 35)).ar,
        'تلاتة ونص وقسم د العشية',
      );
      expect(
        darijaClock(DateTime(2026, 11, 16, 15, 45)).ar,
        'ربعة غير ربع د العشية',
      );
      expect(
        darijaClock(DateTime(2026, 11, 16, 9, 5)).ar,
        'تسعود وقسم د الصباح',
      );
      expect(darijaClock(DateTime(2026, 11, 16, 0, 58)).ar, 'الوحدة د الليل');
      expect(darijaClock(DateTime(2026, 11, 16, 13, 0)).ar, 'الوحدة د النهار');
      expect(darijaClock(DateTime(2026, 11, 16, 13, 2)).approx, isTrue);
    });
    test('time and date lines speak words, show digits, no emoji in TTS', () {
      final t = FastLines.time(DateTime(2026, 11, 16, 15, 37));
      expect(t.display('darija'), contains('15:37'));
      expect(t.tts('darija'), 'الساعة دابا تلاتة ونص وقسم د العشية تقريبا');
      final d = FastLines.date(DateTime(2026, 11, 16));
      expect(d.display('darija'), contains('التنين 16 نونبر 2026'));
      expect(d.tts('darija'), 'اليوم التنين، سطاش نونبر');
      expect(d.tts('fr'), isNot(contains('📅')));
    });
    test('durations in Darija', () {
      expect(FastLines.duration(const Duration(minutes: 5)).ar, 'خمسة دقايق');
      expect(FastLines.duration(const Duration(minutes: 2)).ar, 'دقيقتين');
      expect(FastLines.duration(const Duration(minutes: 15)).ar, 'ربع ساعة');
      expect(FastLines.duration(const Duration(minutes: 20)).ar, 'عشرين دقيقة');
      expect(FastLines.duration(const Duration(hours: 2)).ar, 'ساعتين');
      expect(
        FastLines.timerSet(const Duration(minutes: 5)).tts('darija'),
        contains('خمسة دقايق'),
      );
    });
  });

  testWidgets('timer service rings once, cancel stops the rest', (t) async {
    final s = TimerService();
    final rung = <Duration>[];
    s.onDone = (x) => rung.add(x.duration);
    s.start(const Duration(seconds: 2));
    s.start(const Duration(seconds: 5));
    expect(s.timers.length, 2);
    expect(s.nextLeft! <= const Duration(seconds: 2), isTrue);
    await t.pump(const Duration(seconds: 3));
    expect(rung, [const Duration(seconds: 2)]);
    expect(s.cancelAll(), 1);
    await t.pump(const Duration(seconds: 5));
    expect(rung.length, 1);
    expect(s.nextLeft, isNull);
    s.dispose();
  });
}
