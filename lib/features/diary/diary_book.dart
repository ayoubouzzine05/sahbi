import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/encrypted_box.dart';
import '../brain/fast_path.dart' show darijaNumber;
import '../personality/emotion.dart';
import '../personality/personality_responses.dart';

/// Kinds of moments in the diary.
abstract final class DiaryKind {
  static const chat = 'chat';
  static const gameWin = 'game_win';
  static const gameLose = 'game_lose';
  static const song = 'song';
  static const trick = 'trick';
  static const seen = 'seen';
  static const football = 'football';
  static const dream = 'dream';
  static const photo = 'photo';

  /// Step 6: a finished focus round (text = minutes).
  static const focus = 'focus';

  /// Step 6: a chat with another MIMO (text = its name).
  static const friend = 'friend';
}

class DiaryEvent {
  DiaryEvent(this.at, this.kind, this.text);
  final DateTime at;
  final String kind;
  final String text;

  Map<String, dynamic> toJson() => {
    'at': at.toIso8601String(),
    'kind': kind,
    'text': text,
  };

  static DiaryEvent? fromJson(Object? j) {
    if (j is! Map) return null;
    final at = DateTime.tryParse('${j['at']}');
    if (at == null) return null;
    return DiaryEvent(at, '${j['kind']}', '${j['text'] ?? ''}');
  }
}

/// One day of MIMO's life with the family.
class DiaryDay {
  DiaryDay(this.date, {List<DiaryEvent>? events, List<String>? photos})
    : events = events ?? [],
      photos = photos ?? [];

  /// yyyy-mm-dd (local).
  final String date;
  final List<DiaryEvent> events;

  /// File names of the photos (in the app's private folder).
  final List<String> photos;

  int count(String kind) => events.where((e) => e.kind == kind).length;
  List<String> texts(String kind) => [
    for (final e in events)
      if (e.kind == kind) e.text,
  ];

  /// Distinct texts of [kind], in order.
  List<String> distinct(String kind) => texts(kind).toSet().toList();

  bool get isEmpty => events.isEmpty && photos.isEmpty;

  Map<String, dynamic> toJson() => {
    'date': date,
    'events': [for (final e in events) e.toJson()],
    'photos': photos,
  };

  static DiaryDay fromJson(Map<String, dynamic> j) => DiaryDay(
    '${j['date']}',
    events: [
      for (final e in (j['events'] as List? ?? const []))
        ?DiaryEvent.fromJson(e),
    ],
    photos: [
      for (final p in (j['photos'] as List? ?? const []))
        if (p is String) p,
    ],
  );
}

/// Where diary photos are kept (a private app folder; memory in tests).
abstract class PhotoStorage {
  Future<String> save(String name, Uint8List jpeg);
  Future<Uint8List?> read(String name);
  Future<void> delete(String name);
}

class FilePhotoStorage implements PhotoStorage {
  Future<Directory> _dir() async {
    final d = Directory(
      '${(await getApplicationSupportDirectory()).path}/diary',
    );
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  @override
  Future<String> save(String name, Uint8List jpeg) async {
    final f = File('${(await _dir()).path}/$name');
    await f.writeAsBytes(jpeg, flush: true);
    return name;
  }

  @override
  Future<Uint8List?> read(String name) async {
    final f = File('${(await _dir()).path}/$name');
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  Future<void> delete(String name) async {
    final f = File('${(await _dir()).path}/$name');
    if (await f.exists()) await f.delete();
  }
}

class MemoryPhotoStorage implements PhotoStorage {
  final Map<String, Uint8List> files = {};
  @override
  Future<String> save(String name, Uint8List jpeg) async {
    files[name] = jpeg;
    return name;
  }

  @override
  Future<Uint8List?> read(String name) async => files[name];
  @override
  Future<void> delete(String name) async => files.remove(name);
}

Line _l(String ar, String latin, Emotion e, [double i = 0.7]) => Line(
  darijaAr: ar,
  darijaLatin: latin,
  msa: ar,
  fr: latin,
  en: latin,
  emotion: e,
  intensity: i,
);

/// "Nhar lyoum": MIMO's diary (roadmap step 5). Small notes of the day's
/// moments (how many times you talked, games, songs, who came, football…),
/// never the words of the conversations. Encrypted on the phone, kept
/// [keepDays] days; photos (optional, off by default) in a private folder.
class DiaryBook extends ChangeNotifier {
  DiaryBook(this._box, this._photos, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final EncryptedBox _box;
  final PhotoStorage _photos;
  final DateTime Function() _clock;
  final List<DiaryDay> _days = []; // oldest first
  bool loaded = false;
  String? loadError;

  static const keepDays = 30;
  static const maxEventsPerDay = 300;
  static const maxPhotosPerDay = 4;

  static String dateKey(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  /// Newest first.
  List<DiaryDay> get days => _days.reversed.toList();

  DiaryDay? day(String date) {
    for (final d in _days) {
      if (d.date == date) return d;
    }
    return null;
  }

  DiaryDay get today => _dayFor(_clock());

  /// Yesterday (or the last day before today with something in it).
  DiaryDay? get lastDay {
    final t = dateKey(_clock());
    for (final d in _days.reversed) {
      if (d.date != t && !d.isEmpty) return d;
    }
    return null;
  }

  DiaryDay _dayFor(DateTime t) {
    final k = dateKey(t);
    final d = day(k);
    if (d != null) return d;
    final n = DiaryDay(k);
    _days.add(n);
    return n;
  }

  Future<void> load() async {
    try {
      final j = await _box.read();
      _days
        ..clear()
        ..addAll([
          for (final d in (j?['days'] as List? ?? const []))
            DiaryDay.fromJson(d as Map<String, dynamic>),
        ]);
      _days.sort((a, b) => a.date.compareTo(b.date));
      loadError = null;
    } catch (_) {
      loadError = 'diary_unreadable';
      _days.clear();
    }
    loaded = true;
    await _prune();
    notifyListeners();
  }

  Future<void> _prune() async {
    final cut = dateKey(_clock().subtract(const Duration(days: keepDays)));
    final old = _days.where((d) => d.date.compareTo(cut) < 0).toList();
    for (final d in old) {
      for (final p in d.photos) {
        await _photos.delete(p);
      }
      _days.remove(d);
    }
  }

  Future<void> _save() async {
    try {
      await _box.write({
        'v': 1,
        'days': [for (final d in _days) d.toJson()],
      });
    } catch (_) {
      // A diary write failure must never break the conversation.
    }
    notifyListeners();
  }

  /// Notes a moment. Chat moments only count (no words are kept).
  Future<void> add(String kind, [String text = '']) async {
    final now = _clock();
    final d = _dayFor(now);
    if (d.events.length >= maxEventsPerDay) return;
    final t = text.length > 120 ? '${text.substring(0, 120)}…' : text;
    d.events.add(DiaryEvent(now, kind, kind == DiaryKind.chat ? '' : t));
    await _save();
  }

  /// Keeps a photo of a big moment (max [maxPhotosPerDay] a day).
  Future<bool> addPhoto(Uint8List jpeg, String why) async {
    final now = _clock();
    final d = _dayFor(now);
    if (d.photos.length >= maxPhotosPerDay) return false;
    final name = '${d.date}_${now.millisecondsSinceEpoch}.jpg';
    try {
      await _photos.save(name, jpeg);
    } catch (_) {
      return false;
    }
    d.photos.add(name);
    d.events.add(DiaryEvent(now, DiaryKind.photo, why));
    await _save();
    return true;
  }

  Future<Uint8List?> photo(String name) => _photos.read(name);

  Future<void> deleteDay(String date) async {
    final d = day(date);
    if (d == null) return;
    for (final p in d.photos) {
      await _photos.delete(p);
    }
    _days.remove(d);
    await _save();
  }

  Future<void> deleteAll() async {
    for (final d in _days) {
      for (final p in d.photos) {
        await _photos.delete(p);
      }
    }
    _days.clear();
    await _box.delete();
    notifyListeners();
  }

  static String _join(List<String> xs, {required bool ar}) {
    if (xs.isEmpty) return '';
    if (xs.length == 1) return xs.first;
    final and = ar ? ' و' : ' w ';
    return '${xs.sublist(0, xs.length - 1).join(ar ? '، ' : ', ')}$and${xs.last}';
  }

  static ({String ar, String latin}) _n(int n) =>
      n <= 31 ? darijaNumber(n) : (ar: '$n', latin: '$n');

  /// The day told in Darija ([isToday]: "lyoum", else "dak nhar").
  static Line summary(DiaryDay d, {bool isToday = true}) {
    final ar = <String>[], la = <String>[];
    final chats = d.count(DiaryKind.chat);
    if (chats > 0) {
      final n = _n(chats);
      ar.add(chats == 1 ? 'هضرنا مرة وحدة' : 'هضرنا ${n.ar} د المرات');
      la.add(chats == 1 ? 'hdrna merra wa7da' : 'hdrna ${n.latin} d lmerrat');
    }
    final seen = d.distinct(DiaryKind.seen);
    if (seen.isNotEmpty) {
      ar.add('شفت ${_join(seen.take(4).toList(), ar: true)}');
      la.add('cheft ${_join(seen.take(4).toList(), ar: false)}');
    }
    final win = d.count(DiaryKind.gameWin), lose = d.count(DiaryKind.gameLose);
    if (win + lose > 0) {
      final n = _n(win + lose), w = _n(win);
      ar.add('لعبنا ${n.ar} د اللعبات${win > 0 ? ' وربحتي ${w.ar}' : ''}');
      la.add(
        'l3bna ${n.latin} d l2l3ab${win > 0 ? ' w rb7ti ${w.latin}' : ''}',
      );
    }
    final songs = d.distinct(DiaryKind.song);
    if (songs.isNotEmpty) {
      ar.add('سمعنا ${_join(songs.take(2).toList(), ar: true)}');
      la.add('sme3na ${_join(songs.take(2).toList(), ar: false)}');
    }
    final tricks = d.distinct(DiaryKind.trick);
    if (tricks.isNotEmpty) {
      ar.add('ورّيتك ${tricks.length == 1 ? 'حركة' : 'شي حركات'} ديالي');
      la.add('wrritek ${tricks.length == 1 ? '7araka' : 'chi 7arakat'} dyali');
    }
    final focusMin = d
        .texts(DiaryKind.focus)
        .fold<int>(0, (a, t) => a + (int.tryParse(t) ?? 0));
    if (focusMin > 0) {
      final n = _n(focusMin);
      ar.add('خدمنا مركزين ${n.ar} د الدقايق');
      la.add('khdmna mrkkzin ${n.latin} d d9aye9');
    }
    final mates = d.distinct(DiaryKind.friend);
    if (mates.isNotEmpty) {
      ar.add('هضرت مع صاحبي ${_join(mates.take(2).toList(), ar: true)}');
      la.add('hdert m3a sa7bi ${_join(mates.take(2).toList(), ar: false)}');
    }
    final foot = d.texts(DiaryKind.football);
    if (foot.isNotEmpty) {
      ar.add('وتبعنا الكورة');
      la.add('w tb3na lkoura');
    }
    final photos = d.photos.length;
    if (photos > 0) {
      final n = _n(photos);
      ar.add(photos == 1 ? 'وخديت تصويرة' : 'وخديت ${n.ar} د التصاور');
      la.add(photos == 1 ? 'w khdit tswira' : 'w khdit ${n.latin} d tsawer');
    }
    final when = isToday ? 'اليوم' : 'داك النهار';
    final whenL = isToday ? 'lyoum' : 'dak nhar';
    if (ar.isEmpty) {
      return _l(
        '$when كان هادي بزاف… ماكان والو، غير أنا والباتري! غدا نديرو شي حاجة زوينة؟',
        '${isToday ? 'Lyoum' : 'Dak nhar'} kan hadi bzaf… makan walou, ghir ana w lbatterie! Ghedda ndirou chi 7aja zwina?',
        Emotion.sad,
        0.4,
      );
    }
    final good = win + chats + seen.length >= 3;
    return _l(
      '$when: ${ar.join('، ')}. ${good ? 'نهار زوين، الحمد لله!' : 'نهار هادي وزوين.'}',
      '${whenL[0].toUpperCase()}${whenL.substring(1)}: ${la.join(', ')}. ${good ? 'Nhar zwin, l7amdoulillah!' : 'Nhar hadi w zwin.'}',
      Emotion.happy,
      good ? 0.8 : 0.6,
    );
  }

  /// Short English note of today for the AI (no words of conversations).
  String? appState() {
    final d = day(dateKey(_clock()));
    if (d == null || d.isEmpty) return null;
    final p = <String>[];
    final c = d.count(DiaryKind.chat);
    if (c > 0) p.add('talked $c times');
    final s = d.distinct(DiaryKind.seen);
    if (s.isNotEmpty) p.add('saw ${s.take(4).join(', ')}');
    final g = d.count(DiaryKind.gameWin) + d.count(DiaryKind.gameLose);
    if (g > 0) p.add('$g games (${d.count(DiaryKind.gameWin)} won by user)');
    final songs = d.distinct(DiaryKind.song);
    if (songs.isNotEmpty) p.add('songs: ${songs.take(2).join(', ')}');
    final fm = d
        .texts(DiaryKind.focus)
        .fold<int>(0, (a, t) => a + (int.tryParse(t) ?? 0));
    if (fm > 0) p.add('focused $fm min');
    final mates = d.distinct(DiaryKind.friend);
    if (mates.isNotEmpty) p.add('chatted with robot friend ${mates.first}');
    return p.isEmpty ? null : 'today so far: ${p.join(', ')}';
  }
}
