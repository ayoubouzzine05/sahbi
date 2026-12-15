import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/providers.dart';
import '../focus/focus_session.dart';
import '../timers/timer_service.dart';
import '../../core/robot_body.dart' show TouchKind;
import '../../core/theme.dart';
import '../../core/ui_helpers.dart';
import '../../l10n/app_localizations.dart';
import '../chat/chat_models.dart';
import '../face/face_act.dart';
import '../face/robot_face.dart';
import '../vision/robot_eyes.dart';
import '../personality/hum_kind.dart';
import '../personality/personality_responses.dart';
import '../personality/temper.dart';
import '../personality/temper_lines.dart';
import '../personality/voice_state.dart';
import '../voice/mic_flow.dart';
import '../voice/mic_permission.dart';
import '../voice/wake_model_manager.dart';
import '../games/game_session.dart';
import '../chat/photo_strip.dart';
import 'talk_controls.dart';

/// Dashboard: the whole screen is the robot's face (eyes, brows, mouth).
/// Controls fade out after a few seconds and come back on any touch; they
/// stay tappable while faded, so nothing is ever hidden behind a gesture.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  static const fadeAfter = Duration(seconds: 6);

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _controlsVisible = true;
  Timer? _fade;
  bool _wakelock = false;

  /// Camera permission for the robot's eyes (null = unknown / unavailable).
  bool? _camGranted;
  bool _eyesWanted = false;
  // Read in initState (not lazily): it is used in dispose().
  late final RobotEyes _eyes;

  @override
  void initState() {
    super.initState();
    _eyes = ref.read(robotEyesProvider);
    _poke();
    unawaited(_checkCamera());
  }

  @override
  void dispose() {
    _fade?.cancel();
    _setWakelock(false);
    _eyes.setFaceWants(false);
    super.dispose();
  }

  Future<void> _checkCamera() async {
    PermissionStatus st;
    try {
      st = await Permission.camera.status;
    } catch (_) {
      return; // no permission plugin (tests): eyes stay closed
    }
    if (!mounted) return;
    setState(() => _camGranted = st.isGranted);
    final s = ref.read(settingsProvider);
    if (!st.isGranted && s.robotEyes && !s.robotEyesAsked) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (mounted) await _askEyes();
        if (mounted) await _offerWakeModel();
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_offerWakeModel());
      });
    }
  }

  /// Once: offers the 42 MB offline "MIMO" model (needed to hear its name
  /// while minimised). Progress and retry live in Settings.
  Future<void> _offerWakeModel() async {
    final prefs = ref.read(sharedPrefsProvider);
    if (prefs.getBool('wake_model_offered') ?? false) return;
    final s = ref.read(settingsProvider);
    final models = ref.read(wakeModelProvider);
    await models.check();
    if (!mounted ||
        !s.micEnabled ||
        !s.wakeByName ||
        models.status != WakeModelStatus.missing) {
      return;
    }
    await prefs.setBool('wake_model_offered', true);
    if (!mounted) return;
    final l = L10n.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.wakeModelTitle),
        content: Text(l.wakeModelMissing),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.micNotNow),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.wakeModelDownload),
          ),
        ],
      ),
    );
    if (ok == true) unawaited(models.download());
  }

  /// First time: explains the robot's eyes, then asks for the camera.
  Future<void> _askEyes() async {
    final l = L10n.of(context);
    final notifier = ref.read(settingsProvider.notifier);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.eyesRationaleTitle),
        content: Text(l.eyesRationaleBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.micNotNow),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.micAllow),
          ),
        ],
      ),
    );
    notifier.update((x) => x.copyWith(robotEyesAsked: true));
    if (ok != true) {
      notifier.update((x) => x.copyWith(robotEyes: false));
      return;
    }
    await _requestCamera();
  }

  Future<bool> _requestCamera() async {
    final l = L10n.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final notifier = ref.read(settingsProvider.notifier);
    PermissionStatus st;
    try {
      st = await Permission.camera.request();
    } catch (_) {
      return false;
    }
    if (!mounted) return false;
    setState(() => _camGranted = st.isGranted);
    if (!st.isGranted) {
      notifier.update((x) => x.copyWith(robotEyes: false));
      messenger?.showSnackBar(
        SnackBar(
          content: Text(l.eyesDenied),
          action: st.isPermanentlyDenied
              ? SnackBarAction(
                  label: l.tabSettings,
                  onPressed: () => unawaited(openAppSettings()),
                )
              : null,
        ),
      );
      return false;
    }
    return true;
  }

  /// The eye button: close / open the robot's eyes.
  Future<void> _toggleEyes() async {
    final notifier = ref.read(settingsProvider.notifier);
    if (ref.read(settingsProvider).calmMode) {
      // Calm mode keeps the eyes closed: offer to end it.
      final l = L10n.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l.calmModeEyesHint),
          action: SnackBarAction(
            label: l.calmModeTurnOff,
            onPressed: () =>
                notifier.update((x) => x.copyWith(calmMode: false)),
          ),
        ),
      );
      return;
    }
    if (ref.read(settingsProvider).robotEyes && _camGranted == true) {
      notifier.update((x) => x.copyWith(robotEyes: false));
      return;
    }
    if (_camGranted != true && !await _requestCamera()) return;
    notifier.update((x) => x.copyWith(robotEyes: true, robotEyesAsked: true));
  }

  /// The microphone button: off = nothing listens at all (no wake word,
  /// no conversation); on = asks for the permission first if needed.
  Future<void> _toggleMic() async {
    final notifier = ref.read(settingsProvider.notifier);
    if (ref.read(settingsProvider).micEnabled) {
      notifier.update((x) => x.copyWith(micEnabled: false));
      return;
    }
    final perm = ref.read(micPermissionProvider);
    var st = await perm.status();
    if (!mounted) return;
    if (st != MicStatus.granted) {
      if (st == MicStatus.permanentlyDenied || st == MicStatus.restricted) {
        final l = L10n.of(context);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(l.micPermanentlyDenied),
            action: SnackBarAction(
              label: l.openAppSettings,
              onPressed: () => unawaited(perm.openSettings()),
            ),
          ),
        );
        return;
      }
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => const MicRationaleDialog(),
      );
      if (ok != true) return;
      st = await perm.request();
      if (st != MicStatus.granted) return;
    }
    notifier.update((x) => x.copyWith(micEnabled: true));
  }

  void _setWakelock(bool on) {
    if (on == _wakelock) return;
    _wakelock = on;
    unawaited(
      (on ? WakelockPlus.enable() : WakelockPlus.disable()).catchError((_) {}),
    );
  }

  /// "Play with MIMO": riddle, quiz or the reaction game (offline).
  Future<void> _openGames() async {
    final l = L10n.of(context);
    final kind = await showModalBottomSheet<GameKind>(
      context: context,
      backgroundColor: SahbiColors.surface,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                l.gamesTitle,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(l.gamesHint),
            ),
            for (final (k, icon, label) in [
              (GameKind.riddle, Icons.psychology_alt_outlined, l.gameRiddle),
              (GameKind.trivia, Icons.quiz_outlined, l.gameTrivia),
              (GameKind.reaction, Icons.bolt_outlined, l.gameReaction),
            ])
              ListTile(
                key: Key('game_${k.name}'),
                leading: Icon(icon, color: SahbiColors.turquoise),
                title: Text(label),
                onTap: () => Navigator.pop(ctx, k),
              ),
          ],
        ),
      ),
    );
    if (kind == null || !mounted) return;
    final games = ref.read(gameProvider);
    final chat = ref.read(chatControllerProvider);
    final line = games.start(kind);
    await chat.sayLocal(line);
    final s = ref.read(settingsProvider);
    if (games.awaitingAnswer && s.micEnabled && s.wakeByName && mounted) {
      // Listen for the answer right away (no need to call the name).
      ref.read(conversationProvider).start(listenNow: true);
    }
  }

  /// Show the controls again and restart the fade timer.
  void _poke() {
    _fade?.cancel();
    if (!_controlsVisible && mounted) setState(() => _controlsVisible = true);
    _fade = Timer(HomeScreen.fadeAfter, () {
      if (mounted) setState(() => _controlsVisible = false);
    });
  }

  /// Says a short temper line right away (offline), or hums it in Calm
  /// mode / at night.
  void _react(Line line, HumKind hum) {
    final voice = ref.read(voiceControllerProvider);
    final chat = ref.read(chatControllerProvider);
    final sense = ref.read(sensePlayProvider);
    final settings = ref.read(settingsProvider);
    final quiet = ref.read(companionProvider).behavior.scheduler.quietNow();
    if (sense.muted) return;
    if (settings.calmMode || quiet) {
      unawaited(voice.interrupt());
      sense.hmm(hum);
      return;
    }
    unawaited(() async {
      await voice.interrupt();
      await chat.sayLocal(line, robotInitiated: true, showEmotion: false);
    }());
  }

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    final voice = ref.watch(voiceControllerProvider);
    final companion = ref.watch(companionProvider);
    final music = ref.watch(musicControllerProvider);
    final chat = ref.watch(chatControllerProvider);
    final net = ref.watch(connectivityProvider).value;
    final settings = ref.watch(settingsProvider);
    final wake = ref.watch(wakeNameProvider);
    final mimo = ref.watch(mimoWakeProvider);
    final hearing = wake.active || mimo.active;
    final convo = ref.watch(conversationProvider);
    final games = ref.watch(gameProvider);
    final backend = ref.read(backendClientProvider);
    final name = settings.displayRobotName(l.appTitle);

    // Keep the face on screen while this tab is visible (setting).
    final visible = TickerMode.valuesOf(context).enabled;
    _setWakelock(settings.keepScreenOn && visible);

    final listening = voice.state == VoiceState.listening;

    // The robot's eyes (front camera) are open while its face is on screen.
    final eyesOn = settings.eyesAutoOn && _camGranted == true;
    final eyesWanted =
        eyesOn && visible && !companion.idle.asleep && !wake.externallyBlocked;
    if (eyesWanted != _eyesWanted) {
      _eyesWanted = eyesWanted;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _eyes.setFaceWants(eyesWanted),
      );
    }

    final face = RobotFace(
      fullScreen: true,
      inputs: FaceInputs(
        emotion: companion.emotion,
        intensity: companion.intensity,
        speaking: voice.state == VoiceState.speaking,
        listening: listening,
        listenLevel: voice.level,
        music: music.playing,
        lookAt: companion.lookAt,
        eyes: companion.eyes,
        tint: games.reaction == ReactionPhase.now ? SahbiColors.green : null,
        dizzy: companion.dizzy,
        act: companion.act,
        actSeq: companion.actSeq,
      ),
      wordPulse: voice.wordPulse,
      semanticLabel: '$name — ${companion.emotion.name}',
      onPalm: () => ref.read(sensePlayProvider).onPalm(),
      onPet: () {
        _poke();
        ref.read(phoneBodyProvider).emitTouch(TouchKind.stroke);
        switch (companion.pet()) {
          case 'madeUp':
            _react(TemperLines.pick(TemperLines.madeUp), HumKind.happy);
          case 'stillSulking':
            _react(TemperLines.pick(TemperLines.stillSulking), HumKind.sad);
          default:
            // Stroked while happy: a little purr-like hum.
            ref.read(sensePlayProvider).hmm(HumKind.happy);
        }
      },
      onTap: () {
        _poke();
        ref.read(phoneBodyProvider).emitTouch(TouchKind.tap);
        if (games.reactionActive) {
          // Reaction game: the tap is the answer, not a poke.
          games.tap();
          return;
        }
        if (companion.idle.asleep) {
          // Woken up by a finger: grumpy.
          companion.play(FaceAct.squish);
          companion.interact(touch: true);
        } else {
          // A poke squashes the eyes; poking again and again annoys him,
          // too much and he sulks (turns away).
          switch (companion.poke()) {
            case PokeReaction.annoyed:
              _react(TemperLines.pick(TemperLines.annoyed), HumKind.grumble);
            case PokeReaction.sulk:
              _react(TemperLines.pick(TemperLines.sulkStart), HumKind.grumble);
            case PokeReaction.squish:
            case PokeReaction.ignore:
              break;
          }
        }
        // Rapid taps are pokes, not "tap to talk".
        final poking = companion.temper.poking;
        if (poking && listening) {
          unawaited(ref.read(voiceControllerProvider).cancelListening());
        }
        if (settings.tapFaceToTalk && !listening && !poking) {
          startListeningFlow(
            context,
            ref,
            onTypedFallback: () => context.go('/chat'),
          );
        }
      },
    );

    final lastSahbi = chat.messages.reversed
        .where((m) => m.role == ChatRole.sahbi && m.text.isNotEmpty)
        .firstOrNull;

    // Caption: what the user is saying, or the robot's last reply while it
    // talks / thinks. Otherwise the face is alone.
    final String? caption = switch (voice.state) {
      VoiceState.listening =>
        voice.partial.isEmpty ? l.listeningHint : voice.partial,
      VoiceState.thinking => l.stateThinking,
      VoiceState.speaking => lastSahbi?.text,
      VoiceState.error => l.stateError,
      VoiceState.idle when games.reaction != ReactionPhase.off => switch (games
          .reaction) {
        ReactionPhase.waiting => l.reactionWait,
        ReactionPhase.now => l.reactionNow,
        ReactionPhase.early => l.reactionEarly,
        ReactionPhase.done =>
          games.reactionMs == null ? null : l.reactionResult(games.reactionMs!),
        ReactionPhase.off => null,
      },
      VoiceState.idle =>
        convo.active
            ? l.conversationOn
            : _controlsVisible && hearing
            ? l.wakeListening(name)
            : null,
    };

    final top = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: SahbiColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (!net.online)
            Icon(
              Icons.cloud_off_outlined,
              size: 18,
              color: SahbiColors.amber,
              semanticLabel: l.offline,
            ),
          if (hearing)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 8),
              child: Icon(
                Icons.hearing_rounded,
                size: 18,
                color: SahbiColors.green,
                semanticLabel: l.wakeListening(name),
              ),
            ),
          const Spacer(),
          if (convo.active)
            TextButton.icon(
              key: const Key('end_conversation'),
              onPressed: convo.end,
              icon: const Icon(Icons.forum_outlined, size: 18),
              label: Text(l.conversationEnd),
            ),
          IconButton(
            key: const Key('games_button'),
            tooltip: l.gamesTitle,
            visualDensity: VisualDensity.compact,
            onPressed: () {
              _poke();
              unawaited(_openGames());
            },
            icon: const Icon(
              Icons.sports_esports_outlined,
              size: 20,
              color: SahbiColors.textSecondary,
            ),
          ),
          // Hardware toggles: the user decides at any time what MIMO may
          // hear and see.
          IconButton(
            key: const Key('mic_toggle'),
            tooltip: settings.micEnabled ? l.micOnTip : l.micOffTip,
            visualDensity: VisualDensity.compact,
            onPressed: () {
              _poke();
              unawaited(_toggleMic());
            },
            icon: Icon(
              settings.micEnabled
                  ? Icons.mic_none_rounded
                  : Icons.mic_off_rounded,
              size: 20,
              color: settings.micEnabled
                  ? SahbiColors.green
                  : SahbiColors.textSecondary,
            ),
          ),
          IconButton(
            key: const Key('camera_toggle'),
            tooltip: eyesOn ? l.cameraOnTip : l.cameraOffTip,
            visualDensity: VisualDensity.compact,
            onPressed: () {
              _poke();
              unawaited(_toggleEyes());
            },
            icon: Icon(
              eyesOn ? Icons.videocam_outlined : Icons.videocam_off_outlined,
              size: 20,
              color: eyesOn ? SahbiColors.green : SahbiColors.textSecondary,
            ),
          ),
          MicIndicator(on: voice.micOpen),
        ],
      ),
    );

    // The face screen stays clean: only "no internet" is shown here; backend
    // problems are explained by the robot when it cannot answer.
    final banner = ConnectivityBanner(
      onlyOffline: true,
      net: net,
      hasBackendUrl: backend.hasBaseUrl,
      sendToAi: settings.sendToAi,
      offlineMode: settings.offlineMode,
    );

    Widget navButton(IconData icon, String tip, VoidCallback onTap) =>
        IconButton.filledTonal(
          tooltip: tip,
          iconSize: 24,
          onPressed: () {
            _poke();
            onTap();
          },
          icon: Icon(icon),
        );

    final bottomBar = Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          navButton(
            Icons.photo_camera_outlined,
            l.openCamera,
            () => context.push('/live'),
          ),
          Expanded(
            child: TalkControls(
              onKeyboard: () => context.go('/chat'),
              compact: true,
            ),
          ),
          navButton(
            Icons.music_note_outlined,
            l.tabMusic,
            () => context.go('/music'),
          ),
          navButton(
            Icons.tune_outlined,
            l.tabSettings,
            () => context.go('/settings'),
          ),
        ],
      ),
    );

    final controlsOpacity = _controlsVisible || listening ? 1.0 : 0.22;

    return Scaffold(
      backgroundColor: SahbiColors.visor,
      body: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _poke(),
        child: Stack(
          fit: StackFit.expand,
          children: [
            face,
            // Asleep after 10 minutes without an answer: dimmed face, still
            // listening for the name (taps go through to wake it too).
            if (companion.idle.asleep)
              IgnorePointer(
                child: Container(
                  key: const Key('sleep_dim'),
                  color: Colors.black.withValues(alpha: 0.6),
                  alignment: Alignment.bottomCenter,
                  padding: const EdgeInsets.only(bottom: 120),
                  child: Text(
                    settings.wakeByName
                        ? l.sleepingHint(name)
                        : l.sleepingHintTap,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      color: SahbiColors.textSecondary,
                    ),
                  ),
                ),
              ),
            SafeArea(
              child: Column(
                children: [
                  AnimatedOpacity(
                    opacity: controlsOpacity,
                    duration: const Duration(milliseconds: 400),
                    child: top,
                  ),
                  banner,
                  const _TogetherChips(),
                  if (chat.shownImages.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: PhotoOverlayCard(
                        images: chat.shownImages,
                        query: chat.shownImagesQuery ?? '',
                        onClose: chat.clearShownImages,
                      ),
                    ),
                  const Spacer(),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: caption == null
                        ? const SizedBox(height: 0, key: ValueKey('none'))
                        : Padding(
                            key: ValueKey(caption),
                            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                            child: GestureDetector(
                              onTap: () => context.go('/chat'),
                              child: Text(
                                caption,
                                textAlign: TextAlign.center,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 17,
                                  height: 1.4,
                                  color: listening
                                      ? SahbiColors.green
                                      : SahbiColors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                  ),
                  AnimatedOpacity(
                    opacity: controlsOpacity,
                    duration: const Duration(milliseconds: 400),
                    child: bottomBar,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Step 6: the focus countdown and "a MIMO friend is here" on the face.
class _TogetherChips extends ConsumerWidget {
  const _TogetherChips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = L10n.of(context);
    final focus = ref.watch(focusSessionProvider);
    final friendsOn = ref.watch(
      settingsProvider.select((s) => s.friendsEnabled),
    );
    final link = friendsOn ? ref.watch(friendLinkProvider) : null;
    final friends = link?.friends ?? const [];
    final meet = friendsOn ? ref.watch(robotMeetProvider) : null;
    final meeting = meet?.active ?? false;
    final timers = ref.read(chatControllerProvider).timers;
    String two(int n) => n.toString().padLeft(2, '0');
    final left = focus.left;
    final work = focus.phase == FocusPhase.work;
    final color = work ? SahbiColors.coral : SahbiColors.green;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        alignment: WrapAlignment.center,
        children: [
          _TimerChips(timers: timers),
          if (meeting)
            Container(
              key: const Key('meet_chip'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: SahbiColors.turquoise.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.record_voice_over_rounded,
                    size: 16,
                    color: SahbiColors.turquoise,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    l.meetChip,
                    style: const TextStyle(
                      fontSize: 13,
                      color: SahbiColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          if (focus.active)
            GestureDetector(
              key: const Key('focus_chip'),
              onLongPress: () => ref.read(focusSessionProvider).stop(),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: color.withValues(alpha: 0.5)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        value: focus.progress.clamp(0.0, 1.0),
                        strokeWidth: 2.5,
                        color: color,
                        backgroundColor: color.withValues(alpha: 0.2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${work ? l.focusChipWork : l.focusChipBreak} '
                      '${focus.round}/${focus.rounds} · '
                      '${two(left.inMinutes)}:${two(left.inSeconds % 60)}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: SahbiColors.textPrimary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (friends.isNotEmpty)
            Container(
              key: const Key('friend_chip'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: SahbiColors.green.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    link!.talking
                        ? Icons.record_voice_over_rounded
                        : Icons.smart_toy_outlined,
                    size: 16,
                    color: SahbiColors.green,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    l.friendChip(friends.first.name),
                    style: const TextStyle(
                      fontSize: 13,
                      color: SahbiColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Kitchen timers counting down on the face ("⏱ 04:59"). Tap = cancel.
class _TimerChips extends StatefulWidget {
  const _TimerChips({required this.timers});
  final TimerService timers;

  @override
  State<_TimerChips> createState() => _TimerChipsState();
}

class _TimerChipsState extends State<_TimerChips> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    widget.timers.addListener(_changed);
    _changed();
  }

  @override
  void didUpdateWidget(covariant _TimerChips old) {
    super.didUpdateWidget(old);
    if (old.timers != widget.timers) {
      old.timers.removeListener(_changed);
      widget.timers.addListener(_changed);
      _changed();
    }
  }

  void _changed() {
    final any = widget.timers.timers.isNotEmpty;
    if (any && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!any) {
      _tick?.cancel();
      _tick = null;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.timers.removeListener(_changed);
    _tick?.cancel();
    super.dispose();
  }

  static String _fmt(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.timers.timers;
    if (list.isEmpty) return const SizedBox.shrink();
    final now = DateTime.now();
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final t in list)
          GestureDetector(
            key: ValueKey('timer_chip_${t.id}'),
            onTap: () => widget.timers.cancel(t.id),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: SahbiColors.amber.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: SahbiColors.amber.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      value: t.duration.inMilliseconds == 0
                          ? 0
                          : (1 -
                                    t.endsAt.difference(now).inMilliseconds /
                                        t.duration.inMilliseconds)
                                .clamp(0.0, 1.0),
                      strokeWidth: 2.5,
                      color: SahbiColors.amber,
                      backgroundColor: SahbiColors.amber.withValues(alpha: 0.2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '⏱ ${_fmt(t.endsAt.difference(now).isNegative ? Duration.zero : t.endsAt.difference(now))}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: SahbiColors.textPrimary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: SahbiColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
