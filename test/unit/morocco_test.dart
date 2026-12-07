import 'package:flutter_test/flutter_test.dart';
import 'package:sahbi/features/brain/fast_path.dart';
import 'package:sahbi/features/games/game_bank.dart';
import 'package:sahbi/features/games/game_session.dart';
import 'package:sahbi/features/morocco/amthal.dart';
import 'package:sahbi/features/morocco/cities.dart';
import 'package:sahbi/features/morocco/football_watch.dart';
import 'package:sahbi/features/morocco/hijri.dart';
import 'package:sahbi/features/morocco/kelma.dart';
import 'package:sahbi/features/morocco/morocco_day.dart';
import 'package:sahbi/features/morocco/morocco_watch.dart';
import 'package:sahbi/features/morocco/prayer_times.dart';
import 'package:sahbi/features/settings/app_settings.dart';

void main() {
  group('prayer times (aladhan method 21, UTC, ±1 min)', () {
    void check(
      String city,
      DateTime day,
      List<String> expected, // fajr sunrise dhuhr asr maghrib isha
    ) {
      final c = cityById(city);
      final t = PrayerTimes.compute(day, c.lat, c.lng);
      for (var i = 0; i < Prayer.values.length; i++) {
        final p = Prayer.values[i];
        final parts = expected[i].split(':');
        final want = DateTime.utc(
          day.year,
          day.month,
          day.day,
          int.parse(parts[0]),
          int.parse(parts[1]),
        );
        final got = t[p].toUtc();
        expect(
          got.difference(want).inSeconds.abs(),
          lessThanOrEqualTo(90),
          reason: '$city ${p.name}: got $got want $want',
        );
      }
    }

    test('Casablanca 16 Nov 2026', () {
      check('casablanca', DateTime(2026, 11, 16), [
        '05:32',
        '07:03',
        '12:20',
        '15:08',
        '17:32',
        '18:48',
      ]);
    });
    test('Tanger 16 Nov 2026', () {
      check('tanger', DateTime(2026, 11, 16), [
        '05:27',
        '07:00',
        '12:13',
        '14:56',
        '17:21',
        '18:39',
      ]);
    });
    test('Agadir 16 Nov 2026', () {
      check('agadir', DateTime(2026, 11, 16), [
        '05:37',
        '07:05',
        '12:28',
        '15:21',
        '17:46',
        '18:59',
      ]);
    });
    test('Casablanca 20 Jun 2026', () {
      check('casablanca', DateTime(2026, 6, 20), [
        '03:30',
        '05:20',
        '12:37',
        '16:16',
        '19:48',
        '21:20',
      ]);
    });
    test('cities are unique and in Morocco', () {
      final ids = moroccoCities.map((c) => c.id).toSet();
      expect(ids.length, moroccoCities.length);
      for (final c in moroccoCities) {
        expect(c.lat, inInclusiveRange(20.0, 36.5));
        expect(c.lng, inInclusiveRange(-17.5, -1.0));
      }
      expect(cityById('nowhere').id, 'casablanca');
    });
  });

  group('Moroccan Hijri calendar (Habous announcements)', () {
    final anchors = <DateTime, HijriDate>{
      DateTime(2026, 1, 21): const HijriDate(1447, 8, 1),
      DateTime(2026, 2, 18): const HijriDate(1447, 8, 29),
      DateTime(2026, 2, 19): const HijriDate(1447, 9, 1),
      DateTime(2026, 3, 20): const HijriDate(1447, 9, 30),
      DateTime(2026, 3, 21): const HijriDate(1447, 10, 1),
      DateTime(2026, 5, 18): const HijriDate(1447, 12, 1),
      DateTime(2026, 5, 27): const HijriDate(1447, 12, 10),
      DateTime(2026, 11, 10): const HijriDate(1448, 5, 29),
      DateTime(2026, 11, 11): const HijriDate(1448, 6, 1),
      DateTime(2026, 11, 16): const HijriDate(1448, 6, 6),
    };
    anchors.forEach((g, h) {
      test('$g = $h', () => expect(Hijri.of(g), h));
    });
    test('offset shifts the day', () {
      expect(Hijri.of(DateTime(2026, 11, 16), offset: 1).day, 7);
      expect(Hijri.of(DateTime(2026, 11, 16), offset: -1).day, 5);
    });
  });

  group('proverbs and words', () {
    test('amthal: enough, unique, complete', () {
      expect(amthal.length, greaterThanOrEqualTo(15));
      expect(amthal.map((m) => m.ar).toSet().length, amthal.length);
      for (final m in amthal) {
        expect(m.ar.trim(), isNotEmpty);
        expect(m.latin.trim(), isNotEmpty);
        expect(m.meaningAr.trim(), isNotEmpty);
      }
    });
    test('kelmat: enough, unique, complete', () {
      expect(kelmat.length, greaterThanOrEqualTo(15));
      expect(kelmat.map((k) => k.word).toSet().length, kelmat.length);
      for (final k in kelmat) {
        expect(k.latin.trim(), isNotEmpty);
        expect(k.meaningAr.trim(), isNotEmpty);
      }
    });
  });

  group('fast path: Moroccan questions', () {
    const p = FastPath();
    void expectPrayer(String q, Prayer? want) {
      final r = p.parse(q);
      expect(r, isA<AskPrayer>(), reason: q);
      expect((r! as AskPrayer).prayer, want, reason: q);
    }

    test('one prayer', () {
      expectPrayer('fo9ach l3asr?', Prayer.asr);
      expectPrayer('wa9tach lmaghrib', Prayer.maghrib);
      expectPrayer('fo9ach l3cha dyal salat', Prayer.isha);
      expectPrayer('fo9ach lfajr', Prayer.fajr);
      expectPrayer('فوقاش الظهر؟', Prayer.dhuhr);
    });
    test('next prayer', () {
      expectPrayer('chmen salat jaya?', null);
      expectPrayer('salat jaya', null);
    });
    test('all prayers', () {
      expect(p.parse('mwa9it salat'), isA<AskAllPrayers>());
    });
    test('Ramadan, Hijri, proverb, word', () {
      expect(p.parse('ch7al ba9i l ftour?'), isA<AskFtour>());
      expect(p.parse('fo9ach s7our'), isA<AskS7our>());
      expect(p.parse('chhal ba9i l ramadan'), isA<AskRamadan>());
      expect(p.parse('ch7al lhijri lyoum'), isA<AskHijri>());
      expect(p.parse('3tini chi mtel'), isA<AskProverb>());
      expect(p.parse('kelma dyal lyoum'), isA<AskWord>());
    });
    test('dinner is not Isha', () {
      final r = p.parse('chno kayn f l3cha?');
      expect(r, isNot(isA<AskPrayer>()));
    });
    test('time and timer phrases still work', () {
      expect(p.parse('ch7al f sa3a?'), isA<AskTime>());
      expect(p.parse('ach men nhar lyoum'), isA<AskDate>());
      expect(p.parse('dir minuteur 5 d9aye9'), isA<SetTimer>());
    });
  });

  group('MoroccoDay', () {
    MoroccoDay day(DateTime now, {String city = 'casablanca'}) =>
        MoroccoDay(cityId: () => city, hijriOffset: () => 0, clock: () => now);

    test('after Isha the next prayer is tomorrow Fajr', () {
      final now = DateTime(2026, 11, 16, 23, 30);
      final (p, at) = day(now).nextPrayer(now);
      expect(p, Prayer.fajr);
      expect(at.day, 17);
    });
    test('the next prayer skips sunrise', () {
      final m = day(DateTime(2026, 11, 16));
      final fajr = m.prayers(DateTime(2026, 11, 16))[Prayer.fajr]!;
      final (p, _) = m.nextPrayer(fajr.add(const Duration(minutes: 5)));
      expect(p, Prayer.dhuhr);
    });
    test('events', () {
      expect(day(DateTime(2026, 3, 21)).event()!.id, contains('Fitr'));
      expect(day(DateTime(2026, 5, 27)).event()!.id, contains('Adha'));
      expect(day(DateTime(2026, 11, 18)).event(), isNotNull);
      expect(day(DateTime(2026, 11, 16)).event(), isNull);
    });
    test('ftour outside Ramadan', () {
      final now = DateTime(2026, 11, 16, 12);
      final l = day(now).ftourLine(now);
      expect(l.darijaLatin, contains('Machi Ramadan'));
    });
    test('app state in and out of Ramadan', () {
      final r = DateTime(2026, 3, 1, 14);
      expect(day(r).appState(r), contains('RAMADAN'));
      expect(day(r).appState(r), contains('fasting time now'));
      final n = DateTime(2026, 11, 16, 14);
      final s = day(n).appState(n);
      expect(s, isNot(contains('RAMADAN')));
      expect(s, contains('Casablanca'));
      expect(s.length, lessThan(380));
    });
    test('lines are not empty', () {
      final n = DateTime(2026, 11, 16, 14);
      final m = day(n);
      for (final l in [
        m.nextPrayerLine(n),
        m.allPrayers(n),
        m.hijriLine(n),
        m.s7ourLine(n),
        m.ramadanLine(n),
        m.mtelLine(ofTheDay: true),
        m.kelmaLine(),
        MoroccoDay.prayerCall(Prayer.asr),
      ]) {
        expect(l.darijaAr.trim(), isNotEmpty);
        expect(l.darijaLatin.trim(), isNotEmpty);
      }
    });
  });

  group('MoroccoWatch', () {
    MoroccoWatch watch(DateTime Function() clock, AppSettings s) =>
        MoroccoWatch(
          day: MoroccoDay(
            cityId: () => 'casablanca',
            hijriOffset: () => 0,
            clock: clock,
          ),
          settings: () => s,
        );

    test('prayer call only when switched on, once', () {
      final d = MoroccoDay(cityId: () => 'casablanca', hijriOffset: () => 0);
      final asr = d.prayers(DateTime(2026, 11, 16))[Prayer.asr]!;
      final now = asr.add(const Duration(minutes: 1));
      expect(watch(() => now, const AppSettings()).timed(now), isNull);
      final w = watch(() => now, const AppSettings(prayerReminders: true));
      final t = w.timed(now)!;
      expect(t.key, 'pray-asr');
      w.markDone(t.key, now);
      expect(w.timed(now), isNull);
      // Too late: not said 10 minutes after.
      final w2 = watch(() => now, const AppSettings(prayerReminders: true));
      expect(w2.timed(asr.add(const Duration(minutes: 10))), isNull);
    });
    test('ftour lines in Ramadan', () {
      final d = MoroccoDay(cityId: () => 'casablanca', hijriOffset: () => 0);
      final ftour = d.prayers(DateTime(2026, 3, 1))[Prayer.maghrib]!;
      final soon = ftour.subtract(const Duration(minutes: 9));
      final w = watch(() => soon, const AppSettings());
      expect(w.timed(soon)!.key, 'ftour-soon');
      final at = ftour.add(const Duration(minutes: 1));
      expect(w.timed(at)!.key, 'ftour');
      final off = watch(() => at, const AppSettings(ramadanMode: false));
      expect(off.timed(at), isNull);
    });
    test('daily lines: event, then word, then proverb; reset next day', () {
      final morning = DateTime(2026, 11, 18, 9);
      final w = watch(() => morning, const AppSettings());
      expect(w.daily(morning)!.key, 'event');
      w.markDone('event', morning);
      expect(w.daily(morning), isNull); // word from 10:00
      final noon = DateTime(2026, 11, 18, 12);
      expect(w.daily(noon)!.key, 'kelma');
      w.markDone('kelma', noon);
      final eve = DateTime(2026, 11, 18, 17);
      expect(w.daily(eve)!.key, 'mtel');
      w.markDone('mtel', eve);
      expect(w.daily(eve), isNull);
      final next = DateTime(2026, 11, 19, 11);
      expect(w.daily(next)!.key, 'kelma');
      final saved = MoroccoWatch(
        day: w.day,
        settings: w.settings,
        saved: w.toJson(),
      );
      w.markDone('kelma', next);
      final saved2 = MoroccoWatch(
        day: w.day,
        settings: w.settings,
        saved: w.toJson(),
      );
      expect(saved.isDone('kelma', next), isFalse);
      expect(saved2.isDone('kelma', next), isTrue);
    });
    test('daily lines off', () {
      final noon = DateTime(2026, 11, 16, 12);
      final w = watch(() => noon, const AppSettings(dailyMorocco: false));
      expect(w.daily(noon), isNull);
    });
  });

  group('FootballWatch', () {
    Map<String, dynamic> report({
      required String lastDate,
      int us = 5,
      int them = 1,
      String? nextDate,
    }) => {
      'team': {'id': '136139', 'name': 'Morocco', 'key': 'morocco'},
      'last': [
        {
          'id': 'e1',
          'date': lastDate,
          'time_utc': '19:00',
          'home': 'Morocco',
          'away': 'Niger',
          'home_id': '136139',
          'away_id': '1',
          'home_score': us,
          'away_score': them,
          'finished': true,
        },
      ],
      'next': [
        if (nextDate != null)
          {
            'id': 'e2',
            'date': nextDate,
            'time_utc': '20:00',
            'home': 'Gabon',
            'away': 'Morocco',
            'home_id': '2',
            'away_id': '136139',
            'home_score': null,
            'away_score': null,
            'finished': false,
          },
      ],
    };

    test('reacts once to a recent win', () async {
      var now = DateTime.utc(2026, 11, 14, 10);
      final w = FootballWatch(
        fetch: (_) async => report(lastDate: '2026-11-13'),
        team: () => 'morocco',
        clock: () => now,
      );
      expect(await w.check(), isTrue);
      final l = w.takePending()!;
      expect(l.darijaLatin, contains('rb7o Niger'));
      expect(l.darijaLatin, contains('khamsa'));
      expect(w.takePending(), isNull);
      // Not again (also not before the interval).
      expect(await w.check(), isFalse);
      now = now.add(const Duration(hours: 3));
      expect(await w.check(), isTrue);
      expect(w.takePending(), isNull);
    });
    test('old results are not announced', () async {
      final now = DateTime.utc(2026, 11, 20, 10);
      final w = FootballWatch(
        fetch: (_) async => report(lastDate: '2026-11-13'),
        team: () => 'morocco',
        clock: () => now,
      );
      await w.check();
      expect(w.takePending(), isNull);
    });
    test('loss and draw lines', () {
      const m = Match(
        id: 'x',
        date: '2026-11-13',
        timeUtc: '19:00',
        home: 'Gabon',
        away: 'Morocco',
        homeId: '2',
        awayId: '136139',
        homeScore: 2,
        awayScore: 0,
        finished: true,
      );
      expect(
        FootballWatch.resultLine('morocco', '136139', m).darijaLatin,
        contains('khesro'),
      );
    });
    test('match day', () async {
      final now = DateTime(2027, 3, 24, 10);
      final w = FootballWatch(
        fetch: (_) async =>
            report(lastDate: '2026-11-13', nextDate: '2027-03-24'),
        team: () => 'morocco',
        clock: () => now,
      );
      await w.check();
      expect(w.takePending()!.darijaLatin, contains('Gabon'));
    });
    test('no team, no fetch; errors are kept', () async {
      var calls = 0;
      final none = FootballWatch(
        fetch: (_) async {
          calls++;
          return {};
        },
        team: () => '',
      );
      expect(await none.check(), isFalse);
      expect(calls, 0);
      final bad = FootballWatch(
        fetch: (_) async => throw Exception('429'),
        team: () => 'wydad',
      );
      await bad.check();
      expect(bad.lastError, contains('429'));
      expect(bad.takePending(), isNull);
    });
  });

  group('settings', () {
    test('Moroccan settings round-trip and clamp', () {
      const d = AppSettings();
      expect(d.city, 'casablanca');
      expect(d.prayerReminders, isFalse);
      expect(d.ramadanMode, isTrue);
      expect(d.favoriteTeam, 'morocco');
      final s = d.copyWith(
        city: 'fes',
        hijriOffset: 5,
        favoriteTeam: 'raja',
        prayerReminders: true,
      );
      expect(s.hijriOffset, 2);
      final back = AppSettings.decode(s.encode());
      expect(back.city, 'fes');
      expect(back.hijriOffset, 2);
      expect(back.favoriteTeam, 'raja');
      expect(back.prayerReminders, isTrue);
      final j = s.toJson()..['hijriOffset'] = -9;
      expect(AppSettings.fromJson(j).hijriOffset, -2);
    });
  });

  group('riddles', () {
    test('the bank has the new riddles, all unique', () {
      final r = GameBank.riddles;
      expect(r.length, greaterThanOrEqualTo(17));
      expect(r.map((x) => x.answer.darijaAr).toSet().length, r.length);
    });
    test('no repeat within half the bank', () {
      final g = GameSession();
      final half = GameBank.riddles.length ~/ 2;
      final seen = <String>[];
      for (var i = 0; i < half; i++) {
        seen.add(g.startRiddle().darijaLatin);
      }
      expect(seen.toSet().length, half);
      g.stop();
    });
  });
}
