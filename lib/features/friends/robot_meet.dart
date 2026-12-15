import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../personality/emotion.dart';
import '../personality/personality_responses.dart';

/// Two MIMOs that SEE each other talk for real: the camera spots the other
/// robot's face, then each phone listens with its mic, sends what it heard
/// to its own AI (told that the voice is another robot) and answers out
/// loud. No network link between the phones is needed, only each phone's
/// internet. NOT VERIFIED on phones.
///
/// Who starts: both may see each other at the same moment, so each one
/// first LISTENS for a random 1.5–4 s; the one whose wait ends first speaks
/// the opener and the other hears it and answers.
class RobotMeet extends ChangeNotifier {
  RobotMeet({
    required this.say,
    required this.startConversation,
    required this.endConversation,
    required this.cancelListening,
    required this.canStart,
    required this.myName,
    this.onFinished,
    this.log,
    this.maxHeard = 8,
    this.maxLength = const Duration(minutes: 3),
    this.cooldown = const Duration(minutes: 10),
    this.recentSight = const Duration(seconds: 90),
    this.listenFirstMin = const Duration(milliseconds: 1500),
    this.listenFirstMax = const Duration(milliseconds: 4000),
    DateTime Function()? clock,
    math.Random? random,
  }) : _clock = clock ?? DateTime.now,
       _r = random ?? math.Random();

  /// Says a line out loud (waits until it is said).
  final Future<void> Function(Line line) say;

  /// Opens the conversation (mic reopens after every answer).
  final void Function({required bool listenNow}) startConversation;
  final void Function() endConversation;

  /// Stops a listen in progress (to speak first).
  final Future<void> Function() cancelListening;

  /// Not busy, allowed (switch on, online, not asleep, no focus…).
  final bool Function() canStart;
  final String Function() myName;

  /// The chat ended (number of lines heard from the friend).
  final void Function(int heard)? onFinished;
  final void Function(String what, String detail)? log;

  /// Lines heard from the other robot before MIMO says goodbye.
  final int maxHeard;
  final Duration maxLength;

  /// After a chat, the camera does not start a new one for this long.
  final Duration cooldown;

  /// A robot seen this recently makes "ana robot b7alek" start a chat.
  final Duration recentSight;
  final Duration listenFirstMin;
  final Duration listenFirstMax;
  final DateTime Function() _clock;
  final math.Random _r;

  bool _active = false;
  bool _heardAny = false;
  bool _spoke = false;
  int heard = 0;
  int meetings = 0;
  DateTime? _startedAt;
  DateTime? _endedAt;
  DateTime? _sawAt;
  Timer? _first;

  /// How this chat started: 'seen' (camera), 'asked' (the user), 'heard'
  /// (the other robot spoke first). Debug only.
  String? how;

  bool get active => _active;
  bool get inCooldown {
    final e = _endedAt;
    return e != null && _clock().difference(e) < cooldown;
  }

  /// The camera saw another MIMO (the AI said so).
  void sawRobot() {
    _sawAt = _clock();
    if (_active || inCooldown || !canStart()) {
      log?.call('meet', 'saw a robot (no chat: ${_why()})');
      return;
    }
    _begin('seen');
    // Listen first: maybe the other one is already talking to us.
    startConversation(listenNow: true);
    final span = listenFirstMax - listenFirstMin;
    final wait =
        listenFirstMin +
        Duration(
          milliseconds: span.inMilliseconds <= 0
              ? 0
              : _r.nextInt(span.inMilliseconds),
        );
    _first = Timer(wait, () => unawaited(_open()));
  }

  String _why() => _active
      ? 'already talking'
      : inCooldown
      ? 'cooldown'
      : 'busy or off';

  /// The user asked MIMO to talk to the robot in front of it.
  Future<bool> askedToTalk() async {
    if (_active) return false;
    _begin('asked');
    await _open();
    return true;
  }

  /// True while the listen-first conversation is closed to say the opener
  /// (its end is not the end of the chat).
  bool _switching = false;

  Future<void> _open() async {
    _first = null;
    if (!_active || _heardAny || _spoke) return;
    _spoke = true;
    _switching = true;
    try {
      endConversation();
      await cancelListening();
    } finally {
      _switching = false;
    }
    if (!_active) return;
    if (_heardAny) {
      startConversation(listenNow: false); // the friend spoke meanwhile
      return;
    }
    await say(opener(myName(), _r.nextInt(1000)));
    // Then listen for the friend's answer (and keep going).
    if (_active) startConversation(listenNow: true);
  }

  void _begin(String how) {
    _active = true;
    this.how = how;
    _heardAny = false;
    _spoke = false;
    heard = 0;
    meetings++;
    _startedAt = _clock();
    log?.call('meet', 'start ($how)');
    notifyListeners();
  }

  /// Every final transcript. Returns true when it was used here (the
  /// goodbye): then it does not go to the AI. Otherwise the AI answers it
  /// (with [appState] telling it that a robot is talking).
  bool onHeard(String text) {
    if (!_active) {
      final saw = _sawAt;
      final recent = saw != null && _clock().difference(saw) <= recentSight;
      if (!isRobotIntro(text) || (!recent && inCooldown) || !canStart()) {
        return false;
      }
      // The other MIMO introduced itself: answer it like a friend.
      _begin('heard');
      _spoke = true;
      startConversation(listenNow: false);
    }
    _first?.cancel();
    _first = null;
    _heardAny = true;
    heard++;
    notifyListeners();
    final started = _startedAt ?? _clock();
    if (heard > maxHeard || _clock().difference(started) >= maxLength) {
      unawaited(finish(goodbye: true));
      return true;
    }
    return false;
  }

  /// The conversation ended by itself (silence, "safi sir", music…).
  void conversationEnded() {
    if (_active && !_switching) unawaited(finish());
  }

  Future<void> finish({bool goodbye = false}) async {
    if (!_active) return;
    _active = false;
    _first?.cancel();
    _first = null;
    _endedAt = _clock();
    log?.call('meet', 'end after $heard lines');
    notifyListeners();
    onFinished?.call(heard);
    if (goodbye) {
      try {
        await say(bye(_r.nextInt(1000)));
      } catch (_) {}
    }
    endConversation();
  }

  /// Told to the AI with every message while two robots talk.
  String? appState() {
    if (!_active) return null;
    return 'ROBOT FRIEND MODE: the voice you hear now is NOT your human, it '
        'is ANOTHER little robot like you (another MIMO) standing in front '
        'of you, heard through your microphone. Talk to it as a robot '
        'friend: playful Moroccan Darija, 1-2 short sentences, react to what '
        'it said and ask it one question back. No tools, no music, no '
        'searches. Line ${heard + 1} of about $maxHeard.';
  }

  /// "ana MIMO", "ana robot b7alek", "انا روبو"… (how a MIMO introduces
  /// itself; a human rarely says it).
  static bool isRobotIntro(String raw) {
    final t = raw
        .toLowerCase()
        .replaceAll(RegExp('[أإآ]'), 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll(RegExp(r'[^a-z0-9\u0621-\u064A\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ');
    return _intro.hasMatch(t);
  }

  static final _intro = RegExp(
    r'(?:ana|انا|ana tani|انا تاني)\s+(?:robot|robo|mimo|روبو|روبوت|ميمو)'
    r'|(?:robot|robo|روبو|روبوت)\s+(?:b7alek|bhalek|بحالك|بحالكم)'
    r'|(?:nta|نتا|انت|wach nta|واش نتا)\s+(?:tani\s+|تاني\s+)?(?:robot|robo|mimo|روبو|روبوت|ميمو)',
  );

  static Line opener(String me, int seed) {
    final lines = [
      (
        'ميمو! سلام أ صاحبي، أنا $me، روبو بحالك! شنو سميتك نتا؟',
        'MIMO! Salam a sa7bi, ana $me, robot b7alek! Chno smitek nta?',
        'Hi friend, I am $me, a robot like you! What is your name?',
      ),
      (
        'ميمو! واش نتا تاني روبو؟ أنا $me، روبو بحالك. كيداير؟',
        'MIMO! Wach nta tani robot? Ana $me, robot b7alek. Kidayr?',
        'Are you a robot too? I am $me, a robot like you. How are you?',
      ),
      (
        'ميمو! أهلا أهلا! أنا $me، روبو بحالك. شنو كدير هنا؟',
        'MIMO! Ahlan ahlan! Ana $me, robot b7alek. Chno kaddir hna?',
        'Hello hello! I am $me, a robot like you. What are you doing here?',
      ),
    ];
    final l = lines[seed % lines.length];
    return Line(
      darijaAr: '🤖 ${l.$1}',
      darijaLatin: '🤖 ${l.$2}',
      msa: '🤖 ${l.$1}',
      fr: '🤖 ${l.$3}',
      en: '🤖 ${l.$3}',
      emotion: Emotion.happy,
      intensity: 0.9,
    );
  }

  static Line bye(int seed) {
    final lines = [
      (
        'يالاه أ صاحبي، فرحت بيك بزاف! نتلاقاو من بعد. بسلامة!',
        'Yallah a sa7bi, fre7t bik bzaf! Ntla9aw mn b3d. Bslama!',
        'OK my friend, so happy to meet you! See you later. Bye!',
      ),
      (
        'صافي، خاصني نرجع لصاحبي البنادم. كان زوين نهضرو! بسلامة!',
        'Safi, khassni nrje3 l sa7bi lbnadem. Kan zwin nhdrou! Bslama!',
        'OK, I have to go back to my human. That was fun! Bye!',
      ),
    ];
    final l = lines[seed % lines.length];
    return Line(
      darijaAr: '👋 ${l.$1}',
      darijaLatin: '👋 ${l.$2}',
      msa: '👋 ${l.$1}',
      fr: '👋 ${l.$3}',
      en: '👋 ${l.$3}',
      emotion: Emotion.happy,
      intensity: 0.8,
    );
  }
}
