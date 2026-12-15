import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/action_log.dart';
import '../../core/latency_tracer.dart';
import '../../core/backend_client.dart';
import '../../core/connectivity.dart';
import '../../core/error_log.dart';
import '../brain/brain_models.dart';
import '../brain/command_parser.dart';
import '../behavior/novelty.dart';
import '../brain/fast_path.dart';
import '../together/together_skills.dart';
import '../timers/timer_service.dart';
import '../face/face_act.dart';
import '../brain/text_normalizer.dart';
import '../memory/memory_store.dart';
import '../music/music_controller.dart';
import '../music/music_models.dart';
import '../personality/companion_controller.dart';
import '../personality/conversation_context.dart';
import '../personality/emotion.dart';
import '../personality/temper.dart';
import '../personality/temper_lines.dart';
import '../personality/emotion_detector.dart';
import '../personality/personality_responses.dart';
import '../personality/voice_state.dart';
import '../settings/app_settings.dart';
import '../voice/voice_controller.dart';
import '../games/game_session.dart';
import '../morocco/amthal.dart';
import '../morocco/morocco_day.dart';
import 'chat_models.dart';
import 'result_lines.dart';

/// Hooks into the rest of the app (navigation, settings, listening).
class ChatHooks {
  const ChatHooks({
    required this.updateSettings,
    this.openSettings,
    this.openMusic,
    this.openCamera,
    this.requestListen,
    this.wakeBackend,
    this.currentView,
    this.userSpoke,
    this.lookAround,
    this.game,
    this.startGame,
    this.tracer,
    this.actions,
  });
  final void Function(AppSettings Function(AppSettings) update) updateSettings;

  /// Debug: latency marks (request sent, first token).
  final LatencyTracer? tracer;

  /// Debug: the last 50 things MIMO did.
  final ActionLog? actions;
  final VoidCallback? openSettings;
  final VoidCallback? openMusic;

  /// Opens the live camera screen ("7el camera", "chouf hadi").
  final VoidCallback? openCamera;

  /// Starts the mic flow (permission rationale etc.). Returns true if listening.
  final Future<bool> Function()? requestListen;

  /// Re-checks a sleeping backend with a long timeout (free hosting wakes in
  /// about a minute). When null, an unreachable server means offline at once.
  final Future<void> Function()? wakeBackend;

  /// The latest picture from the robot's eyes (front camera on the face
  /// screen), or null when its eyes are off.
  final Uint8List? Function()? currentView;

  /// Tells the eyes the user just spoke (it waits before reacting).
  final VoidCallback? userSpoke;

  /// One picture from the BACK camera ("chouf chno kayn 9damek", "look
  /// around"), then back to the front eyes. Null when the camera is off.
  final Future<Uint8List?> Function()? lookAround;

  /// A riddle / question is waiting: checks the answer (offline). Null =
  /// no game waiting.
  final GameReply? Function(String text)? game;

  /// "nl3bo" / "7ajitek" / "quiz": starts a mini-game and returns what MIMO
  /// says first (null = no game started).
  final Line? Function(String text)? startGame;

  /// The same hooks with some replaced (the UI layer adds navigation and
  /// the mic flow on top of the provider's hooks without dropping them).
  ChatHooks copyWith({
    void Function(AppSettings Function(AppSettings) update)? updateSettings,
    VoidCallback? openSettings,
    VoidCallback? openMusic,
    VoidCallback? openCamera,
    Future<bool> Function()? requestListen,
  }) => ChatHooks(
    updateSettings: updateSettings ?? this.updateSettings,
    openSettings: openSettings ?? this.openSettings,
    openMusic: openMusic ?? this.openMusic,
    openCamera: openCamera ?? this.openCamera,
    requestListen: requestListen ?? this.requestListen,
    wakeBackend: wakeBackend,
    currentView: currentView,
    userSpoke: userSpoke,
    lookAround: lookAround,
    game: game,
    startGame: startGame,
    tracer: tracer,
    actions: actions,
  );
}

/// The single pipeline for typed AND spoken input:
/// (1) local command parser → (2) AI brain → offline presets when needed.
class ChatController extends ChangeNotifier {
  ChatController({
    required this.backend,
    required this.settings,
    required this.net,
    required this.voice,
    required this.music,
    required this.memory,
    required this.companion,
    required this.log,
    required this.hooks,
    this.parser = const CommandParser(),
    this.detector = const EmotionDetector(),
    PersonalityResponses? responses,
    ConversationContext? context,
    DateTime Function()? clock,
    TimerService? timers,
    this.fastPath = const FastPath(),
    this.fillerDelay = const Duration(seconds: 3),
    this.morocco,
    this.moroccoExtra,
    this.memoryHooks,
    this.together,
  }) : responses = responses ?? PersonalityResponses(),
       context = context ?? ConversationContext(),
       _clock = clock ?? DateTime.now,
       timers = timers ?? TimerService(clock: clock) {
    this.timers.onDone = _timerRang;
  }

  /// Kitchen timers ("minuteur 5 d9aye9"), answered on the phone.
  final TimerService timers;

  /// Time / date / timer questions answered at once, no AI, no internet.
  final FastPath fastPath;

  /// Prayer times, Hijri date, Ramadan, proverbs (roadmap step 4).
  final MoroccoDay? morocco;

  /// Extra Moroccan context for the AI (favourite team…).
  final String? Function()? moroccoExtra;

  /// Dreams, diary and family faces (roadmap step 5).
  final MemoryHooks? memoryHooks;

  /// Step 6: focus sessions, the other MIMO, sums, offline skills.
  final TogetherHooks? together;

  void _timerRang(MimoTimer t) {
    if (_disposedChat) return;
    unawaited(sayLocal(FastLines.timerDone(t.duration), robotInitiated: true));
  }

  bool _disposedChat = false;

  /// A slow answer gets a short spoken "wait a bit…" after this long so the
  /// silence never feels broken (null = never).
  Duration? fillerDelay;
  int _fillerTurn = 0;

  static const _fillers = [
    Line(
      darijaAr: 'تسنا شوية، كنفكر…',
      darijaLatin: 'tsna chwiya, kanfekker…',
      msa: 'لحظة، أفكر…',
      fr: 'Attends, je réfléchis…',
      en: 'Hmm, let me think…',
    ),
    Line(
      darijaAr: 'هممم، خليني نفكر واحد شوية…',
      darijaLatin: 'hmmm, khellini nfekker wa7d chwiya…',
      msa: 'دعني أفكر قليلا…',
      fr: 'Hmm, laisse-moi réfléchir…',
      en: 'Give me a second…',
    ),
    Line(
      darijaAr: 'لحظة أ صاحبي…',
      darijaLatin: 'la7da a sahbi…',
      msa: 'لحظة يا صديقي…',
      fr: 'Une seconde, mon ami…',
      en: 'One moment, my friend…',
    ),
  ];

  /// A short spoken line for a failed answer (the bubble keeps the code).
  static Line errorLine(String? code) => switch (code) {
    'noInternet' => const Line(
      darijaAr: 'ماكاينش الأنترنيت دابا، ماقدرتش نجاوبك.',
      darijaLatin: 'makaynch l internet daba, ma9dertch njawbek.',
      msa: 'لا يوجد اتصال بالإنترنت الآن.',
      fr: "Pas d'internet pour l'instant, je ne peux pas répondre.",
      en: "No internet right now, I can't answer.",
      emotion: Emotion.sad,
      intensity: 0.4,
    ),
    'timeout' => const Line(
      darijaAr: 'السيرفور طول بزاف، عاود قولها ليا.',
      darijaLatin: 'serveur tawel bzaf, 3awed 9olha lia.',
      msa: 'تأخر الخادم كثيرا، أعد من فضلك.',
      fr: 'Le serveur a mis trop de temps, redis-le-moi.',
      en: 'The server took too long, please say it again.',
      emotion: Emotion.sad,
      intensity: 0.4,
    ),
    'rateLimited' => const Line(
      darijaAr: 'سولتيني بزاف دقة وحدة، تسنا شوية وعاود.',
      darijaLatin: 'soltini bzaf d9a we7da, tsna chwiya w 3awed.',
      msa: 'طلبات كثيرة، انتظر قليلا ثم أعد.',
      fr: 'Trop de questions à la fois, attends un peu.',
      en: 'Too many questions at once, wait a little.',
      emotion: Emotion.sad,
      intensity: 0.4,
    ),
    _ => const Line(
      darijaAr: 'كاين شي مشكل فالسيرفور، عاود قولها ليا عافاك.',
      darijaLatin: 'kayn chi mochkil f serveur, 3awed 9olha lia 3afak.',
      msa: 'هناك مشكلة في الخادم، أعد من فضلك.',
      fr: 'Il y a un souci avec le serveur, redis-le-moi.',
      en: 'Something went wrong on the server, please say it again.',
      emotion: Emotion.sad,
      intensity: 0.4,
    ),
  };

  /// The filler for the next slow answer (rotates, never twice in a row).
  Line nextFiller() => _fillers[_fillerTurn++ % _fillers.length];

  final BackendClient backend;
  final AppSettings Function() settings;
  final NetState Function() net;
  final VoiceController voice;
  final MusicController music;
  final MemoryStore memory;
  final CompanionController companion;
  final ErrorLog log;
  ChatHooks hooks;
  final CommandParser parser;
  final EmotionDetector detector;
  final PersonalityResponses responses;
  final ConversationContext context;
  final DateTime Function() _clock;

  final List<ChatMessage> messages = [];
  bool busy = false;
  int _id = 0;
  bool _wasSpeaking = false;
  StreamSubscription<BrainEvent>? _brainSub;
  Completer<void>? _brainDone;
  ChatMessage? _brainMsg;
  int _brainGen = 0;

  /// True while the robot talks on its own (a proactive line or its
  /// goodnight): that is not the user being active.
  bool robotTalking = false;

  /// Photos currently shown on the face screen ("wrini …"); empty = none.
  List<ChatImage> shownImages = const [];
  String? shownImagesQuery;

  void clearShownImages() {
    if (shownImages.isEmpty) return;
    shownImages = const [];
    shownImagesQuery = null;
    notifyListeners();
  }

  /// Drops the in-flight AI request (new input, stop button, dispose).
  ///
  /// Cancelling a subscription does not fire onDone, so the waiting send()
  /// is released explicitly; the cancel itself is not awaited because the
  /// backend stream is an async* generator that may be blocked on the
  /// network. An empty "thinking" bubble is removed; streamed partial text
  /// is kept as-is (never completed or invented).
  void _abandonBrain() {
    _brainGen++;
    final sub = _brainSub;
    _brainSub = null;
    if (sub != null) unawaited(sub.cancel());
    final m = _brainMsg;
    _brainMsg = null;
    if (m != null && m.streaming) {
      if (m.text.isEmpty) {
        messages.remove(m);
      } else {
        m
          ..streaming = false
          ..phase = null;
      }
    }
    final d = _brainDone;
    _brainDone = null;
    if (d != null && !d.isCompleted) d.complete();
    if (busy) {
      busy = false;
      voice.setThinking(false);
    }
  }

  /// Stop button: cancels a pending AI request and any speech.
  Future<void> stop() async {
    _abandonBrain();
    notifyListeners();
    await voice.interrupt();
  }

  String _nextId() => '${++_id}';

  /// Questions about what the robot sees.
  static final _seesRe = RegExp(
    r'(?:^|\s)(?:chouf|chof|chofti|choufti|katchouf|katchof|kat?chouf|tchouf|tchof|chno hada|chnou hada|chno hadi|chnou hadi|chno hado|ach hada|ach hadi|achno hada|chno f yeddi|chno 3ndi|wach katchouf|wach katchof|wach kayban|regarde|tu vois|c est quoi ca|qu est ce que c est|what is this|whats this|what s this|can you see|do you see|look at|شوف|شفتي|كتشوف|تشوف|شنو هادا|شنو هادي|شنو هادو|اش هادا|اش هادي|اشنو هادا|شنو فيدي|شنو عندي)(?:\s|$|[?!.])',
  );

  static final _aroundRe = RegExp(
    r'(?:chouf|chof|tchouf|tchof|chno kayn|achno kayn|ach kayn|chno kain)\s+(?:chno kayn\s+|ach kayn\s+)?(?:9damek|qodamek|9damk|dork|dorr|7dak|hdak|lbit|l bit|lbayt|lte7t|lt7t|lfo9|mn lor|lor|lkhelf|f lbit|f dar)|(?:lcamera|camera|lkamira)\s+(?:lor|dyal lor|lkhelfiya|lkhalfiya)|look around|what s in front of you|whats in front of you|what is in front of you|look behind|regarde autour|regarde devant toi|qu est ce qu il y a devant toi|derriere toi|شوف شنو كاين قدامك|شوف قدامك|شنو كاين قدامك|شوف البيت|دور شوف|شوف اللور|الكاميرا اللورانية|الكاميرا اللي لور',
  );

  static final _trickRe = RegExp(
    r'(?:wrini|werini|dir|dir lia|dir liya|3tini)\s+(?:chi|wa7d)\s+(?:trick|tri9|7araka|7arka|l3ba|haraka)|(?:chi|wa7d)\s+(?:trick|7araka)\s+jdida|t3llemti\s+chi|t3lemti\s+chi|chno t3llemti|chno t3lemti|montre moi un tour|fais un tour|un tour de magie|chow me a trick|show me a trick|do a trick|any new tricks|(?:وريني|دير|دير ليا)\s+(?:شي|واحد)\s+(?:حركه|تريك|حركة)|شنو تعلمتي|تعلمتي شي',
  );

  /// MIMO asked to play and waits for "ah" / "la" until then.
  DateTime? _playOfferUntil;

  /// Called after MIMO asked to play (life engine initiative).
  void offerPlay({Duration window = const Duration(seconds: 60)}) =>
      _playOfferUntil = _clock().add(window);

  static final _gameRe = RegExp(
    r'(?:^|\s)(?:nl3bo|nla3bo|nl3bou|yallah nl3bo|l3eb m3aya|l3b m3aya|bghit nl3eb|7ajitek|7ajiti|7ajia|7jaya|devinette|riddle|quiz|lets play|let s play|on joue|jouons|joue avec moi|نلعبو|يالله نلعبو|لعب معايا|حاجيتك|حجايه|حاجيه|سؤال بثلاث|سرعه)(?:\s|$)',
  );

  static final _rememberRe = RegExp(
    r'^(?:3[q9]el|aq[l]|3a9el|tfeker|tfkker|remember|retiens|souviens toi|n3qel|عقل|تفكر|تذكر)\s+(?:3la|3ela|bli|that|que|على|بلي|ان)?\s*(.+)$',
  );

  ChatMessage _sahbi(
    Line line,
    ChatKind kind, {
    List<ActionResult> results = const [],
  }) {
    final s = settings();
    return ChatMessage(
      id: _nextId(),
      role: ChatRole.sahbi,
      text: line.display(s.replyLanguage, latinDarija: s.latinDarija),
      ttsText: line.tts(s.replyLanguage),
      language: s.replyLanguage,
      kind: kind,
      results: results,
    );
  }

  Future<void> _say(
    ChatMessage m, {
    Emotion? emotion,
    double intensity = 0.6,
  }) async {
    messages.add(m);
    notifyListeners();
    if (emotion != null) companion.show(DetectedEmotion(emotion, intensity));
    await voice.speak(m.ttsText ?? m.text, language: m.language);
  }

  /// Typed or spoken input.
  Future<void> send(String raw) async {
    final text = raw.trim();
    if (text.isEmpty) return;
    robotTalking = false;
    shownImages = const []; // a new subject: the old photos leave the face
    shownImagesQuery = null;
    // Back after hours while MIMO felt lonely (checked before this input
    // counts as company).
    final missed = companion.life.missedYou();
    companion.interact();
    hooks.userSpoke?.call();
    memoryHooks?.onUserText?.call();
    together?.onUserText?.call();
    _wasSpeaking = voice.state == VoiceState.speaking;
    await voice.interrupt(); // new input interrupts speech
    _abandonBrain();
    messages.add(
      ChatMessage(
        id: _nextId(),
        role: ChatRole.user,
        text: text,
        language: isArabicScript(text) ? 'ar' : 'latin',
        kind: ChatKind.ai,
      ),
    );
    notifyListeners();
    // Immediate reaction to the user's tone (rules, offline).
    final userTone = detector.detect(text);
    if (userTone.emotion != Emotion.neutral) {
      companion.show(userTone, hold: const Duration(seconds: 4));
    }

    // Two MIMOs talking for real: the other robot's line goes straight to
    // the AI (no local commands, games or timers from its words).
    if (_togetherState() != null) {
      await _askBrain(text);
      return;
    }

    // Character: an insult makes him sulk, sorry / "kanbghik" makes up.
    switch (companion.temper.heard(text)) {
      case TemperChange.insulted:
        companion.life.insulted();
        companion.startSulkFace();
        voice.setThinking(false);
        final line = TemperLines.pick(TemperLines.insulted);
        await _say(_sahbi(line, ChatKind.command));
        return;
      case TemperChange.madeUp:
        companion.life.sweetWord();
        companion.madeUp();
        if (text.split(RegExp(r'\s+')).length <= 4) {
          voice.setThinking(false);
          final line = TemperLines.pick(TemperLines.madeUp);
          await _say(_sahbi(line, ChatKind.command));
          return;
        }
      case TemperChange.none:
        break;
    }

    // MIMO asked to play: "ah / wakha" starts a game, "la" declines.
    final offer = _playOfferUntil;
    if (offer != null) {
      _playOfferUntil = null;
      if (_clock().isBefore(offer)) {
        final yes = PlayLines.answer(normalizeText(text));
        if (yes == true) {
          const kinds = ['7ajitek', 'quiz', '7ajitek'];
          final first = hooks.startGame?.call(kinds[_id % kinds.length]);
          if (first != null) {
            companion.life.played();
            voice.setThinking(false);
            await _say(
              _sahbi(first, ChatKind.command),
              emotion: first.emotion,
              intensity: first.intensity,
            );
            return;
          }
        } else if (yes == false) {
          voice.setThinking(false);
          await _say(
            _sahbi(PlayLines.declined, ChatKind.command),
            emotion: PlayLines.declined.emotion,
            intensity: PlayLines.declined.intensity,
          );
          return;
        }
      }
    }

    // "Wrini chi 7araka" / "show me a trick": one of the tricks it knows
    // (the one learned this week first).
    final tricks = companion.tricks;
    if (tricks != null && _trickRe.hasMatch(normalizeText(text))) {
      final t =
          tricks.toAnnounce ??
          companion.novelty.pick<Trick>('trick', tricks.unlocked, (t) => t.id);
      tricks.announced = tricks.toAnnounce == null ? tricks.announced : t.id;
      companion.playTrick(t, silent: true);
      voice.setThinking(false);
      hooks.actions?.add('trick', t.id);
      await _say(
        _sahbi(t.line, ChatKind.command),
        emotion: t.line.emotion,
        intensity: t.line.intensity,
      );
      return;
    }

    // Back after a long time: a happy "I missed you" to a greeting.
    if (missed) {
      companion.play(FaceAct.love);
      if (responses.detectIntent(text) == OfflineIntent.greeting) {
        voice.setThinking(false);
        await _say(
          _sahbi(PlayLines.missedYou, ChatKind.command),
          emotion: PlayLines.missedYou.emotion,
          intensity: PlayLines.missedYou.intensity,
        );
        return;
      }
    }

    // Mini-game: the answer to MIMO's riddle / question (offline check).
    final g = hooks.game?.call(text);
    if (g != null) {
      voice.setThinking(false);
      if (g.won) companion.play(FaceAct.sparkle);
      await _say(
        _sahbi(g.line, ChatKind.command),
        emotion: g.line.emotion,
        intensity: g.line.intensity,
      );
      return;
    }
    // Step 6: focus, the other MIMO, sums, "what can you do offline".
    final tg = together?.handle(text);
    if (tg != null) {
      hooks.actions?.add(
        'together',
        text.length > 40 ? text.substring(0, 40) : text,
      );
      voice.setThinking(false);
      final line = tg.line;
      if (line != null) {
        await _say(
          _sahbi(line, ChatKind.command),
          emotion: line.emotion,
          intensity: line.intensity,
        );
      }
      tg.after?.call();
      return;
    }

    if (_gameRe.hasMatch(normalizeText(text))) {
      final first = hooks.startGame?.call(text);
      if (first != null) {
        companion.life.played();
        voice.setThinking(false);
        await _say(
          _sahbi(first, ChatKind.command),
          emotion: first.emotion,
          intensity: first.intensity,
        );
        return;
      }
    }

    // "3afak" right after he asked for the magic word: he does the skit.
    final asked = companion.temper.pleaseFollowUp(text);
    if (asked != null) {
      await _playSkit(asked);
      return;
    }

    // Step 5: dreams, the diary, "chkoun ana?", "3a9el 3lia, ana …".
    final mh = memoryHooks;
    if (mh != null) {
      final mi = fastPath.memory(text);
      if (mi != null) {
        final line = switch (mi) {
          AskDream() => mh.dream(),
          AskDiary() => mh.diary(),
          WhoAmI() => await mh.whoAmI(),
          RememberFace(:final name, :final relation) => await mh.rememberFace(
            name,
            relation,
          ),
          _ => null,
        };
        if (line != null) {
          hooks.actions?.add('memory', mi.runtimeType.toString());
          voice.setThinking(false);
          await _say(
            _sahbi(line, ChatKind.command),
            emotion: line.emotion,
            intensity: line.intensity,
          );
          return;
        }
      }
    }

    // Memory: "3qel 3la ..." / "remember that ..."
    final rem = _rememberRe.firstMatch(normalizeText(text, collapse: false));
    if (rem != null) {
      final ok = await memory.addFact(rem.group(1)!);
      final r = ok
          ? const ActionResult.ok('Remembered')
          : const ActionResult.fail('memory_off');
      final line = resultLine(r);
      voice.setThinking(false);
      await _say(
        _sahbi(line, ChatKind.command, results: [r]),
        emotion: line.emotion,
      );
      return;
    }

    // (0) Fast path: time, date, timers — instant, offline, no AI.
    final fast = fastPath.parse(text);
    final m = morocco;
    final now0 = _clock();
    // Moroccan answers need the calendar; "fo9ach lftour" outside Ramadan
    // is probably breakfast: the AI answers that.
    final skipFast = switch (fast) {
      AskPrayer() ||
      AskAllPrayers() ||
      AskS7our() ||
      AskRamadan() ||
      AskHijri() ||
      AskProverb() ||
      AskWord() => m == null,
      AskFtour() => m == null || !m.isRamadan,
      // Without the memory hooks these go to the AI.
      AskDream() || AskDiary() || WhoAmI() || RememberFace() => true,
      _ => false,
    };
    if (fast != null && !skipFast) {
      final now = now0;
      final line = switch (fast) {
        // The Moroccan calendar follows its own clock (one clock per day).
        AskPrayer(:final prayer) =>
          prayer == null
              ? m!.nextPrayerLine(m.now)
              : m!.prayerTime(prayer, m.now),
        AskAllPrayers() => m!.allPrayers(m.now),
        AskFtour() => m!.ftourLine(m.now),
        AskS7our() => m!.s7ourLine(m.now),
        AskRamadan() => m!.ramadanLine(m.now),
        AskHijri() => m!.hijriLine(m.now),
        AskProverb() => m!.mtelLine(
          m: companion.novelty.pick<Mtel>('mtel', amthal, (x) => x.latin),
        ),
        AskWord() => m!.kelmaLine(),
        AskTime() => FastLines.time(now),
        AskDate() => FastLines.date(now),
        SetTimer(:final duration) => () {
          timers.start(duration);
          return FastLines.timerSet(duration);
        }(),
        CancelTimer() =>
          timers.cancelAll() > 0 ? FastLines.timerCancelled : FastLines.noTimer,
        TimerLeft() => FastLines.timerLeft(timers.nextLeft),
        AskDream() ||
        AskDiary() ||
        WhoAmI() ||
        RememberFace() => throw StateError('memory intents are handled above'),
      };
      hooks.actions?.add('fast_path', fast.runtimeType.toString());
      voice.setThinking(false);
      await _say(
        _sahbi(line, ChatKind.command),
        emotion: line.emotion,
        intensity: line.intensity,
      );
      return;
    }

    // (1) Local deterministic commands.
    var cmd = parser.parse(text);

    // The robot's eyes are open: "chouf hadi" / "chno hada?" / "wach
    // katchouf…" go to the AI with what it sees right now (no camera
    // screen). "7el camera" still opens the camera screen.
    final nt = normalizeText(text);
    // "Look around / what's in front of you": one picture from the back
    // camera (the phone's other side), then the eyes come back.
    final look = hooks.lookAround;
    if (look != null && _aroundRe.hasMatch(nt)) {
      final rear = await look();
      if (rear != null) {
        await _askBrain(text, image: rear);
        return;
      }
    }
    final view = hooks.currentView?.call();
    if (view != null &&
        ((cmd?.type == CommandType.openCamera &&
                !CommandParser.mentionsCamera(nt)) ||
            (cmd == null && _seesRe.hasMatch(nt)))) {
      await _askBrain(text, image: view);
      return;
    }

    if (cmd != null && cmd.type == CommandType.faceAct) {
      final act = FaceActInfo.fromWire(cmd.query);
      if (act != null) {
        final d = companion.temper.decide(act, text);
        final no = TemperLines.forDecision(d);
        if (no != null) {
          voice.setThinking(false);
          if (d == SkitDecision.refuseSulking) companion.startSulkFace();
          await _say(
            _sahbi(no, ChatKind.command),
            emotion: no.emotion,
            intensity: no.intensity,
          );
          return;
        }
      }
    }
    if (cmd != null) {
      final r = await execute(cmd);
      hooks.actions?.add(
        'command',
        cmd.type.name,
        '${r.ok ? 'ok' : 'failed'} ${r.message}',
      );
      final line = resultLine(r);
      voice.setThinking(false);
      final m = _sahbi(line, ChatKind.command, results: [r]);
      // Don't talk over music we just started, or after "stop talking".
      final quiet =
          cmd.type == CommandType.stopSpeaking ||
          cmd.type == CommandType.listen ||
          (cmd.type == CommandType.stopGeneric &&
              r.message == 'Stopped talking') ||
          (cmd.type == CommandType.musicPlay &&
              r.ok &&
              r.message.startsWith('Playing'));
      if (quiet) {
        messages.add(m);
        notifyListeners();
        companion.show(DetectedEmotion(line.emotion, line.intensity));
      } else {
        await _say(m, emotion: line.emotion, intensity: line.intensity);
      }
      return;
    }

    // (2) AI brain or honest offline fallback.
    await _askBrain(text);
  }

  /// The robot reacts out loud to something its eyes saw (the AI wrote the
  /// line). Not counted as the user being active.
  Future<void> sayFromEyes({
    required String text,
    String? tts,
    Emotion? emotion,
    double intensity = 0.7,
  }) async {
    final s = settings();
    robotTalking = true;
    try {
      await _say(
        ChatMessage(
          id: _nextId(),
          role: ChatRole.sahbi,
          text: text,
          ttsText: tts ?? text,
          language: s.replyLanguage,
          kind: ChatKind.ai,
        ),
        emotion: emotion,
        intensity: intensity,
      );
    } finally {
      robotTalking = false;
    }
  }

  /// Plays a skit asked by voice and says its line.
  Future<void> _playSkit(FaceAct act) async {
    final r = await execute(Command(CommandType.faceAct, query: act.wire));
    final line = resultLine(r);
    voice.setThinking(false);
    await _say(
      _sahbi(line, ChatKind.command, results: [r]),
      emotion: line.emotion,
      intensity: line.intensity,
    );
  }

  /// Camera "photo mode": ask the AI about one picture. Used when the live
  /// video session is unavailable. Returns the index of the user message so
  /// the camera screen can show the reply that follows it.
  Future<int> sendPhoto(Uint8List jpeg, String question) async {
    companion.interact();
    await voice.interrupt();
    _abandonBrain();
    final at = messages.length;
    messages.add(
      ChatMessage(
        id: _nextId(),
        role: ChatRole.user,
        text: '📷 $question',
        language: isArabicScript(question) ? 'ar' : 'latin',
        kind: ChatKind.ai,
      ),
    );
    notifyListeners();
    await _askBrain(question, image: jpeg);
    return at;
  }

  /// Speak an earlier Sahbi message again.
  Future<void> replay(ChatMessage m) async {
    if (m.role != ChatRole.sahbi || m.text.isEmpty) return;
    await voice.interrupt();
    await voice.speak(m.ttsText ?? m.text, language: m.language);
  }

  Future<void> retry(ChatMessage failed) async {
    final t = failed.retryText;
    if (t == null) return;
    messages.remove(failed);
    notifyListeners();
    await _askBrain(t);
  }

  String? _offlineReason() {
    final s = settings();
    final n = net();
    if (!s.sendToAi) return 'ai_disabled';
    if (s.offlineMode) return 'offline_mode';
    if (!backend.hasBaseUrl) return 'backend_not_set';
    if (!n.hasNetwork) return 'no_internet';
    if (n.backendReachable != true) return 'server_unreachable';
    if (!n.aiConfigured) return 'ai_not_configured';
    return null;
  }

  Future<void> _offline(String text, String reason) async {
    final intent = responses.detectIntent(text);
    final line = intent != null
        ? responses.forIntent(intent, _clock(), robotName: settings().robotName)
        : responses.offlineFallback();
    final m = _sahbi(line, ChatKind.offline)..errorCode = reason;
    voice.setThinking(false);
    await _say(m, emotion: line.emotion, intensity: line.intensity);
  }

  /// Shows "waking the server…" while [ChatHooks.wakeBackend] runs.
  /// Returns the new offline reason ('' = online now), or null if the user
  /// sent something else or pressed stop meanwhile.
  Future<String?> _wakeBackend() async {
    busy = true;
    voice.setThinking(true);
    final m = ChatMessage(
      id: _nextId(),
      role: ChatRole.sahbi,
      text: '',
      language: settings().replyLanguage,
      kind: ChatKind.ai,
      streaming: true,
      phase: 'waking',
    );
    messages.add(m);
    notifyListeners();
    final released = Completer<void>();
    final gen = _brainGen;
    _brainDone = released;
    _brainMsg = m;
    await Future.any([hooks.wakeBackend!(), released.future]);
    if (gen != _brainGen) return null;
    _brainDone = null;
    _brainMsg = null;
    messages.remove(m);
    busy = false;
    notifyListeners();
    return _offlineReason() ?? '';
  }

  /// The robot speaks first (the user has been quiet): a joke, a riddle, a
  /// question… written by the AI. Silent when the AI is not reachable (no
  /// error bubble for something the user did not ask). Returns true if it
  /// spoke.
  Future<bool> proactive() async {
    if (busy || _offlineReason() != null) return false;
    if (voice.state != VoiceState.idle) return false;
    robotTalking = true;
    try {
      return await _askBrain('', proactive: true);
    } finally {
      robotTalking = false;
    }
  }

  /// Says a fixed line (goodbye, goodnight) without the AI. When
  /// [robotInitiated] it does not count as the user being active.
  Future<void> sayLocal(
    Line line, {
    bool robotInitiated = false,
    bool showEmotion = true,
  }) async {
    if (robotInitiated) robotTalking = true;
    try {
      await _say(
        _sahbi(line, ChatKind.command),
        emotion: showEmotion ? line.emotion : null,
        intensity: line.intensity,
      );
    } finally {
      if (robotInitiated) robotTalking = false;
    }
  }

  /// image.show: fetches free photos and attaches them to [m].
  Future<ActionResult> _showImages(ChatMessage m, Object? query) async {
    if (query is! String || query.trim().isEmpty) {
      return const ActionResult.fail('images: no subject');
    }
    final q = query.trim();
    try {
      final list = [
        for (final j in await backend.images(q)) ?ChatImage.fromJson(j),
      ];
      if (list.isEmpty) return ActionResult.fail('images_not_found:$q');
      m
        ..images = list
        ..imageQuery = q;
      shownImages = list;
      shownImagesQuery = q;
      notifyListeners();
      return const ActionResult.ok('Showing photos');
    } catch (e) {
      log.add('images', '$e');
      return ActionResult.fail('images_unavailable: $e');
    }
  }

  Map<String, dynamic> _request(
    String text, {
    Uint8List? image,
    bool proactive = false,
  }) {
    final s = settings();
    final now = _clock();
    return {
      'message': proactive ? '.' : text,
      if (proactive) 'mode': 'proactive',
      if (image != null)
        'image': {'mime': 'image/jpeg', 'data': base64Encode(image)},
      'history': [for (final t in context.turns) t.toJson()],
      'summary': ?context.summary,
      'settings': {
        'reply_language': s.replyLanguage,
        'darija_script': s.darijaScript,
        'humor': s.humor,
        'formality': s.formality,
        if (s.userName.trim().isNotEmpty) 'user_name': s.userName.trim(),
        if (s.robotName.isNotEmpty) 'robot_name': s.robotName,
        'brain': s.fastBrain ? 'fast' : 'smart',
      },
      if (memory.consentFacts && memory.facts.isNotEmpty)
        'memory': {'facts': memory.factsForBrain()},
      'client': {
        'local_time': now.toIso8601String(),
        'app_state': _cap(
          600,
          [
            ?_togetherState(),
            music.playing
                ? 'music playing: ${music.snapshot.current?.title ?? ''}'
                : 'idle',
            ?companion.temper.moodForBrain,
            'feels ${companion.life.mood}',
            ?_moroccoState(now),
            ?_memoryState(),
          ].join('; '),
        ),
        if (proactive) 'recent_remarks': companion.novelty.last('remark', 8),
      },
    };
  }

  static String _cap(int n, String s) => s.length > n ? s.substring(0, n) : s;

  String? _togetherState() {
    try {
      final s = together?.appState?.call();
      return s == null || s.isEmpty ? null : s;
    } catch (_) {
      return null;
    }
  }

  String? _memoryState() {
    try {
      final s = memoryHooks?.appState?.call();
      if (s == null || s.isEmpty) return null;
      return s.length > 200 ? s.substring(0, 200) : s;
    } catch (_) {
      return null;
    }
  }

  String? _moroccoState(DateTime now) {
    final m = morocco;
    if (m == null) return null;
    try {
      final extra = moroccoExtra?.call();
      final s = [m.appState(now), ?extra].join('; ');
      return s.length > 380 ? s.substring(0, 380) : s;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _askBrain(
    String text, {
    Uint8List? image,
    bool proactive = false,
  }) async {
    var reason = _offlineReason();
    if (proactive && reason != null) return false;
    if (reason == 'server_unreachable' && hooks.wakeBackend != null) {
      final woke = await _wakeBackend();
      if (woke == null) return false; // superseded or stopped while waking
      reason = woke.isEmpty ? null : woke;
    }
    if (reason != null) {
      await _offline(text, reason);
      return true;
    }
    busy = true;
    voice.setThinking(true);
    companion.show(
      const DetectedEmotion(Emotion.curious, 0.4),
      hold: const Duration(seconds: 30),
    );
    final m = ChatMessage(
      id: _nextId(),
      role: ChatRole.sahbi,
      text: '',
      language: settings().replyLanguage,
      kind: ChatKind.ai,
      streaming: true,
      phase: 'thinking',
      proactive: proactive,
    );
    messages.add(m);
    notifyListeners();
    final done = Completer<void>();
    final gen = _brainGen;
    _brainDone = done;
    _brainMsg = m;
    BrainReply? reply;
    var first = true;
    if (!proactive) hooks.tracer?.mark(LatencyStage.requestSent);
    Future<bool>? filler;
    final fillerTimer = proactive || fillerDelay == null
        ? null
        : Timer(fillerDelay!, () {
            if (gen != _brainGen || reply != null || done.isCompleted) return;
            if (voice.state != VoiceState.thinking) return;
            final s = settings();
            hooks.actions?.add('voice', 'filler');
            filler = voice
                .speak(
                  nextFiller().tts(s.replyLanguage),
                  language: s.replyLanguage,
                )
                .whenComplete(() {
                  // Still waiting: back to "thinking" so nobody opens the mic.
                  if (gen == _brainGen && busy) voice.setThinking(true);
                });
          });
    _brainSub = backend
        .chat(_request(text, image: image, proactive: proactive))
        .listen(
          (e) {
            if (first) {
              first = false;
              if (!proactive) hooks.tracer?.mark(LatencyStage.firstToken);
            }
            switch (e) {
              case BrainStatus(:final phase):
                m.phase = phase;
              case BrainDelta(text: final t):
                m.text += t;
              case BrainFinal(reply: final r):
                reply = r;
            }
            notifyListeners();
          },
          onError: (Object err) {
            final code = err is BackendException
                ? err.code
                : BackendErrorCode.server;
            log.add(
              'brain',
              err is BackendException
                  ? '${err.code.name}: ${err.message}'
                  : '$err',
            );
            m
              ..streaming = false
              ..kind = ChatKind.error
              ..errorCode = code.name
              ..retryText = image == null ? text : null
              ..text = '';
            if (!done.isCompleted) done.complete();
          },
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
          cancelOnError: true,
        );
    await done.future;
    fillerTimer?.cancel();
    if (gen != _brainGen) return false; // superseded or stopped
    // Let a filler that is still playing finish its few words.
    final f = filler;
    if (f != null) {
      await f.timeout(const Duration(seconds: 4), onTimeout: () => false);
      if (gen != _brainGen) return false;
    }
    _brainSub = null;
    _brainDone = null;
    _brainMsg = null;
    busy = false;
    final r = reply;
    if (r == null && proactive) {
      // Nobody asked for it: drop it quietly instead of an error bubble.
      messages.remove(m);
      voice.setThinking(false);
      companion.show(const DetectedEmotion(Emotion.neutral, 0.5));
      notifyListeners();
      return false;
    }
    if (r == null) {
      if (m.kind != ChatKind.error) {
        // Stream ended without a final reply: treat as server error.
        m
          ..streaming = false
          ..kind = ChatKind.error
          ..errorCode = BackendErrorCode.server.name
          ..retryText = image == null ? text : null
          ..text = '';
      }
      // Say what went wrong (honestly, no invented answer), so a voice
      // conversation never just goes silent.
      final err = errorLine(m.errorCode);
      final lang = settings().replyLanguage;
      hooks.actions?.add('voice', 'error_line', m.errorCode ?? 'server');
      await voice.speak(err.tts(lang), language: lang);
      if (gen != _brainGen) return true;
      voice.setError(m.errorCode ?? 'server');
      companion.show(const DetectedEmotion(Emotion.sad, 0.3));
      notifyListeners();
      return true;
    }
    m
      ..text = r.displayText
      ..ttsText = r.ttsText
      ..language = r.language
      ..streaming = false
      ..phase = null
      ..sources = r.sources
      ..verification = r.verification
      ..searchUnavailable = r.searchUnavailable;
    final emo = detector.fromLlm(r.emotion.name, r.intensity);
    companion.show(emo);
    if (!proactive) {
      context.add('user', image == null ? text : '[photo] $text');
      unawaited(memory.addChat('user', text));
    }
    context.add('assistant', r.displayText);
    unawaited(memory.addChat('assistant', r.displayText));
    if (proactive) {
      final d = r.displayText.trim();
      companion.novelty.use('remark', d.length > 120 ? d.substring(0, 120) : d);
    }
    notifyListeners();

    hooks.actions?.add(
      proactive ? 'initiative' : 'brain',
      'reply',
      '${r.emotion.name} ${r.actions.map((a) => a.type).join(',')}',
    );
    // Execute proposed actions and record their REAL results.
    final results = <ActionResult>[];
    for (final a in r.actions) {
      if (a.type == 'translate') {
        m.translation = (
          source: '${a.args['source_text'] ?? ''}',
          target: '${a.args['target_language'] ?? ''}',
          translation: '${a.args['translation'] ?? ''}',
        );
        continue;
      }
      if (a.type == 'image.show') {
        results.add(await _showImages(m, a.args['query']));
        continue;
      }
      if (a.type == 'face.play') {
        // Just a face animation: the AI says its own words.
        final act = FaceActInfo.fromWire(a.args['animation']);
        if (act != null) {
          companion.play(act);
          companion.temper.played(act);
        }
        continue;
      }
      if (proactive) continue; // a proactive line never changes anything
      final cmd = actionToCommand(a);
      if (cmd != null) results.add(await execute(cmd));
    }
    m.results = results;
    notifyListeners();
    final quietForMusic = results.any(
      (x) => x.ok && x.message.startsWith('Playing'),
    );
    if (!quietForMusic) {
      await voice.speak(r.ttsText, language: r.language);
    } else {
      voice.setThinking(false);
    }
    unawaited(_maybeSummarize());
    return true;
  }

  Future<void> _maybeSummarize() async {
    if (!context.needsSummary) return;
    try {
      final s = await backend.summarize(context.summary, [
        for (final t in context.pendingForSummary) t.toJson(),
      ]);
      context.applySummary(s);
    } catch (e) {
      log.add('summary', '$e');
      context.dropPending();
    }
  }

  /// Maps a typed brain action to a local command (null = unsupported).
  static Command? actionToCommand(BrainAction a) {
    switch (a.type) {
      case 'music.play':
        final src = switch (a.args['source']) {
          'spotify' => MusicSource.spotify,
          'youtube' || 'youtube_music' => MusicSource.youtube,
          'local' => MusicSource.local,
          _ => MusicSource.any,
        };
        final q = a.args['query'];
        return Command(
          CommandType.musicPlay,
          query: q is String && q.trim().isNotEmpty ? q.trim() : null,
          source: src,
        );
      case 'music.pause':
        return const Command(CommandType.musicPause);
      case 'music.resume':
        return const Command(CommandType.musicResume);
      case 'music.stop':
        return const Command(CommandType.musicStop);
      case 'music.next':
        return const Command(CommandType.musicNext);
      case 'music.previous':
        return const Command(CommandType.musicPrevious);
      case 'set_volume':
        final level = a.args['level'];
        final delta = a.args['delta'];
        if (level is num) {
          return Command(
            CommandType.volumeSet,
            value: (level * 100).round().clamp(0, 100),
          );
        }
        if (delta is num) {
          return Command(
            delta >= 0 ? CommandType.volumeUp : CommandType.volumeDown,
          );
        }
        return null;
      case 'set_reply_language':
        final l = a.args['language'];
        return l is String
            ? Command(CommandType.setReplyLanguage, language: l)
            : null;
    }
    return null;
  }

  /// Executes a command and returns what REALLY happened.
  Future<ActionResult> execute(Command c) async {
    try {
      switch (c.type) {
        case CommandType.musicPlay:
          switch (c.source) {
            case MusicSource.spotify:
              return await music.links.openSpotify(c.query);
            case MusicSource.youtubeMusic || MusicSource.youtube:
              // Played inside the app; the user asked not to leave it.
              final q = c.query;
              if (q == null) return await music.playQuery(null);
              return await music.playYoutube(q);
            case MusicSource.local || MusicSource.any:
              return await music.playQuery(c.query);
          }
        case CommandType.musicPause:
          return await music.pause();
        case CommandType.musicResume:
          return await music.resume();
        case CommandType.musicStop:
          return await music.stop();
        case CommandType.musicNext:
          return await music.next();
        case CommandType.musicPrevious:
          return await music.previous();
        case CommandType.volumeUp:
          return await music.volumeStep(1);
        case CommandType.volumeDown:
          return await music.volumeStep(-1);
        case CommandType.volumeSet:
          return await music.setVolume((c.value ?? 50) / 100);
        case CommandType.stopGeneric:
          if (_wasSpeaking) return const ActionResult.ok('Stopped talking');
          if (music.playing) return await music.stop();
          return const ActionResult.fail('nothing_to_stop');
        case CommandType.stopSpeaking:
          await voice.interrupt();
          return const ActionResult.ok('Stopped talking');
        case CommandType.listen:
          final ok = await (hooks.requestListen?.call() ?? Future.value(false));
          return ok
              ? const ActionResult.ok('Listening')
              : const ActionResult.fail('mic_unavailable');
        case CommandType.stopListening:
          await voice.stopListening();
          return const ActionResult.ok('Stopped listening');
        case CommandType.setReplyLanguage:
          final l = c.language ?? 'darija';
          hooks.updateSettings((s) => s.copyWith(replyLanguage: l));
          return const ActionResult.ok('Language changed');
        case CommandType.setDarijaScript:
          hooks.updateSettings(
            (s) => s.copyWith(
              darijaScript: c.language ?? 'arabic',
              replyLanguage: 'darija',
            ),
          );
          return const ActionResult.ok('Script changed');
        case CommandType.openSettings:
          hooks.openSettings?.call();
          return const ActionResult.ok('Opened settings');
        case CommandType.openMusic:
          hooks.openMusic?.call();
          return const ActionResult.ok('Opened music');
        case CommandType.openCamera:
          if (hooks.openCamera == null) {
            return const ActionResult.fail('camera unavailable');
          }
          hooks.openCamera!.call();
          return const ActionResult.ok('Opened camera');
        case CommandType.faceAct:
          final a = FaceActInfo.fromWire(c.query);
          if (a == null) return const ActionResult.fail('unknown animation');
          companion.play(a);
          companion.temper.played(a);
          return ActionResult.ok('Face:${a.wire}');
      }
    } catch (e) {
      log.add('action', '${c.type.name}: $e');
      return ActionResult.fail('error: $e');
    }
  }

  /// "Wqef" while Sahbi talks: handled here before the parser so speech stops instantly.
  Future<void> interruptSpeech() => voice.interrupt();

  void clear() {
    messages.clear();
    context.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposedChat = true;
    timers.dispose();
    _brainGen++;
    unawaited(_brainSub?.cancel());
    final d = _brainDone;
    if (d != null && !d.isCompleted) d.complete();
    super.dispose();
  }
}

/// What the chat needs from the memory features (roadmap step 5).
/// Step 6 skills answered on the phone (see TogetherSkills).
class TogetherHooks {
  const TogetherHooks({required this.handle, this.onUserText, this.appState});

  /// A local answer for this text, or null (then the normal pipeline runs).
  final TogetherReply? Function(String text) handle;

  /// The user said something (stops a chat between two MIMOs).
  final void Function()? onUserText;

  /// Told to the AI first (e.g. "the voice is another robot").
  final String? Function()? appState;
}

class MemoryHooks {
  const MemoryHooks({
    required this.dream,
    required this.diary,
    required this.whoAmI,
    required this.rememberFace,
    this.appState,
    this.onUserText,
  });

  /// "chno 7lamti?"
  final Line Function() dream;

  /// "chno drna lyoum?"
  final Line Function() diary;

  /// "chkoun ana?"
  final Future<Line> Function() whoAmI;

  /// "3a9el 3lia, ana Ayoub" (name / relation may be null).
  final Future<Line> Function(String? name, String? relation) rememberFace;

  /// Short note for the AI (who is here, today, last dream).
  final String? Function()? appState;

  /// The user said something (the diary counts it, no words kept).
  final void Function()? onUserText;
}
