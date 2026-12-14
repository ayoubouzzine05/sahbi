import 'package:flutter_test/flutter_test.dart';
import 'package:sahbi/features/focus/focus_lines.dart';
import 'package:sahbi/features/focus/focus_session.dart';

void main() {
  late DateTime now;
  late List<FocusEvent> events;
  late String? saved;
  FocusSession make() {
    events = [];
    saved = null;
    final f = FocusSession(
      clock: () => now,
      onEvent: events.add,
      onSave: (j) => saved = j,
    );
    addTearDown(f.dispose);
    return f;
  }

  setUp(() => now = DateTime(2026, 11, 16, 10));

  test('work → rest → work … → all done', () {
    final f = make();
    f.start(
      work: const Duration(minutes: 25),
      rest: const Duration(minutes: 5),
      rounds: 2,
    );
    expect(f.phase, FocusPhase.work);
    expect(f.quiet, isTrue);
    expect(f.round, 1);
    expect(f.left, const Duration(minutes: 25));
    expect(events, [FocusEvent.started]);

    now = now.add(const Duration(minutes: 10));
    f.tick();
    expect(f.left, const Duration(minutes: 15));
    expect(f.progress, closeTo(0.4, 0.01));

    now = now.add(const Duration(minutes: 15));
    f.tick();
    expect(f.phase, FocusPhase.rest);
    expect(f.quiet, isFalse);
    expect(events.last, FocusEvent.workDone);
    expect(f.doneToday, 1);

    now = now.add(const Duration(minutes: 5));
    f.tick();
    expect(f.phase, FocusPhase.work);
    expect(f.round, 2);
    expect(events.last, FocusEvent.restDone);

    now = now.add(const Duration(minutes: 25));
    f.tick();
    expect(f.active, isFalse);
    expect(events.last, FocusEvent.allDone);
    expect(f.focusedMinutes, 50);
    expect(f.doneToday, 2);
  });

  test('stop returns the minutes focused so far', () {
    final f = make();
    f.start(work: const Duration(minutes: 25));
    now = now.add(const Duration(minutes: 12, seconds: 30));
    expect(f.stop(), 12);
    expect(f.active, isFalse);
    expect(events.last, FocusEvent.stopped);
    expect(f.stop(), 0, reason: 'nothing running');
  });

  test('skip ends the break early', () {
    final f = make();
    f.start(work: const Duration(minutes: 1), rest: const Duration(minutes: 5));
    now = now.add(const Duration(minutes: 1));
    f.tick();
    expect(f.phase, FocusPhase.rest);
    f.skip();
    expect(f.phase, FocusPhase.work);
    expect(f.round, 2);
  });

  test('a running session survives a restart; an old one is dropped', () {
    final f = make();
    f.start(work: const Duration(minutes: 25), rounds: 3);
    now = now.add(const Duration(minutes: 5));
    f.tick();
    final json = saved!;

    final g = make();
    g.restore(json);
    expect(g.active, isTrue);
    expect(g.phase, FocusPhase.work);
    expect(g.rounds, 3);
    expect(g.left, const Duration(minutes: 20));

    now = now.add(const Duration(hours: 6));
    final h = make();
    h.restore(json);
    expect(h.active, isFalse);
    h.restore('not json');
    expect(h.active, isFalse);
  });

  test('the done counter starts again the next day', () {
    final f = make();
    f.start(work: const Duration(minutes: 1), rounds: 1);
    now = now.add(const Duration(minutes: 1));
    f.tick();
    expect(f.doneToday, 1);
    now = now.add(const Duration(days: 1));
    expect(f.doneToday, 0);
  });

  test('lines speak Darija with the right numbers', () {
    final s = FocusLines.started(25, 5, 4);
    expect(s.darijaAr, isNotEmpty);
    expect(s.darijaLatin, isNotEmpty);
    expect(FocusLines.workDone(2, 4, 5).darijaLatin, contains('jouj'));
    expect(FocusLines.allDone(4, 100).en, contains('100'));
    expect(FocusLines.stopped(0).darijaLatin, isNotEmpty);
    expect(FocusLines.stopped(17).en, contains('17'));
    expect(FocusLines.status('work', 7, 1, 4).en, contains('7'));
    expect(FocusLines.status('rest', 3, 1, 4).en, contains('3'));
    expect(FocusLines.today(0).darijaLatin, isNotEmpty);
    expect(FocusLines.today(3).darijaLatin, isNotEmpty);
  });
}
