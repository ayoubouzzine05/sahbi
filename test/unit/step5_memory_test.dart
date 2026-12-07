import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sahbi/core/backend_client.dart';
import 'package:sahbi/core/encrypted_box.dart';
import 'package:sahbi/features/brain/fast_path.dart';
import 'package:sahbi/features/diary/diary_book.dart';
import 'package:sahbi/features/diary/dreams.dart';
import 'package:sahbi/features/family/face_math.dart';
import 'package:sahbi/features/family/family_lines.dart';
import 'package:sahbi/features/family/family_store.dart';
import 'package:sahbi/features/family/family_watch.dart';
import 'package:sahbi/features/memory/memory_store.dart';

import '../support/memory_fakes.dart';

EncryptedBox box(InMemoryBlobStorage blob, MemoryKeyValueStore keys) =>
    EncryptedBox(keyStore: keys, blob: blob, keyName: 'k');

void main() {
  group('face math', () {
    test('l2normalize and cosine', () {
      final a = l2normalize([3, 4]);
      expect(a[0], closeTo(0.6, 1e-6));
      expect(a[1], closeTo(0.8, 1e-6));
      expect(cosine(a, a), closeTo(1, 1e-6));
      expect(cosine(l2normalize([1, 0]), l2normalize([0, 1])), 0);
      expect(l2normalize([0, 0]).every((x) => x == 0), isTrue);
    });

    test('embedding bytes round trip', () {
      final e = fakeEmbedding(5, noise: 0.3);
      final back = embeddingFromBytes(embeddingToBytes(e).toList());
      expect(back.length, embeddingSize);
      expect(cosine(e, back), closeTo(1, 1e-6));
    });

    test('bestMatch: threshold and margin', () {
      final gallery = {
        'amine': [fakeEmbedding(1)],
        'sara': [fakeEmbedding(2)],
      };
      final m = bestMatch(fakeEmbedding(1, noise: 0.2), gallery);
      expect(m?.id, 'amine');
      expect(m!.score, greaterThan(0.9));
      // A stranger (another axis) is nobody.
      expect(bestMatch(fakeEmbedding(9), gallery), isNull);
      // Half way between two people: too close to call.
      final mid = l2normalize([
        for (var i = 0; i < embeddingSize; i++) i == 1 || i == 2 ? 1.0 : 0.0,
      ]);
      expect(bestMatch(mid, gallery, threshold: 0.5), isNull);
      expect(bestMatch(fakeEmbedding(1), {}), isNull);
    });

    test('templateToPicture maps the template eyes onto the picture eyes', () {
      const l = (100.0, 120.0), r = (160.0, 118.0);
      final a = templateToPicture(l, r, templateLeftEye.$1, templateLeftEye.$2);
      final b = templateToPicture(
        l,
        r,
        templateRightEye.$1,
        templateRightEye.$2,
      );
      expect(a.$1, closeTo(100, 1e-6));
      expect(a.$2, closeTo(120, 1e-6));
      expect(b.$1, closeTo(160, 1e-6));
      expect(b.$2, closeTo(118, 1e-6));
    });
  });

  group('encrypted box', () {
    test('round trip, never plain text, same key after restart', () async {
      final blob = InMemoryBlobStorage();
      final keys = MemoryKeyValueStore();
      await box(blob, keys).write({'name': 'Amine', 'n': 3});
      expect(String.fromCharCodes(blob.data!).contains('Amine'), isFalse);
      final j = await box(blob, keys).read();
      expect(j?['name'], 'Amine');
      expect(j?['n'], 3);
      await box(blob, keys).delete();
      expect(await box(blob, keys).read(), isNull);
    });

    test('another key cannot read it', () async {
      final blob = InMemoryBlobStorage();
      await box(blob, MemoryKeyValueStore()).write({'a': 1});
      expect(() => box(blob, MemoryKeyValueStore()).read(), throwsA(anything));
    });
  });

  group('family store', () {
    late InMemoryBlobStorage blob;
    late MemoryKeyValueStore keys;
    late FamilyStore store;
    setUp(() async {
      blob = InMemoryBlobStorage();
      keys = MemoryKeyValueStore();
      store = FamilyStore(box(blob, keys));
      await store.load();
    });

    test('enroll, merge by name, reload', () async {
      expect(store.isEmpty, isTrue);
      final p = await store.enroll('Amine', [
        fakeEmbedding(1),
      ], relation: 'khoya');
      expect(p, isNotNull);
      await store.enroll('amine', [fakeEmbedding(1, noise: 0.1)]);
      expect(store.people.length, 1);
      expect(store.people.single.samples.length, 2);
      expect(await store.enroll('  ', [fakeEmbedding(3)]), isNull);

      final again = FamilyStore(box(blob, keys));
      await again.load();
      expect(again.people.single.name, 'Amine');
      expect(again.people.single.relation, 'khoya');
      expect(again.gallery.values.single.length, 2);
      expect(
        cosine(again.gallery.values.single.first, fakeEmbedding(1)),
        closeTo(1, 1e-6),
      );
    });

    test('caps people and samples', () async {
      for (var i = 0; i < FamilyStore.maxPeople; i++) {
        expect(await store.enroll('P$i', [fakeEmbedding(i)]), isNotNull);
      }
      expect(await store.enroll('Extra', [fakeEmbedding(50)]), isNull);
      await store.enroll('P0', [
        for (var i = 0; i < 30; i++) fakeEmbedding(60 + i),
      ]);
      expect(store.byName('P0')!.samples.length, FamilyStore.maxSamples);
    });

    test('update, delete, delete all', () async {
      final p = (await store.enroll('Sara', [fakeEmbedding(2)]))!;
      await store.update(p.id, name: 'Sarah', relation: 'khti');
      expect(store.byId(p.id)!.name, 'Sarah');
      expect(store.byId(p.id)!.relation, 'khti');
      await store.enroll('Ali', [fakeEmbedding(3)]);
      await store.delete(p.id);
      expect(store.people.map((m) => m.name), ['Ali']);
      await store.deleteAll();
      expect(store.isEmpty, isTrue);
      expect(blob.data, isNull);
    });
  });

  group('family watch', () {
    late FamilyStore store;
    late FakeFaceEngine engine;
    late DateTime now;
    late bool on;
    late FamilyWatch watch;
    final jpeg = Uint8List(4);

    setUp(() async {
      store = FamilyStore(box(InMemoryBlobStorage(), MemoryKeyValueStore()));
      await store.load();
      await store.enroll('Amine', [fakeEmbedding(1)], relation: 'khoya');
      engine = FakeFaceEngine();
      now = DateTime(2026, 11, 16, 18);
      on = true;
      watch = FamilyWatch(
        store: store,
        engine: engine,
        enabled: () => on,
        clock: () => now,
      );
    });

    Future<void> frame([int seconds = 3]) async {
      now = now.add(Duration(seconds: seconds));
      await watch.onFrame(jpeg);
    }

    test('two matches are needed, then one arrival', () async {
      engine.showPerson(1, noise: 0.1);
      await frame();
      expect(watch.takeArrival(), isNull, reason: 'one picture is not enough');
      await frame();
      expect(watch.takeArrival()?.name, 'Amine');
      expect(watch.takeArrival(), isNull, reason: 'only once');
      await frame();
      await frame();
      expect(watch.takeArrival(), isNull, reason: 'already greeted');
      expect(watch.presentNow.single.name, 'Amine');
      expect(watch.appState(), contains('Amine (khoya)'));
    });

    test('greets again after the gap', () async {
      engine.showPerson(1);
      await frame();
      await frame();
      expect(watch.takeArrival(), isNotNull);
      now = now.add(const Duration(hours: 4));
      await frame();
      await frame();
      expect(watch.takeArrival()?.name, 'Amine');
    });

    test('throttled, off switch, strangers, empty family', () async {
      engine.showPerson(1);
      await frame();
      await frame(1); // too soon: not scanned
      expect(engine.scans, 1);
      on = false;
      await frame();
      expect(engine.scans, 1);
      on = true;
      engine.showPerson(7); // a stranger
      await frame();
      await frame();
      expect(watch.takeArrival(), isNull);
      await store.deleteAll();
      await frame();
      expect(engine.scans, 3);
    });

    test('an arrival older than 90 s is dropped', () async {
      engine.showPerson(1);
      await frame();
      await frame();
      now = now.add(const Duration(minutes: 2));
      expect(watch.takeArrival(), isNull);
    });

    test('identify: known, unknown, no face', () async {
      engine.showPerson(1);
      expect((await watch.identify(jpeg)).who?.name, 'Amine');
      engine.showPerson(4);
      final u = await watch.identify(jpeg);
      expect(u.who, isNull);
      expect(u.scan.embedding, isNotNull);
      engine.showNobody();
      expect((await watch.identify(jpeg)).scan.faces, 0);
      // Asked directly: no extra greeting right after.
      engine.showPerson(1);
      await frame();
      await frame();
      expect(watch.takeArrival(), isNull);
    });
  });

  group('family lines', () {
    test('greet uses the name and relation', () {
      final l = FamilyLines.greet('Amine', 'khoya', random: Random(1));
      expect('${l.darijaLatin} ${l.darijaAr}', contains('Amine'));
      final m = FamilyLines.youAre('Fatima', 'mama');
      expect(m.darijaLatin, isNotEmpty);
      expect(m.darijaAr, isNotEmpty);
    });
    test('relations have both scripts', () {
      for (final r in familyRelations.values) {
        expect(r.ar, isNotEmpty);
        expect(r.latin, isNotEmpty);
      }
    });
  });

  group('diary', () {
    late DiaryBook book;
    late InMemoryBlobStorage blob;
    late MemoryKeyValueStore keys;
    late MemoryPhotoStorage photos;
    late DateTime now;
    setUp(() async {
      blob = InMemoryBlobStorage();
      keys = MemoryKeyValueStore();
      photos = MemoryPhotoStorage();
      now = DateTime(2026, 11, 16, 20, 30);
      book = DiaryBook(box(blob, keys), photos, clock: () => now);
      await book.load();
    });

    test('chat words are never kept; the day is summarised', () async {
      await book.add(DiaryKind.chat, 'my secret sentence');
      await book.add(DiaryKind.chat, 'another one');
      await book.add(DiaryKind.seen, 'Amine');
      await book.add(DiaryKind.seen, 'Amine');
      await book.add(DiaryKind.gameWin, 'rps');
      await book.add(DiaryKind.song, 'Hoba Hoba Spirit');
      expect(
        book.today.events.where((e) => e.text.contains('secret')),
        isEmpty,
      );
      expect(String.fromCharCodes(blob.data!).contains('secret'), isFalse);
      final s = DiaryBook.summary(book.today);
      expect(s.darijaLatin, contains('Amine'));
      expect(s.darijaLatin, contains('Hoba Hoba Spirit'));
      expect(s.darijaAr, contains('هضرنا'));
      expect('Amine'.allMatches(s.darijaLatin).length, 1);
      expect(book.appState(), contains('talked 2 times'));
      expect(book.appState(), isNot(contains('secret')));
    });

    test('empty day has its own line', () {
      final s = DiaryBook.summary(DiaryDay('2026-11-16'));
      expect(s.darijaLatin, contains('walou'));
    });

    test('photos: max 4 a day, deleted with the day', () async {
      for (var i = 0; i < 5; i++) {
        now = now.add(const Duration(seconds: 1));
        final ok = await book.addPhoto(Uint8List.fromList([i]), 'Amine');
        expect(ok, i < DiaryBook.maxPhotosPerDay);
      }
      expect(photos.files.length, 4);
      expect(await book.photo(book.today.photos.first), isNotNull);
      await book.deleteDay(book.today.date);
      expect(photos.files, isEmpty);
    });

    test('reload, 30 day pruning, lastDay', () async {
      await book.add(DiaryKind.seen, 'Sara');
      now = now.add(const Duration(days: 1));
      expect(book.lastDay?.distinct(DiaryKind.seen), ['Sara']);
      now = now.add(const Duration(days: 40));
      final later = DiaryBook(box(blob, keys), photos, clock: () => now);
      await later.load();
      expect(later.days.where((d) => !d.isEmpty), isEmpty);
    });

    test('a broken file is not a crash', () async {
      blob.data = Uint8List.fromList(List.filled(80, 7));
      final b = DiaryBook(box(blob, keys), photos, clock: () => now);
      await b.load();
      expect(b.loaded, isTrue);
      expect(b.loadError, isNotNull);
    });
  });

  group('dreams', () {
    test('made at night for the next morning, told once in the morning', () {
      var now = DateTime(2026, 11, 16, 22);
      final book = DreamBook(clock: () => now);
      expect(book.shouldDream(asleep: false), isFalse);
      expect(book.shouldDream(asleep: true), isTrue);
      expect(DreamBook.morningOf(now), '2026-11-17');
      final day = DiaryDay('2026-11-16')
        ..events.add(DiaryEvent(now, DiaryKind.seen, 'Amine'));
      book.last = DreamMaker.make(
        DreamBook.morningOf(now),
        day: day,
        userName: 'Ayoub',
        random: Random(3),
      );
      expect(book.shouldDream(asleep: true), isFalse, reason: 'one a night');
      expect(book.toTell(), isNull, reason: 'not in the night');
      now = DateTime(2026, 11, 17, 3);
      expect(book.shouldDream(asleep: false), isFalse);
      now = DateTime(2026, 11, 17, 8);
      final d = book.toTell();
      expect(d, isNotNull);
      expect(d!.line.darijaLatin, isNotEmpty);
      expect(d.line.darijaAr, isNotEmpty);
      d.told = true;
      expect(book.toTell(), isNull);
      expect(book.answer().darijaLatin, d.latin);
      expect(book.appState(), contains('dreamt'));
      now = DateTime(2026, 11, 17, 14);
      expect(book.toTell(), isNull, reason: 'too late to tell on its own');
      now = DateTime(2026, 11, 21, 9);
      expect(book.answer().darijaLatin, DreamMaker.noDream.darijaLatin);
    });

    test('a dream uses names of the day, json round trip', () {
      final day = DiaryDay('2026-11-16')
        ..events.add(DiaryEvent(DateTime(2026), DiaryKind.seen, 'Amine'));
      var withName = 0;
      for (var i = 0; i < 20; i++) {
        final d = DreamMaker.make('2026-11-17', day: day, random: Random(i));
        if (d.latin.contains('Amine')) withName++;
        expect(d.night, '2026-11-17');
        final back = Dream.fromJson(d.toJson())!;
        expect(back.latin, d.latin);
        expect(back.ar, d.ar);
      }
      expect(withName, greaterThan(10));
      expect(Dream.fromJson(null), isNull);
      expect(Dream.fromJson({'x': 1}), isNull);
    });

    test('dreams differ between nights', () {
      final a = {
        for (var i = 1; i <= 7; i++) DreamMaker.make('2026-11-1$i').latin,
      };
      expect(a.length, greaterThan(4));
    });
  });

  group('fast path: memory', () {
    const p = FastPath();
    for (final q in [
      'chkoun ana?',
      'شكون انا',
      'wach 3reftini?',
      'qui suis-je',
      'who am i',
    ]) {
      test('who am i: $q', () => expect(p.parse(q), isA<WhoAmI>()));
    }
    test('3a9el 3lia ana Ayoub', () {
      final i = p.parse('3a9el 3lia, ana Ayoub') as RememberFace;
      expect(i.name, 'Ayoub');
      expect(i.relation, 'me');
    });
    test('عقل عليا انا أيوب', () {
      final i = p.parse('عقل عليا انا أيوب') as RememberFace;
      expect(i.name, 'ايوب'); // normalised spelling
      expect(i.relation, 'me');
    });
    test('hada khoya Amine', () {
      final i = p.parse('hada khoya Amine') as RememberFace;
      expect(i.name, 'Amine');
      expect(i.relation, 'khoya');
    });
    test('3a9el 3la mama', () {
      final i = p.parse('3a9el 3la mama') as RememberFace;
      expect(i.relation, 'mama');
    });
    test('remember my face', () {
      expect(p.parse('remember my face'), isA<RememberFace>());
    });
    for (final q in [
      'chno drna lyoum?',
      'شنو درنا اليوم',
      '3awed lia 3la nhar',
    ]) {
      test('diary: $q', () => expect(p.parse(q), isA<AskDiary>()));
    }
    for (final q in [
      'chno 7lamti?',
      'شنو حلمتي البارح',
      'tu as rêvé de quoi',
    ]) {
      test('dream: $q', () => expect(p.parse(q), isA<AskDream>()));
    }
    for (final q in [
      'ana mzyan',
      'kifach dayr',
      'hada zwin bzaf',
      '3a9el 3la had lklma',
      'chno nhar lyoum?',
    ]) {
      test('not memory: $q', () {
        final i = p.parse(q);
        expect(i is RememberFace || i is AskDream || i is AskDiary, isFalse);
      });
    }
  });
}
