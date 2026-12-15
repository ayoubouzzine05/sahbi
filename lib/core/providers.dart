import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:camera/camera.dart' show ResolutionPreset;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:material_ui/material_ui.dart'
    show AppLifecycleListener, AppLifecycleState, Locale, WidgetsBinding;
import 'package:permission_handler/permission_handler.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/chat/chat_controller.dart';
import '../features/memory/memory_store.dart';
import '../features/diary/diary_book.dart';
import '../features/face/face_act.dart';
import '../features/diary/dreams.dart';
import '../features/family/face_engine.dart';
import '../features/family/face_engine_mlkit.dart';
import '../features/family/family_lines.dart';
import '../features/family/family_store.dart';
import '../features/family/family_watch.dart';
import 'encrypted_box.dart';
import '../features/morocco/football_watch.dart';
import '../features/morocco/morocco_day.dart';
import '../features/morocco/morocco_watch.dart';
import '../features/music/music_controller.dart';
import '../features/music/youtube_controller.dart';
import '../features/music/music_models.dart';
import '../features/behavior/behavior_models.dart';
import '../features/body/body_hub.dart';
import '../features/body/body_sync.dart';
import '../features/body/phone_body.dart';
import '../features/behavior/initiative_scheduler.dart';
import '../features/behavior/life_engine.dart';
import '../features/behavior/novelty.dart';
import '../features/behavior/mimo_behavior_engine.dart';
import '../features/games/game_session.dart';
import '../features/personality/companion_controller.dart';
import '../features/personality/companion_lines.dart';
import '../features/personality/idle_behavior.dart';
import '../features/personality/shake.dart';
import '../features/personality/pose.dart';
import '../features/personality/personality_responses.dart';
import '../features/personality/sense_play.dart';
import '../features/voice/hum.dart';
import '../features/personality/voice_state.dart';
import '../features/robot_link/robot_link_controller.dart';
import '../features/personality/emotion.dart';
import '../features/settings/app_settings.dart';
import '../features/focus/focus_lines.dart';
import '../features/focus/focus_session.dart';
import '../features/friends/friend_link.dart';
import '../features/friends/friend_transport.dart';
import '../features/friends/robot_meet.dart';
import '../features/together/together_skills.dart';
import '../features/vision/robot_eyes.dart';
import '../features/vision/vision_controller.dart';
import '../features/voice/mimo_wake.dart';
import '../features/voice/wake_model_manager.dart';
import '../features/voice/wake_word_engine.dart';
import '../l10n/app_localizations.dart';
import '../features/voice/cloud_stt.dart';
import '../features/voice/cloud_tts.dart';
import '../features/voice/conversation_session.dart';
import '../features/voice/device_stt.dart';
import '../features/voice/device_tts.dart';
import '../features/voice/live_voice_tts.dart';
import '../features/voice/mic_permission.dart';
import '../features/voice/voice_controller.dart';
import '../features/voice/voice_types.dart';
import '../features/voice/wake_name.dart';
import 'action_log.dart';
import 'backend_client.dart';
import 'connectivity.dart';
import 'error_log.dart';
import 'hardware_guard.dart';
import 'latency_tracer.dart';
import 'platform_bridge.dart';
import 'robot_body.dart';

/// Must be overridden in main() / tests.
final sharedPrefsProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('override sharedPrefsProvider'),
);
final musicEngineProvider = Provider<MusicEngine>(
  (ref) => throw UnimplementedError('override musicEngineProvider'),
);

final keyValueStoreProvider = Provider<KeyValueStore>(
  (ref) => SecureKeyValueStore(),
);
final blobStorageProvider = Provider<BlobStorage>((ref) => FileBlobStorage());
final platformBridgeProvider = Provider<PlatformBridge>(
  (ref) => const PlatformBridge(),
);
final micPermissionProvider = Provider<MicPermission>(
  (ref) => const PluginMicPermission(),
);

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    final prefs = ref.read(sharedPrefsProvider);
    final s = AppSettings.decode(prefs.getString('settings_v1'));
    if (s.mimoMigrated) return s;
    // SAHBI → MIMO (once): the old default name becomes MIMO; a name the
    // user chose (and all memory / settings) is kept.
    final m = migrateToMimo(s);
    prefs.setString('settings_v1', m.encode());
    return m;
  }

  void update(AppSettings Function(AppSettings) f) {
    state = f(state);
    ref.read(sharedPrefsProvider).setString('settings_v1', state.encode());
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);

final errorLogProvider = ChangeNotifierProvider<ErrorLog>((ref) => ErrorLog());

final backendClientProvider = Provider<BackendClient>((ref) {
  return BackendClient(
    baseUrl: () => ref.read(settingsProvider).backendUrl,
    store: ref.read(keyValueStoreProvider),
  );
});

final connectivityProvider = ChangeNotifierProvider<ConnectivityMonitor>((ref) {
  final m = ConnectivityMonitor(ref.read(backendClientProvider));
  m.start();
  return m;
});

final youtubeControllerProvider = ChangeNotifierProvider<YoutubeController>((
  ref,
) {
  final backend = ref.read(backendClientProvider);
  return YoutubeController(search: backend.youtubeSearch);
});

final musicControllerProvider = ChangeNotifierProvider<MusicController>((ref) {
  return MusicController(
    youtube: ref.read(youtubeControllerProvider),
    engine: ref.read(musicEngineProvider),
    bridge: ref.read(platformBridgeProvider),
    prefs: ref.read(sharedPrefsProvider),
  );
});

final memoryStoreProvider = ChangeNotifierProvider<MemoryStore>((ref) {
  final s = MemoryStore(
    keyStore: ref.read(keyValueStoreProvider),
    blob: ref.read(blobStorageProvider),
  );
  s.load();
  return s;
});

final deviceSttProvider = Provider<SttProvider>(
  (ref) =>
      DeviceStt(null, () => !ref.read(connectivityProvider).value.hasNetwork),
);
final cloudSttProvider = Provider<SttProvider>(
  (ref) => CloudStt(
    ref.read(backendClientProvider),
    isConfigured: () => ref.read(connectivityProvider).value.cloudSttConfigured,
  ),
);

/// SAHBI always speaks with ONE male Casablanca voice (Follow-up 9: never
/// female, never switching). The old gender setting is ignored on purpose.
const sahbiVoiceGender = 'male';

final deviceTtsProvider = Provider<TtsProvider>(
  (ref) => DeviceTts(
    voiceName: () => ref.read(settingsProvider).deviceVoiceName,
    gender: () => sahbiVoiceGender,
    rate: () => ref.read(settingsProvider).speechRate,
    pitch: () => ref.read(settingsProvider).pitch,
  ),
);

/// Backend `/v1/tts` (Gemini TTS, same prebuilt voice): fallback only.
final backendTtsProvider = Provider<TtsProvider>(
  (ref) => CloudTts(
    ref.read(backendClientProvider),
    isConfigured: () => ref.read(connectivityProvider).value.cloudTtsConfigured,
    voice: () => ref.read(settingsProvider).cloudVoice,
    gender: () => sahbiVoiceGender,
    rate: () => ref.read(settingsProvider).speechRate,
    pitch: () => ref.read(settingsProvider).pitch,
  ),
);

/// SAHBI's voice: the Gemini Live voice-actor session (light Casablanca
/// style the user picked), streamed. Unlimited daily use is NOT VERIFIED.
final liveVoiceTtsProvider = Provider<LiveVoiceTts>((ref) {
  final t = LiveVoiceTts(
    isConfigured: () => ref.read(connectivityProvider).value.liveConfigured,
    token: () {
      final s = ref.read(settingsProvider);
      return ref
          .read(backendClientProvider)
          .liveToken(
            gender: sahbiVoiceGender,
            replyLanguage: s.replyLanguage,
            mode: 'voice',
          );
    },
  );
  ref.onDispose(() => unawaited(t.close()));
  return t;
});

/// Live voice first; the backend TTS only for a sentence the live voice
/// could not start (then the live voice is retried after a minute).
final cloudTtsProvider = Provider<TtsProvider>(
  (ref) => FallbackTts(
    ref.read(liveVoiceTtsProvider),
    ref.read(backendTtsProvider),
    onPrimaryFailure: (m) => ref.read(errorLogProvider).add('tts.live', m),
  ),
);

final voiceControllerProvider = ChangeNotifierProvider<VoiceController>((ref) {
  final music = ref.read(musicControllerProvider);
  return VoiceController(
    deviceStt: ref.read(deviceSttProvider),
    cloudStt: ref.read(cloudSttProvider),
    deviceTts: ref.read(deviceTtsProvider),
    cloudTts: ref.read(cloudTtsProvider),
    settings: () => ref.read(settingsProvider),
    cloudSttReady: () =>
        ref.read(connectivityProvider).value.cloudSttConfigured,
    cloudTtsReady: () {
      final n = ref.read(connectivityProvider).value;
      return n.liveConfigured || n.cloudTtsConfigured;
    },
    log: ref.read(errorLogProvider),
    onDuckMusic: music.duck,
  )..tracer = ref.read(latencyTracerProvider);
});

/// Debug: where the time goes between the user's last word and MIMO's
/// first sound.
final ChangeNotifierProvider<LatencyTracer> latencyTracerProvider =
    ChangeNotifierProvider<LatencyTracer>((ref) => LatencyTracer());

/// The last 50 brain / command / body actions (Debug screen).
final ChangeNotifierProvider<ActionLog> actionLogProvider =
    ChangeNotifierProvider<ActionLog>((ref) => ActionLog());

/// The body the brain talks to: the phone, plus a robot over BLE / Wi-Fi
/// when one is connected. Motors only move when the owner allowed motion.
final ChangeNotifierProvider<BodyHub> bodyHubProvider =
    ChangeNotifierProvider<BodyHub>((ref) {
      bool allowed(AppSettings s) => s.motionEnabled && !s.calmMode;
      final hub = BodyHub(
        log: ref.read(actionLogProvider),
        motionAllowed: () => allowed(ref.read(settingsProvider)),
      );
      // Motion switched off (or Calm mode on): stop the wheels now.
      ref.listen<AppSettings>(settingsProvider, (prev, next) {
        if (prev != null && allowed(prev) && !allowed(next)) {
          unawaited(hub.stopMotion());
        }
      });
      return hub;
    });

/// The phone as MIMO's first body.
final Provider<PhoneBody> phoneBodyProvider = Provider<PhoneBody>((ref) {
  final voice = ref.read(voiceControllerProvider);
  final b = PhoneBody(
    companion: ref.read(companionProvider),
    speakText: (t, lang) => voice.speak(t, language: lang),
    imuSource: () =>
        accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
            .map((e) => ImuSample(e.x, e.y, e.z))
            .handleError((Object _) {}),
    readBattery: () async {
      final t = await readThermal();
      return BatterySense(
        level: t.level,
        charging: t.charging,
        temperatureC: t.batteryC,
      );
    },
  );
  ref.onDispose(b.close);
  return b;
});

/// Wires the bodies once at start: the phone joins the hub, the brain
/// drives the hub, emotions are mirrored to every body, the eyes' pictures
/// and the mic level become senses.
final Provider<void> bodyWiringProvider = Provider<void>((ref) {
  final hub = ref.read(bodyHubProvider);
  final phone = ref.read(phoneBodyProvider);
  final companion = ref.read(companionProvider);
  final voice = ref.read(voiceControllerProvider);
  final eyes = ref.read(robotEyesProvider);
  companion.body = hub;
  final sync = BodySync(companion: companion, hub: hub)..start();
  // Attaching notifies the hub's listeners: not allowed while this
  // provider is still building, so it happens right after.
  var live = true;
  scheduleMicrotask(() {
    if (live) hub.attach(phone);
  });
  void onVoice() {
    if (voice.micOpen) phone.emitMic(voice.level);
  }

  voice.addListener(onVoice);
  eyes.onJpeg = (jpeg, lens) => phone.emitFrame(jpeg, lens: lens.name);
  ref.onDispose(() {
    live = false;
    voice.removeListener(onVoice);
    eyes.onJpeg = null;
    sync.stop();
    companion.body = null;
    hub.detach(phone.id);
  });
});

final ChangeNotifierProvider<CompanionController> companionProvider =
    ChangeNotifierProvider<CompanionController>((ref) {
      SharedPreferences? prefs;
      try {
        prefs = ref.read(sharedPrefsProvider);
      } catch (_) {
        prefs = null; // tests without storage: nothing is saved
      }
      final life = LifeEngine()..restore(prefs?.getString('mimo_life'));
      final novelty = NoveltyBook()..restore(prefs?.getString('mimo_novelty'));
      var installed = DateTime.tryParse(
        prefs?.getString('mimo_installed_at') ?? '',
      );
      if (installed == null) {
        installed = DateTime.now();
        unawaited(
          prefs?.setString('mimo_installed_at', installed.toIso8601String()),
        );
      }
      final tricks = WeeklyTricks(installedAt: installed)
        ..announced = prefs?.getString('mimo_trick_announced');
      final c = CompanionController(
        life: life,
        novelty: novelty,
        tricks: tricks,
        behavior: MimoBehaviorEngine(
          scheduler: InitiativeScheduler(
            isQuiet: (h) => ref.read(settingsProvider).isQuietHour(h),
          ),
        ),
        // The user is busy with the robot (or music). The robot's own talking
        // (a joke while the user is quiet) and the short listen after it are
        // not: otherwise it would never notice it is being ignored.
        busy: () {
          final v = ref.read(voiceControllerProvider);
          final robotTalking = ref.read(chatControllerProvider).robotTalking;
          final robotListening = ref.read(conversationProvider).robotInitiated;
          return (v.state == VoiceState.listening && !robotListening) ||
              (v.state == VoiceState.speaking && !robotTalking) ||
              ref.read(musicControllerProvider).playing;
        },
      );
      c.idle.enabled = ref.read(settingsProvider).idleEnabled;
      c.idle.chatterEnabled = ref.read(settingsProvider).talksOnItsOwn;
      c.calm = ref.read(settingsProvider).calmMode;
      ref.listen<AppSettings>(settingsProvider, (_, s) {
        c.idle.enabled = s.idleEnabled;
        c.idle.chatterEnabled = s.talksOnItsOwn;
        c.calm = s.calmMode;
      });
      // Needs, recent picks and the announced trick survive restarts.
      void save() {
        final p = prefs;
        if (p == null) return;
        unawaited(p.setString('mimo_life', life.toJson()));
        unawaited(p.setString('mimo_novelty', novelty.toJson()));
        final a = tricks.announced;
        if (a != null) unawaited(p.setString('mimo_trick_announced', a));
      }

      final saver = Timer.periodic(const Duration(minutes: 1), (_) {
        try {
          if (ref.read(musicControllerProvider).playing) life.musicMinute();
        } catch (_) {}
        save();
      });
      ref.onDispose(() {
        saver.cancel();
        save();
      });
      c.start();
      return c;
    });

/// MIMO's hums (Calm mode, small nonverbal reactions), made on the phone.
final humProvider = Provider<HumPlayer>((ref) {
  final h = HumPlayer(
    enabled: () =>
        ref.read(settingsProvider).ttsMode != TtsMode.off &&
        !ref.read(focusSessionProvider).quiet,
    // MIMO's own voice (the same voice as speech), not synth beeps.
    speak: (text) async {
      final v = ref.read(voiceControllerProvider);
      if (v.state != VoiceState.idle) return false;
      return v.speak(text, language: 'darija');
    },
    busy: () {
      final v = ref.read(voiceControllerProvider).state;
      return v == VoiceState.listening || v == VoiceState.speaking;
    },
    volume: () => ref.read(settingsProvider).calmMode ? 0.6 : 1.0,
  );
  ref.onDispose(() {
    unawaited(h.dispose());
  });
  return h;
});

/// Sensor play + mute gesture + "say it or hum it" (roadmap step 3).
final ChangeNotifierProvider<SensePlay> sensePlayProvider =
    ChangeNotifierProvider<SensePlay>((ref) {
      final companion = ref.read(companionProvider);
      final chat = ref.read(chatControllerProvider);
      final voice = ref.read(voiceControllerProvider);
      final wake = ref.read(wakeNameProvider);
      final hum = ref.read(humProvider);
      var suspended = false;
      final sp = SensePlay(
        companion: companion,
        say: (line) async {
          await voice.interrupt();
          await chat.sayLocal(line, robotInitiated: true);
        },
        hum: (k) => unawaited(hum.play(k)),
        calm: () => ref.read(settingsProvider).calmMode,
        quiet: () => companion.behavior.scheduler.quietNow(),
        canTalk: () =>
            !ref.read(focusSessionProvider).quiet &&
            wake.foreground &&
            !wake.externallyBlocked &&
            voice.state == VoiceState.idle &&
            !chat.busy &&
            !ref.read(musicControllerProvider).playing,
        canTalkDirect: () =>
            wake.foreground &&
            !wake.suspendedByScreen &&
            !ref.read(musicControllerProvider).playing,
        applyMute: (on) {
          if (on) {
            unawaited(chat.stop());
            ref.read(conversationProvider).end();
            if (!suspended) {
              suspended = true;
              wake.suspend();
              ref.read(mimoWakeProvider).suspend();
            }
          } else if (suspended) {
            suspended = false;
            wake.resume();
            ref.read(mimoWakeProvider).resume();
          }
        },
        log: (a, d) => ref.read(actionLogProvider).add('sense', a, d),
      );
      companion.onHum = (k) => sp.hmm(k);
      // Phone sensors: picked up, tilted, face down / up.
      final pose = PoseWatcher(
        events: () => ref.read(bodyHubProvider).imu.map((e) => (e.x, e.y, e.z)),
        onEvent: (e) {
          // Face up must always work (it ends the mute); the rest follows
          // the "react to the phone" switch and not in the camera screen.
          final s = ref.read(settingsProvider);
          if (e != PoseEvent.faceUp &&
              (!s.shakeReaction || wake.suspendedByScreen && !sp.muted)) {
            return;
          }
          sp.onPose(e);
        },
      );
      final life = AppLifecycleListener(
        onStateChange: (st) => pose.setActive(st == AppLifecycleState.resumed),
      );
      final now = WidgetsBinding.instance.lifecycleState;
      pose.setActive(now == null || now == AppLifecycleState.resumed);
      // Camera covered → peekaboo.
      final eyes = ref.read(robotEyesProvider);
      eyes.onCovered = sp.onCovered;
      ref.onDispose(() {
        life.dispose();
        pose.stop();
        eyes.onCovered = null;
        companion.onHum = null;
        if (suspended) {
          wake.resume();
        }
      });
      return sp;
    });

final ChangeNotifierProvider<ChatController> chatControllerProvider =
    ChangeNotifierProvider<ChatController>((ref) {
      final chat = ChatController(
        backend: ref.read(backendClientProvider),
        settings: () => ref.read(settingsProvider),
        net: () => ref.read(connectivityProvider).value,
        voice: ref.read(voiceControllerProvider),
        music: ref.read(musicControllerProvider),
        memory: ref.read(memoryStoreProvider),
        companion: ref.read(companionProvider),
        log: ref.read(errorLogProvider),
        hooks: ChatHooks(
          updateSettings: (f) => ref.read(settingsProvider.notifier).update(f),
          wakeBackend: () => ref.read(connectivityProvider).wake(),
          currentView: () => ref.read(robotEyesProvider).latestFrame(),
          userSpoke: () => ref.read(robotEyesProvider).userSpoke(),
          lookAround: () => ref.read(robotEyesProvider).inspect(),
          game: (t) => ref.read(gameProvider).answer(t),
          startGame: (t) {
            final g = ref.read(gameProvider);
            return g.start(g.kindFor(t));
          },
          tracer: ref.read(latencyTracerProvider),
          actions: ref.read(actionLogProvider),
        ),
        memoryHooks: ref.read(memoryHooksProvider),
        together: ref.read(togetherHooksProvider),
        morocco: ref.read(moroccoDayProvider),
        moroccoExtra: () {
          final t = ref.read(settingsProvider).favoriteTeam;
          return t.isEmpty ? null : 'favourite team $t';
        },
      );
      ref.read(voiceControllerProvider).onFinalText = chat.send;
      return chat;
    });

/// The robot's eyes: the front camera on the face screen. Eyes follow
/// movement; when it is shown something new it may react out loud (the AI
/// decides, `/v1/vision/react`). Frames stay in memory.
final ChangeNotifierProvider<RobotEyes> robotEyesProvider =
    ChangeNotifierProvider<RobotEyes>((ref) {
      final recent = <String>[];
      bool busy() {
        final voice = ref.read(voiceControllerProvider);
        final c = ref.read(companionProvider);
        return voice.state != VoiceState.idle ||
            ref.read(musicControllerProvider).playing ||
            ref.read(chatControllerProvider).robotTalking ||
            c.acting ||
            c.dizzy ||
            c.idle.asleep;
      }

      final vision = ref.read(visionProvider);
      final eyes = RobotEyes(
        camera: VisionEyeCamera(
          vision,
          // Family faces need a bigger picture than eye-tracking.
          preset: () =>
              ref.read(settingsProvider).recognizeFamily &&
                  !ref.read(familyStoreProvider).isEmpty
              ? ResolutionPreset.medium
              : ResolutionPreset.low,
        ),
        busy: busy,
        onGaze: (g) => ref.read(companionProvider).glance(g),
        onReact: (jpeg) async {
          final s = ref.read(settingsProvider);
          final net = ref.read(connectivityProvider).value;
          if (!s.sendToAi || !net.hasNetwork) return;
          final c = ref.read(companionProvider);
          final r = await ref
              .read(backendClientProvider)
              .react(
                image: jpeg,
                replyLanguage: s.replyLanguage,
                darijaScript: s.darijaScript,
                robotName: s.robotName.isEmpty ? null : s.robotName,
                userName: s.userName.trim().isEmpty ? null : s.userName.trim(),
                recent: recent,
                mood: c.temper.mood,
              );
          final text = r['display_text'];
          if (r['react'] != true || text is! String || text.isEmpty) return;
          // The user may have started talking meanwhile: their turn first.
          if (busy()) return;
          // Another MIMO in front of the camera: a real chat, mic open.
          if (r['reaction'] == 'robot_friend') {
            ref.read(actionLogProvider).add('perception', 'eyes.robot', '');
            if (s.friendsEnabled) {
              c.play(FaceAct.handsUp);
              ref.read(robotMeetProvider).sawRobot();
              return;
            }
          }
          final subject = r['subject_en'];
          if (subject is String && subject.isNotEmpty) {
            recent.add(subject);
            if (recent.length > 6) recent.removeAt(0);
          }
          ref
              .read(actionLogProvider)
              .add(
                'perception',
                'eyes.react',
                '${subject is String ? subject : '?'} → ${r['reaction'] ?? ''}',
              );
          final act = reactionAct(r['reaction']);
          if (act != null) {
            c.play(act);
            c.temper.played(act);
          }
          final tts = r['tts_text'];
          final i = r['intensity'];
          await ref
              .read(chatControllerProvider)
              .sayFromEyes(
                text: text,
                tts: tts is String && tts.isNotEmpty ? tts : null,
                emotion: Emotion.values.asNameMap()[r['emotion']],
                intensity: i is num ? i.toDouble().clamp(0, 1) : 0.7,
              );
        },
      );
      // Lifecycle (background = camera closed) comes from HardwareGuard.
      // The camera became free again (live screen closed, toggle on).
      void onVision() {
        if (vision.allowed && !vision.isOpen) eyes.retry();
      }

      vision.addListener(onVision);
      // A hot phone or battery saver rests the camera (checked each minute).
      final heat = Timer.periodic(const Duration(minutes: 1), (_) async {
        final t = await readThermal();
        eyes.setHot(t.cameraShouldRest);
      });
      ref.onDispose(() {
        heat.cancel();
        vision.removeListener(onVision);
      });
      return eyes;
    });

/// Wake-by-name: listens for the robot's name while the app is open.
final ChangeNotifierProvider<WakeNameController> wakeNameProvider =
    ChangeNotifierProvider<WakeNameController>((ref) {
      final voice = ref.read(voiceControllerProvider);
      final stt = ref.read(deviceSttProvider);
      final w = WakeNameController(
        listen: (locale) => stt is DeviceStt
            ? stt.listenForWake(localeId: locale)
            : stt.listen(localeId: locale),
        cancel: stt.cancel,
        settings: () => ref.read(settingsProvider),
        voiceState: () => voice.state,
        micGranted: () async =>
            await ref.read(micPermissionProvider).status() == MicStatus.granted,
        onWake: () async {
          ref.read(companionProvider).interact();
          // Stay in the conversation until "safi sir".
          ref.read(conversationProvider).start();
          await voice.startListening();
        },
        onCommand: (text) {
          ref.read(companionProvider).interact();
          final convo = ref.read(conversationProvider)..start();
          final name = ref.read(settingsProvider).robotName;
          if (convo.handleFinalText(text, robotName: name)) return;
          unawaited(ref.read(chatControllerProvider).send(text));
        },
        musicPlaying: () => ref.read(musicControllerProvider).playing,
        replacedBy: () => ref.read(mimoWakeProvider).available,
        localeFor: (lang) async =>
            pickLocale(await stt.supportedLocales(), lang) ?? 'ar-MA',
        log: ref.read(errorLogProvider),
      );
      // Before the conversation recogniser opens the mic, both wake
      // listeners let go of it.
      voice.beforeListen = () async {
        await w.yieldMic();
        await ref.read(mimoWakeProvider).yieldMic();
      };
      void onVoice() => w.refresh();
      voice.addListener(onVoice);
      // Music on/off changes whether the name is listened for.
      final music = ref.read(musicControllerProvider);
      var wasPlaying = music.playing;
      void onMusic() {
        if (music.playing == wasPlaying) return;
        wasPlaying = music.playing;
        w.refresh();
      }

      music.addListener(onMusic);
      ref.onDispose(() => music.removeListener(onMusic));
      // A YouTube song paused by Android waits until the mic is free.
      ref.read(youtubeControllerProvider).canAutoResume = () =>
          voice.state != VoiceState.listening && !w.active;
      ref.listen(settingsProvider, (a, b) {
        if (a?.wakeByName != b.wakeByName ||
            a?.robotName != b.robotName ||
            a?.micEnabled != b.micEnabled) {
          w.refresh();
        }
      });
      ref.onDispose(() => voice.removeListener(onVoice));
      w.refresh();
      return w;
    });

final robotLinkProvider = ChangeNotifierProvider<RobotLinkController>(
  (ref) => RobotLinkController(
    companion: ref.read(companionProvider),
    hub: ref.read(bodyHubProvider),
  ),
);

/// Conversation after the name: the mic reopens after each answer until the
/// user says "safi sir" (or stays silent, or music starts).
final ChangeNotifierProvider<ConversationSession> conversationProvider =
    ChangeNotifierProvider<ConversationSession>((ref) {
      final voice = ref.read(voiceControllerProvider);
      final chat = ref.read(chatControllerProvider);
      final music = ref.read(musicControllerProvider);
      WakeNameController wake() => ref.read(wakeNameProvider);
      final c = ConversationSession(
        voiceState: () => voice.state,
        voiceChanges: voice,
        listen: () async {
          if (await ref.read(micPermissionProvider).status() !=
              MicStatus.granted) {
            return;
          }
          await voice.startListening();
        },
        chatBusy: () => chat.busy,
        musicPlaying: () => music.playing,
        // Only another screen with its own mic ends it (the app being
        // minimised does not: "MIMO" works in the background too).
        blocked: () => wake().suspendedByScreen,
        silenceTimeout: () =>
            Duration(seconds: ref.read(settingsProvider).silenceTimeoutSec),
        onActiveChanged: (on) => wake().setConversation(on),
        onGoodbye: () => chat.sayLocal(CompanionLines.goodbye),
      );
      // Every spoken sentence passes the goodbye check first.
      voice.onFinalText = (text) {
        if (c.handleFinalText(
          text,
          robotName: ref.read(settingsProvider).robotName,
        )) {
          return;
        }
        // Two MIMOs talking: the other robot's lines (and the goodbye).
        if (ref.read(settingsProvider).friendsEnabled &&
            ref.read(robotMeetProvider).onHeard(text)) {
          return;
        }
        unawaited(chat.send(text));
      };
      return c;
    });

/// Offline mini-games: riddles, 3-choice quiz, reaction tap game.
final ChangeNotifierProvider<GameSession> gameProvider =
    ChangeNotifierProvider<GameSession>((ref) => GameSession());

/// The robot's own initiative: it talks when the user is quiet and falls
/// asleep after 10 minutes of being ignored (see [IdleBehavior]).
final proactiveProvider = Provider<void>((ref) {
  final companion = ref.read(companionProvider);
  final chat = ref.read(chatControllerProvider);
  final voice = ref.read(voiceControllerProvider);
  final music = ref.read(musicControllerProvider);
  final convo = ref.read(conversationProvider);
  final wake = ref.read(wakeNameProvider);
  bool calm() =>
      wake.foreground &&
      !wake.externallyBlocked &&
      voice.state == VoiceState.idle &&
      !chat.busy &&
      !music.playing &&
      !convo.active &&
      // Focus session: MIMO keeps quiet until the break.
      !ref.read(focusSessionProvider).quiet;
  final behavior = companion.behavior;
  // The autonomous loop may only start something when nothing else is
  // going on and the user allows MIMO to talk by itself.
  behavior.canAct = () =>
      calm() &&
      ref.read(settingsProvider).talksOnItsOwn &&
      !ref.read(sensePlayProvider).muted;
  final sense = ref.read(sensePlayProvider);
  final tricks = companion.tricks;

  /// The trick learned this week, shown off once (instead of a remark).
  Future<bool> announceTrick() async {
    final t = tricks?.toAnnounce;
    if (t == null) return false;
    tricks!.announced = t.id;
    ref.read(actionLogProvider).add('initiative', 'new trick', t.id);
    await chat.sayLocal(WeeklyTricks.newTrickIntro, robotInitiated: true);
    companion.playTrick(t, silent: true);
    await chat.sayLocal(t.line, robotInitiated: true);
    return true;
  }

  // An idle trick: its line when MIMO may talk, otherwise a happy hum.
  companion.onTrick = (t) {
    if (calm() &&
        ref.read(settingsProvider).talksOnItsOwn &&
        behavior.scheduler.canSpeak() &&
        !sense.muted) {
      behavior.scheduler.record();
      unawaited(chat.sayLocal(t.line, robotInitiated: true));
    } else {
      sense.hmm(HumKind.happy);
    }
  };

  Future<void> remark() async {
    if (await announceTrick()) return;
    final spoke = await chat.proactive();
    // Give the user a moment to answer without calling the name.
    if (spoke &&
        ref.read(settingsProvider).wakeByName &&
        voice.state == VoiceState.idle &&
        !music.playing) {
      convo.start(robotInitiated: true, listenNow: true);
    }
  }

  final games = ref.read(gameProvider);

  Future<void> play(GameKind kind) async {
    final line = games.start(kind);
    await chat.sayLocal(line, robotInitiated: true);
    // Riddles / questions: listen for the answer without the name.
    if (kind != GameKind.reaction &&
        games.awaitingAnswer &&
        ref.read(settingsProvider).wakeByName &&
        voice.state == VoiceState.idle &&
        !music.playing) {
      convo.start(robotInitiated: true, listenNow: true);
    }
  }

  companion.onInitiative = (kind) {
    if (!calm() || games.active) return;
    ref.read(actionLogProvider).add('initiative', kind.name);
    switch (kind) {
      case InitiativeKind.remark:
        unawaited(remark());
      case InitiativeKind.riddle:
        unawaited(play(GameKind.riddle));
      case InitiativeKind.trivia:
        unawaited(play(GameKind.trivia));
      case InitiativeKind.reaction:
        unawaited(play(GameKind.reaction));
      case InitiativeKind.askPlay:
        unawaited(() async {
          final line = companion.novelty.pick(
            'ask_play',
            PlayLines.ask,
            (l) => l.darijaLatin,
          );
          await chat.sayLocal(line, robotInitiated: true);
          chat.offerPlay();
          if (ref.read(settingsProvider).wakeByName &&
              voice.state == VoiceState.idle &&
              !music.playing) {
            convo.start(robotInitiated: true, listenNow: true);
          }
        }());
    }
  };

  // Reaction game result: said out loud (offline line).
  games.onReactionResult = (line) =>
      unawaited(chat.sayLocal(line, robotInitiated: true));

  var wasGame = games.active;
  void onGame() {
    final a = games.active;
    if (a == wasGame) return;
    wasGame = a;
    companion.behave(a ? BehaviorEvent.gameStart : BehaviorEvent.gameEnd);
  }

  games.addListener(onGame);

  // Conversation / listening drive the "listening" mood.
  var wasConvo = convo.active;
  void onConvo() {
    if (convo.active == wasConvo) return;
    wasConvo = convo.active;
    // The spoken game ends with the conversation ("safi sir", silence).
    if (!convo.active && games.awaitingAnswer) games.stop();
    companion.behave(
      convo.active
          ? BehaviorEvent.conversationStart
          : BehaviorEvent.conversationEnd,
    );
  }

  var wasListening = voice.state == VoiceState.listening;
  void onVoice() {
    final l = voice.state == VoiceState.listening;
    if (l == wasListening) return;
    wasListening = l;
    companion.behave(l ? BehaviorEvent.listenStart : BehaviorEvent.listenEnd);
  }

  convo.addListener(onConvo);
  voice.addListener(onVoice);
  ref.onDispose(() {
    convo.removeListener(onConvo);
    voice.removeListener(onVoice);
    games.removeListener(onGame);
    games.onReactionResult = null;
    companion.onInitiative = null;
    companion.onTrick = null;
    behavior.canAct = () => false;
  });

  companion.onIdleAction = (a) async {
    switch (a) {
      case IdleAction.chatter:
        // Same limits as the autonomous loop (cooldown, quiet hours).
        if (!calm() || !behavior.scheduler.canSpeak()) return;
        behavior.scheduler.record();
        final spoke = await chat.proactive();
        // Give the user a moment to answer without calling the name.
        if (spoke &&
            ref.read(settingsProvider).wakeByName &&
            voice.state == VoiceState.idle &&
            !music.playing) {
          convo.start(robotInitiated: true, listenNow: true);
        }
      case IdleAction.fallAsleep:
        if (!calm()) return;
        await chat.sayLocal(
          CompanionLines.goodnight,
          robotInitiated: true,
          showEmotion: false,
        );
      case IdleAction.none ||
          IdleAction.lookAround ||
          IdleAction.yawn ||
          IdleAction.wakeUp:
        break;
    }
  };
  ref.onDispose(() => companion.onIdleAction = null);
});

/// Moroccan day (roadmap step 4): prayer times for the chosen city, the
/// Moroccan Hijri date, Ramadan, holidays, proverb / word of the day.
final moroccoDayProvider = Provider<MoroccoDay>(
  (ref) => MoroccoDay(
    cityId: () => ref.read(settingsProvider).city,
    hijriOffset: () => ref.read(settingsProvider).hijriOffset,
  ),
);

SharedPreferences? _prefsOrNull(Ref ref) {
  try {
    return ref.read(sharedPrefsProvider);
  } catch (_) {
    return null; // tests without storage
  }
}

Map<String, dynamic>? _savedJson(SharedPreferences? p, String key) {
  try {
    final raw = p?.getString(key);
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
}

final moroccoWatchProvider = Provider<MoroccoWatch>(
  (ref) => MoroccoWatch(
    day: ref.read(moroccoDayProvider),
    settings: () => ref.read(settingsProvider),
    saved: _savedJson(_prefsOrNull(ref), 'mimo_morocco_watch'),
  ),
);

final footballWatchProvider = Provider<FootballWatch>(
  (ref) => FootballWatch(
    fetch: (t) => ref.read(backendClientProvider).football(t),
    team: () => ref.read(settingsProvider).favoriteTeam,
    saved: _savedJson(_prefsOrNull(ref), 'mimo_football_watch'),
  ),
);

/// MIMO speaks up about Moroccan life: prayer call / ftour on time, the
/// holiday, word and proverb of the day in a free moment, and the favourite
/// team's results. Checked every 30 s while the app is open; never while
/// MIMO is busy, muted, in Calm mode (except prayer/ftour, said softly by
/// voice anyway) or during quiet hours (daily lines).
final moroccoAlarmsProvider = Provider<void>((ref) {
  final companion = ref.read(companionProvider);
  final chat = ref.read(chatControllerProvider);
  final voice = ref.read(voiceControllerProvider);
  final music = ref.read(musicControllerProvider);
  final convo = ref.read(conversationProvider);
  final wake = ref.read(wakeNameProvider);
  final watch = ref.read(moroccoWatchProvider);
  final football = ref.read(footballWatchProvider);
  final prefs = _prefsOrNull(ref);
  bool calm() =>
      wake.foreground &&
      !wake.externallyBlocked &&
      voice.state == VoiceState.idle &&
      !chat.busy &&
      !music.playing &&
      !convo.active &&
      !ref.read(gameProvider).active &&
      !ref.read(sensePlayProvider).muted &&
      !ref.read(focusSessionProvider).quiet;
  var running = false;

  Future<void> say(String key, Line line) async {
    watch.markDone(key, DateTime.now());
    unawaited(
      prefs?.setString('mimo_morocco_watch', jsonEncode(watch.toJson())),
    );
    ref.read(actionLogProvider).add('morocco', key);
    companion.interact();
    await chat.sayLocal(line, robotInitiated: true);
  }

  Future<void> tick() async {
    if (running || !calm()) return;
    running = true;
    try {
      final now = DateTime.now();
      final s = ref.read(settingsProvider);
      final t = watch.timed(now);
      if (t != null) {
        await say(t.key, t.line);
        return;
      }
      // Free-moment lines: only when MIMO may talk by itself.
      final free =
          s.talksOnItsOwn &&
          !s.calmMode &&
          !companion.behavior.scheduler.quietNow() &&
          !companion.idle.asleep;
      if (!free) return;
      if (await football.check()) {
        unawaited(
          prefs?.setString(
            'mimo_football_watch',
            jsonEncode(football.toJson()),
          ),
        );
      }
      final f = football.takePending();
      if (f != null && calm()) {
        ref.read(actionLogProvider).add('morocco', 'football');
        _note(ref, DiaryKind.football, f.darijaLatin);
        companion.interact();
        await chat.sayLocal(f, robotInitiated: true);
        return;
      }
      final d = watch.daily(now);
      if (d != null && calm() && companion.behavior.scheduler.canSpeak()) {
        companion.behavior.scheduler.record();
        await say(d.key, d.line);
      }
    } catch (e) {
      ref.read(errorLogProvider).add('morocco', '$e');
    } finally {
      running = false;
    }
  }

  final timer = Timer.periodic(
    const Duration(seconds: 30),
    (_) => unawaited(tick()),
  );
  ref.onDispose(timer.cancel);
});

// ------------------------------------------------ step 5: memory

final familyBlobProvider = Provider<BlobStorage>(
  (ref) => FileBlobStorage('mimo_family.enc'),
);
final diaryBlobProvider = Provider<BlobStorage>(
  (ref) => FileBlobStorage('mimo_diary.enc'),
);
final photoStorageProvider = Provider<PhotoStorage>(
  (ref) => FilePhotoStorage(),
);

/// Face detection + embedding on the phone (overridden in tests).
final faceEngineProvider = Provider<FaceEngine>((ref) => MlKitFaceEngine());

/// The family faces (names + face numbers, encrypted, on the phone).
final familyStoreProvider = ChangeNotifierProvider<FamilyStore>((ref) {
  final s = FamilyStore(
    EncryptedBox(
      keyStore: ref.read(keyValueStoreProvider),
      blob: ref.read(familyBlobProvider),
      keyName: 'family_key_v1',
    ),
  );
  unawaited(s.load());
  return s;
});

final familyWatchProvider = ChangeNotifierProvider<FamilyWatch>((ref) {
  final w = FamilyWatch(
    store: ref.read(familyStoreProvider),
    engine: ref.read(faceEngineProvider),
    enabled: () => ref.read(settingsProvider).recognizeFamily,
  );
  w.latestFrame = () => ref.read(robotEyesProvider).latestFrame();
  return w;
});

/// "Nhar lyoum": the diary (encrypted, on the phone, 30 days).
final diaryProvider = ChangeNotifierProvider<DiaryBook>((ref) {
  final d = DiaryBook(
    EncryptedBox(
      keyStore: ref.read(keyValueStoreProvider),
      blob: ref.read(diaryBlobProvider),
      keyName: 'diary_key_v1',
    ),
    ref.read(photoStorageProvider),
  );
  unawaited(d.load());
  return d;
});

final dreamBookProvider = Provider<DreamBook>(
  (ref) => DreamBook(
    saved: Dream.fromJson(_savedJson(_prefsOrNull(ref), 'mimo_dream')),
  ),
);

void _saveDream(Ref ref) {
  final d = ref.read(dreamBookProvider).last;
  if (d == null) return;
  unawaited(_prefsOrNull(ref)?.setString('mimo_dream', jsonEncode(d.toJson())));
}

/// Notes a diary moment (when the diary is on).
void _note(Ref ref, String kind, [String text = '']) {
  if (!ref.read(settingsProvider).diaryEnabled) return;
  unawaited(ref.read(diaryProvider).add(kind, text));
}

/// Up to [n] face samples from the eyes' newest frames (~1 s apart).
Future<List<Float32List>> _faceSamples(Ref ref, {int n = 3}) async {
  final eyes = ref.read(robotEyesProvider);
  final family = ref.read(familyWatchProvider);
  final out = <Float32List>[];
  Uint8List? prev;
  for (var i = 0; i < n + 2 && out.length < n; i++) {
    final f = eyes.latestFrame();
    if (f != null && !identical(f, prev)) {
      prev = f;
      final s = await family.scanNow(f);
      final e = s.embedding;
      if (e != null) out.add(e);
    }
    if (out.length < n) {
      await Future<void>.delayed(const Duration(milliseconds: 950));
    }
  }
  return out;
}

const _diaryOff = Line(
  darijaAr: 'المذكرات ديالي طافية فالإعدادات، ماكنكتب والو.',
  darijaLatin: 'Lmodakkirat dyali tafya f l2i3dadat, ma kanktb walou.',
  msa: 'المذكرات ديالي طافية فالإعدادات، ماكنكتب والو.',
  fr: 'Le journal est désactivé.',
  en: 'The diary is off.',
  emotion: Emotion.neutral,
  intensity: 0.4,
);

final memoryHooksProvider = Provider<MemoryHooks>((ref) {
  return MemoryHooks(
    dream: () {
      if (!ref.read(settingsProvider).dreams) return DreamMaker.noDream;
      final l = ref.read(dreamBookProvider).answer();
      _saveDream(ref);
      return l;
    },
    diary: () {
      if (!ref.read(settingsProvider).diaryEnabled) return _diaryOff;
      return DiaryBook.summary(ref.read(diaryProvider).today);
    },
    whoAmI: () async {
      final s = ref.read(settingsProvider);
      if (!s.recognizeFamily) return FamilyLines.recognitionOff;
      final frame = ref.read(robotEyesProvider).latestFrame();
      if (frame == null) {
        return s.cameraEnabled ? FamilyLines.noFace : FamilyLines.eyesOff;
      }
      final r = await ref.read(familyWatchProvider).identify(frame);
      if (r.scan.faces == 0 || r.scan.embedding == null) {
        return FamilyLines.noFace;
      }
      final who = r.who;
      if (who == null) return FamilyLines.unknownFace;
      _note(ref, DiaryKind.seen, who.name);
      return FamilyLines.youAre(who.name, who.relation);
    },
    rememberFace: (name, relation) async {
      final s = ref.read(settingsProvider);
      if (!s.recognizeFamily) return FamilyLines.recognitionOff;
      var n = name;
      if (n == null || n.isEmpty) {
        if (relation == 'me' && s.userName.trim().isNotEmpty) {
          n = s.userName.trim();
        } else if (relation != null && relation != 'me') {
          final rel = familyRelations[relation];
          n = rel?.latin.split(' ').first;
        }
      }
      if (n == null || n.isEmpty) return FamilyLines.askName;
      if (ref.read(robotEyesProvider).latestFrame() == null) {
        return s.cameraEnabled ? FamilyLines.noFace : FamilyLines.eyesOff;
      }
      final samples = await _faceSamples(ref);
      if (samples.isEmpty) return FamilyLines.noFace;
      final store = ref.read(familyStoreProvider);
      final existed = store.byName(n) != null;
      final p = await store.enroll(n, samples, relation: relation ?? '');
      if (p == null) return FamilyLines.familyFull;
      ref.read(familyWatchProvider).markGreeted(p.id);
      _note(ref, DiaryKind.seen, p.name);
      ref.read(actionLogProvider).add('family', 'enrolled', p.name);
      return FamilyLines.remembered(p.name, more: existed);
    },
    appState: () {
      final parts = <String>[
        ?ref.read(familyWatchProvider).appState(),
        if (ref.read(settingsProvider).diaryEnabled)
          ?ref.read(diaryProvider).appState(),
        if (ref.read(settingsProvider).dreams)
          ?ref.read(dreamBookProvider).appState(),
      ];
      return parts.isEmpty ? null : parts.join('; ');
    },
    onUserText: () => _note(ref, DiaryKind.chat),
  );
});

/// Step 5 loop: greets the family when they arrive, makes the night's
/// dream and tells it in the morning, tells the day in the evening, and
/// notes games / songs in the diary. Every 5 s while the app is open.
final memoryLoopProvider = Provider<void>((ref) {
  final companion = ref.read(companionProvider);
  final chat = ref.read(chatControllerProvider);
  final voice = ref.read(voiceControllerProvider);
  final music = ref.read(musicControllerProvider);
  final convo = ref.read(conversationProvider);
  final wake = ref.read(wakeNameProvider);
  final eyes = ref.read(robotEyesProvider);
  final family = ref.read(familyWatchProvider);
  final dreams = ref.read(dreamBookProvider);
  final games = ref.read(gameProvider);
  final prefs = _prefsOrNull(ref);
  bool calm() =>
      wake.foreground &&
      !wake.externallyBlocked &&
      voice.state == VoiceState.idle &&
      !chat.busy &&
      !music.playing &&
      !convo.active &&
      !games.active &&
      !ref.read(sensePlayProvider).muted;
  bool mayTalk() {
    final s = ref.read(settingsProvider);
    return s.talksOnItsOwn &&
        !s.calmMode &&
        !companion.behavior.scheduler.quietNow() &&
        !companion.idle.asleep &&
        !ref.read(focusSessionProvider).quiet;
  }

  void onFrame(Uint8List jpeg) => unawaited(family.onFrame(jpeg));
  eyes.frameListeners.add(onFrame);

  games.onResult = (kind, won) =>
      _note(ref, won ? DiaryKind.gameWin : DiaryKind.gameLose, kind.name);

  companion.onTrickPlayed = (t) => _note(ref, DiaryKind.trick, t.id);

  String? lastSong;
  void onMusic() {
    if (!music.playing) return;
    final t = music.youtube?.playing == true
        ? music.youtube?.current?.title
        : music.snapshot.current?.title;
    if (t == null || t.isEmpty || t == lastSong) return;
    lastSong = t;
    _note(ref, DiaryKind.song, t);
  }

  music.addListener(onMusic);

  var running = false;
  Future<void> tick() async {
    if (running) return;
    running = true;
    try {
      final s = ref.read(settingsProvider);
      final now = DateTime.now();
      // 1. Someone from the family arrived.
      final who = family.takeArrival();
      if (who != null) {
        _note(ref, DiaryKind.seen, who.name);
        ref.read(actionLogProvider).add('family', 'arrived', who.name);
        final frame = eyes.latestFrame();
        if (s.diaryEnabled && s.diaryPhotos && frame != null) {
          unawaited(ref.read(diaryProvider).addPhoto(frame, who.name));
        }
        if (calm()) {
          companion.interact();
          // A greeting is a reaction (it also wakes MIMO up), but not in
          // Calm mode / quiet hours: then a happy hum.
          if (s.talksOnItsOwn &&
              !s.calmMode &&
              !companion.behavior.scheduler.quietNow()) {
            await chat.sayLocal(
              FamilyLines.greet(who.name, who.relation),
              robotInitiated: true,
            );
          } else {
            ref.read(sensePlayProvider).hmm(HumKind.happy);
          }
          return;
        }
      }
      // 2. Make tonight's dream.
      if (s.dreams && dreams.shouldDream(asleep: companion.idle.asleep)) {
        final diary = ref.read(diaryProvider);
        final day = now.hour >= 21 ? diary.today : diary.lastDay;
        final team = footballTeams[s.favoriteTeam];
        dreams.last = DreamMaker.make(
          DreamBook.morningOf(now),
          day: day,
          userName: s.userName,
          team: team == null ? null : (ar: team.ar, latin: team.latin),
        );
        _saveDream(ref);
        ref.read(actionLogProvider).add('dream', 'made');
      }
      if (!calm() || !mayTalk()) return;
      final sched = companion.behavior.scheduler;
      // 3. Tell this morning's dream.
      final d = s.dreams ? dreams.toTell() : null;
      if (d != null && sched.canSpeak()) {
        sched.record();
        d.told = true;
        _saveDream(ref);
        _note(ref, DiaryKind.dream);
        await chat.sayLocal(d.line, robotInitiated: true);
        return;
      }
      // 4. Evening: tell the day once (20:00–22:00, if enough happened).
      final key = DiaryBook.dateKey(now);
      if (s.diaryEnabled &&
          now.hour >= 20 &&
          now.hour < 22 &&
          prefs?.getString('mimo_diary_told') != key &&
          sched.canSpeak()) {
        final today = ref.read(diaryProvider).today;
        if (today.events.length >= 3) {
          sched.record();
          unawaited(prefs?.setString('mimo_diary_told', key));
          await chat.sayLocal(DiaryBook.summary(today), robotInitiated: true);
        }
      }
    } catch (e) {
      ref.read(errorLogProvider).add('memory', '$e');
    } finally {
      running = false;
    }
  }

  final timer = Timer.periodic(
    const Duration(seconds: 5),
    (_) => unawaited(tick()),
  );
  ref.onDispose(() {
    timer.cancel();
    eyes.frameListeners.remove(onFrame);
    music.removeListener(onMusic);
    games.onResult = null;
    companion.onTrickPlayed = null;
  });
});

/// Shake the phone: the robot gets dizzy, then annoyed (pre-written lines,
/// no AI request). The accelerometer is only read while the app is open.
final shakeProvider = Provider<ShakeWatcher>((ref) {
  final companion = ref.read(companionProvider);
  final chat = ref.read(chatControllerProvider);
  final voice = ref.read(voiceControllerProvider);
  final wake = ref.read(wakeNameProvider);
  final mood = ShakeMood();
  final w = ShakeWatcher(
    // The body's IMU: the phone's accelerometer, or a robot's when one is
    // connected (the hub picks one source).
    events: () => ref.read(bodyHubProvider).imu.map((e) => (e.x, e.y, e.z)),
    // Not in the live camera (moving the phone is normal there).
    enabled: () =>
        ref.read(settingsProvider).shakeReaction && !wake.externallyBlocked,
    onShake: () async {
      final sense = ref.read(sensePlayProvider);
      if (sense.muted) return;
      companion.life.shaken();
      final r = mood.onShake(asleep: companion.idle.asleep);
      companion
        ..interact()
        ..makeDizzy(r.dizzyFor);
      final wasSulking = companion.temper.sulking;
      companion.temper.shaken();
      if (!wasSulking && companion.temper.sulking) companion.startSulkFace();
      // Calm mode / night: a grumble instead of words.
      if (ref.read(settingsProvider).calmMode ||
          companion.behavior.scheduler.quietNow()) {
        await voice.interrupt();
        sense.hmm(r.level >= 2 ? HumKind.grumble : HumKind.surprised);
        return;
      }
      await voice.interrupt();
      await chat.sayLocal(r.line, robotInitiated: true);
    },
  );
  final life = AppLifecycleListener(
    onStateChange: (s) => w.setActive(s == AppLifecycleState.resumed),
  );
  final now = WidgetsBinding.instance.lifecycleState;
  w.setActive(now == null || now == AppLifecycleState.resumed);
  ref.onDispose(() {
    life.dispose();
    w.stop();
  });
  return w;
});

/// The single owner of the camera (front eyes, back look, live screen).
final ChangeNotifierProvider<VisionController> visionProvider =
    ChangeNotifierProvider<VisionController>((ref) {
      final v = VisionController(
        enabled: () => ref.read(settingsProvider).cameraEnabled,
      );
      ref.listen(settingsProvider, (a, b) {
        if (a?.robotEyes != b.robotEyes) v.refresh();
      });
      return v;
    });

/// Native offline wake-word engine (overridden in tests).
final wakeEngineProvider = Provider<WakeWordEngine>(
  (ref) => NativeWakeEngine(),
);

/// The offline "MIMO" model (downloaded once).
final ChangeNotifierProvider<WakeModelManager> wakeModelProvider =
    ChangeNotifierProvider<WakeModelManager>((ref) => WakeModelManager());

/// "Na3am?" / "Ana hna!" clips in MIMO's voice, cached on the phone.
final ackClipsProvider = Provider<AckClips>((ref) {
  final a = AckClips(
    synthesize: (text) => ref
        .read(backendClientProvider)
        .synthesize(text: text, language: 'ar-MA', gender: sahbiVoiceGender),
  );
  ref.onDispose(() => unawaited(a.stop()));
  return a;
});

L10n _l10nFor(AppSettings s) {
  try {
    return lookupL10n(Locale(s.uiLocale));
  } catch (_) {
    return lookupL10n(const Locale('en'));
  }
}

/// Offline "MIMO" wake word (foreground service while the mic is on).
final ChangeNotifierProvider<MimoWakeController> mimoWakeProvider =
    ChangeNotifierProvider<MimoWakeController>((ref) {
      final voice = ref.read(voiceControllerProvider);
      final own = RegExp(r'mimo|ميمو|mimou', caseSensitive: false);
      final m = MimoWakeController(
        engine: ref.read(wakeEngineProvider),
        models: ref.read(wakeModelProvider),
        settings: () => ref.read(settingsProvider),
        micGranted: () async =>
            await ref.read(micPermissionProvider).status() == MicStatus.granted,
        notice: () {
          final l = _l10nFor(ref.read(settingsProvider));
          return WakeNotice(
            title: l.wakeNoticeTitle,
            text: l.wakeNoticeText,
            stopLabel: l.wakeNoticeStop,
            openLabel: l.wakeNoticeOpen,
            channelName: l.wakeChannelName,
          );
        },
        onWake: () => ref.read(wakeResponderProvider)(),
        onUserStopped: () => ref
            .read(settingsProvider.notifier)
            .update((s) => s.copyWith(micEnabled: false)),
        isOwnSpeech: () =>
            voice.state == VoiceState.speaking &&
            own.hasMatch(voice.speakingText),
        ensureNotifications: () async {
          try {
            if (await Permission.notification.isDenied) {
              await Permission.notification.request();
            }
          } catch (_) {
            // No plugin (tests): the service still shows its notification
            // where Android allows it.
          }
        },
        log: ref.read(errorLogProvider),
      );
      m.init();
      // The conversation recogniser finished: the wake word listens again
      // (also while MIMO talks, so "MIMO" can interrupt it).
      void onVoice() {
        if (voice.state != VoiceState.listening) m.setMicBusy(false);
      }

      voice.addListener(onVoice);
      ref.listen(settingsProvider, (a, b) {
        if (a?.micEnabled != b.micEnabled || a?.wakeByName != b.wakeByName) {
          m.refresh();
        }
      });
      ref.onDispose(() => voice.removeListener(onVoice));
      return m;
    });

/// What happens when "MIMO" is heard: interrupt (barge-in), eyes snap to
/// the user, a short "Na3am?", then the mic opens for the sentence.
final wakeResponderProvider = Provider<Future<void> Function()>((ref) {
  var busy = false;
  return () async {
    if (busy) return;
    final voice = ref.read(voiceControllerProvider);
    if (voice.state == VoiceState.listening) return;
    busy = true;
    try {
      final companion = ref.read(companionProvider);
      if (voice.state == VoiceState.speaking) await voice.interrupt();
      ref.read(robotEyesProvider).noteSomeone();
      companion.heardName();
      final said = await ref.read(ackClipsProvider).play();
      if (said == null) {
        // No clip yet (first run / offline): the eyes answered; make the
        // clips quietly for next time.
        unawaited(ref.read(ackClipsProvider).prepare());
      }
      if (!ref.read(settingsProvider).micEnabled) return;
      ref.read(conversationProvider).start();
      await voice.startListening();
    } finally {
      busy = false;
    }
  };
});

/// Every "release the hardware" path (see [HardwareGuard]).
final hardwareGuardProvider = Provider<HardwareGuard>((ref) {
  final g = HardwareGuard(
    HardwareActions(
      setCameraForeground: (v) {
        ref.read(visionProvider).setForeground(v);
        ref.read(robotEyesProvider).setForeground(v);
      },
      closeCamera: () => ref.read(visionProvider).releaseAll(),
      setMicForeground: (v) {
        ref.read(wakeNameProvider).setForeground(v);
        ref.read(mimoWakeProvider).setForeground(v);
      },
      stopMic: () async {
        ref.read(conversationProvider).end();
        await ref.read(voiceControllerProvider).cancelListening();
        ref.read(wakeNameProvider).refresh();
        await ref.read(mimoWakeProvider).stop();
      },
      stopBackgroundListening: () => ref.read(wakeEngineProvider).stop(),
      micEnabled: () => ref.read(settingsProvider).micEnabled,
      onError: (w, e) => ref.read(errorLogProvider).add('hardware.$w', '$e'),
    ),
  );
  ref.listen(settingsProvider, (a, b) {
    if (a?.micEnabled != b.micEnabled) unawaited(g.onMicToggle(b.micEnabled));
    if (a?.robotEyes != b.robotEyes) unawaited(g.onCameraToggle(b.robotEyes));
  });
  return g;
});

// ---------------------------------------------------------------------------
// Step 6: together — focus sessions, MIMO friends, offline core.
// ---------------------------------------------------------------------------

/// Plays a face skit on the robot body when there is one, else on the phone.
void _act(Ref ref, FaceAct a) {
  final c = ref.read(companionProvider);
  final b = c.body;
  b == null ? c.play(a) : unawaited(b.playAct(a.wire));
}

/// The focus (pomodoro) session; survives an app restart.
final focusSessionProvider = ChangeNotifierProvider<FocusSession>((ref) {
  final prefs = _prefsOrNull(ref);
  final f = FocusSession();
  f.restore(prefs?.getString('mimo_focus'));
  f.onSave = (j) => unawaited(prefs?.setString('mimo_focus', j));
  return f;
});

/// How MIMOs reach each other (UDP on the LAN; tests use a fake).
final friendTransportProvider = Provider<FriendTransport>(
  (ref) => UdpFriendTransport(
    onLock: ref.read(platformBridgeProvider).multicastLock,
  ),
);

/// Another MIMO on the same Wi-Fi / hotspot (UDP broadcast). Only the
/// robot's name, a random id and script numbers are sent.
final ChangeNotifierProvider<FriendLink> friendLinkProvider =
    ChangeNotifierProvider<FriendLink>((ref) {
      final companion = ref.read(companionProvider);
      final wake = ref.read(wakeNameProvider);
      late final FriendLink link;
      link = FriendLink(
        transport: ref.read(friendTransportProvider),
        myName: () => ref.read(settingsProvider).displayRobotName('MIMO'),
        speak: (line, act) async {
          if (act != null) _act(ref, act);
          await ref
              .read(chatControllerProvider)
              .sayLocal(line, robotInitiated: true);
        },
        playAct: (a) => _act(ref, a),
        canChat: () {
          final s = ref.read(settingsProvider);
          final chat = ref.read(chatControllerProvider);
          final v = ref.read(voiceControllerProvider).state;
          return s.friendsEnabled &&
              wake.foreground &&
              (v == VoiceState.idle || chat.robotTalking) &&
              !chat.busy &&
              !ref.read(musicControllerProvider).playing &&
              !ref.read(conversationProvider).active &&
              !ref.read(gameProvider).active &&
              !ref.read(focusSessionProvider).quiet &&
              !ref.read(sensePlayProvider).muted &&
              !companion.idle.asleep &&
              !companion.temper.sulking &&
              !ref.read(robotMeetProvider).active;
        },
        mayStart: () {
          final s = ref.read(settingsProvider);
          if (companion.behavior.scheduler.quietNow()) return false;
          // The very first hello to a new friend is said even in Calm mode.
          return (s.talksOnItsOwn && !s.calmMode) || link.chats == 0;
        },
        log: (w, d) => ref.read(actionLogProvider).add('friends', w, d),
      );
      // While two MIMOs talk, the other one's voice must not wake this one.
      var suspended = false;
      var lastPeer = '';
      void onChange() {
        if (link.talking && !suspended) {
          suspended = true;
          wake.suspend();
          ref.read(mimoWakeProvider).suspend();
          final f = link.friends;
          lastPeer = f.isEmpty ? '' : f.first.name;
        } else if (!link.talking && suspended) {
          suspended = false;
          wake.resume();
          ref.read(mimoWakeProvider).resume();
          if (lastPeer.isNotEmpty) _note(ref, DiaryKind.friend, lastPeer);
        }
      }

      link.addListener(onChange);
      void apply(bool on) {
        if (on && !link.running) {
          unawaited(link.start());
        } else if (!on && link.running) {
          unawaited(link.stop());
        }
      }

      apply(ref.read(settingsProvider).friendsEnabled);
      // The network may come later (Wi-Fi joined after the app started).
      final retry = Timer.periodic(const Duration(seconds: 30), (_) {
        apply(ref.read(settingsProvider).friendsEnabled);
      });
      ref.listen<AppSettings>(
        settingsProvider,
        (_, s) => apply(s.friendsEnabled),
      );
      ref.onDispose(() {
        retry.cancel();
        link.removeListener(onChange);
        if (suspended) wake.resume();
      });
      return link;
    });

/// Two MIMOs that see each other talk for real (camera + mic + AI).
final ChangeNotifierProvider<RobotMeet> robotMeetProvider =
    ChangeNotifierProvider<RobotMeet>((ref) {
      final companion = ref.read(companionProvider);
      final voice = ref.read(voiceControllerProvider);
      final m = RobotMeet(
        say: (line) => ref
            .read(chatControllerProvider)
            .sayLocal(line, robotInitiated: true),
        startConversation: ({required listenNow}) => ref
            .read(conversationProvider)
            .start(robotInitiated: false, listenNow: listenNow),
        endConversation: () => ref.read(conversationProvider).end(),
        cancelListening: voice.cancelListening,
        canStart: () {
          final s = ref.read(settingsProvider);
          final net = ref.read(connectivityProvider).value;
          final link = s.friendsEnabled ? ref.read(friendLinkProvider) : null;
          return s.friendsEnabled &&
              s.sendToAi &&
              net.online &&
              !ref.read(chatControllerProvider).busy &&
              !ref.read(musicControllerProvider).playing &&
              !ref.read(gameProvider).active &&
              !ref.read(focusSessionProvider).quiet &&
              !ref.read(sensePlayProvider).muted &&
              !companion.idle.asleep &&
              link?.talking != true;
        },
        myName: () => ref.read(settingsProvider).displayRobotName('MIMO'),
        onFinished: (heard) {
          if (heard > 0) _note(ref, DiaryKind.friend, 'MIMO');
        },
        log: (w, d) => ref.read(actionLogProvider).add('friends', w, d),
      );
      // The conversation ended (silence, "safi sir"): so did the chat.
      final convo = ref.read(conversationProvider);
      void onConvo() {
        if (!convo.active) m.conversationEnded();
      }

      convo.addListener(onConvo);
      ref.onDispose(() => convo.removeListener(onConvo));
      return m;
    });

/// Answers the step 6 commands (focus, friends, sums, offline skills).
final togetherSkillsProvider = Provider<TogetherSkills>((ref) {
  return TogetherSkills(
    focus: ref.read(focusSessionProvider),
    friends: () => ref.read(friendLinkProvider),
    focusMinutes: () => ref.read(settingsProvider).focusMinutes,
    breakMinutes: () => ref.read(settingsProvider).breakMinutes,
    friendsEnabled: () => ref.read(settingsProvider).friendsEnabled,
    talkInPerson: () {
      final m = ref.read(robotMeetProvider);
      if (m.active || !m.canStart()) return false;
      unawaited(m.askedToTalk());
      return true;
    },
    timersRunning: () =>
        ref.read(chatControllerProvider).timers.timers.isNotEmpty,
  );
});

final togetherHooksProvider = Provider<TogetherHooks>((ref) {
  return TogetherHooks(
    handle: (t) => ref.read(togetherSkillsProvider).handle(t),
    appState: () => ref.read(settingsProvider).friendsEnabled
        ? ref.read(robotMeetProvider).appState()
        : null,
    onUserText: () {
      if (ref.read(settingsProvider).friendsEnabled) {
        ref.read(friendLinkProvider).interrupt();
      }
    },
  );
});

/// Step 6 loop: focus round ends are announced out loud (even in Calm
/// mode: the user asked for them) and noted in the diary; the offline
/// mode setting is applied to the connectivity monitor.
final togetherLoopProvider = Provider<void>((ref) {
  final focus = ref.read(focusSessionProvider);
  final net = ref.read(connectivityProvider);
  net.forcedOffline = ref.read(settingsProvider).offlineMode;
  ref.listen<AppSettings>(settingsProvider, (_, s) {
    net.forcedOffline = s.offlineMode;
  });
  if (ref.read(settingsProvider).friendsEnabled) ref.read(friendLinkProvider);
  ref.listen<AppSettings>(settingsProvider, (a, b) {
    if (b.friendsEnabled && a?.friendsEnabled != true) {
      ref.read(friendLinkProvider);
    }
  });

  Future<void> say(Line line, [FaceAct? act]) async {
    final chat = ref.read(chatControllerProvider);
    ref.read(companionProvider).interact();
    if (act != null) _act(ref, act);
    await chat.sayLocal(line, robotInitiated: true);
  }

  focus.onEvent = (e) {
    ref.read(actionLogProvider).add('focus', e.name, 'round ${focus.round}');
    switch (e) {
      case FocusEvent.workDone:
        _note(ref, DiaryKind.focus, '${focus.work.inMinutes}');
        unawaited(
          say(
            FocusLines.workDone(
              focus.round,
              focus.rounds,
              focus.rest.inMinutes,
            ),
            FaceAct.sparkle,
          ),
        );
      case FocusEvent.restDone:
        unawaited(say(FocusLines.restDone(focus.round, focus.work.inMinutes)));
      case FocusEvent.allDone:
        _note(ref, DiaryKind.focus, '${focus.work.inMinutes}');
        unawaited(
          say(
            FocusLines.allDone(focus.rounds, focus.focusedMinutes),
            FaceAct.dance,
          ),
        );
      case FocusEvent.started || FocusEvent.stopped:
        break; // said by the command itself
    }
  };
  ref.onDispose(() => focus.onEvent = null);
});
