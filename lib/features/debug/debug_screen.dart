import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/latency_tracer.dart';
import '../../core/providers.dart';
import '../../core/robot_body.dart';
import '../../core/theme.dart';
import '../../core/zellige.dart';
import '../../l10n/app_localizations.dart';
import '../face/face_act.dart';
import '../face/face_params.dart';
import '../face/robot_face.dart';
import '../personality/emotion.dart';
import '../personality/emotion_animation_mapper.dart';
import '../personality/emotion_detector.dart';
import '../behavior/novelty.dart';
import '../voice/cloud_tts.dart';
import '../voice/live_voice_tts.dart';
import '../voice/voice_controller.dart';

/// The owner's workbench (personal build): latency, face FPS, the last 50
/// things MIMO did, the music queue, a face lab, the bodies, live camera
/// with perception events, the error log, and an export of all of it.
class DebugScreen extends ConsumerStatefulWidget {
  const DebugScreen({super.key});

  @override
  ConsumerState<DebugScreen> createState() => _DebugScreenState();
}

class _DebugScreenState extends ConsumerState<DebugScreen> {
  static const _mono = TextStyle(fontFamily: 'monospace', fontSize: 12);
  StreamSubscription<CameraFrame>? _frames;
  Uint8List? _frame;
  DateTime? _frameAt;
  Emotion _labEmotion = Emotion.neutral;
  FaceParams? _lab;
  FaceAct? _labAct;
  int _labSeq = 0;

  @override
  void initState() {
    super.initState();
    _frames = ref.read(bodyHubProvider).frames.listen((f) {
      if (!mounted) return;
      setState(() {
        _frame = f.jpeg;
        _frameAt = f.at;
      });
    });
  }

  @override
  void dispose() {
    _frames?.cancel();
    super.dispose();
  }

  Widget _title(String t) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 6),
    child: Text(t, style: Theme.of(context).textTheme.titleMedium),
  );

  String _ms(int? v) => v == null ? '–' : '$v ms';

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    final log = ref.watch(errorLogProvider);
    final net = ref.watch(connectivityProvider).value;
    final voice = ref.watch(voiceControllerProvider);
    final tracer = ref.watch(latencyTracerProvider);
    final actions = ref.watch(actionLogProvider);
    final hub = ref.watch(bodyHubProvider);
    final music = ref.watch(musicControllerProvider);
    final settings = ref.watch(settingsProvider);
    final companion = ref.read(companionProvider);
    final e2e = tracer.stats(LatencyStage.firstAudio);
    final perception = actions.items
        .where((a) => a.source == 'perception' || a.source == 'body')
        .take(4)
        .toList();
    final q = music.snapshot;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.debugTitle),
        actions: [
          IconButton(
            key: const Key('debug_export'),
            tooltip: 'Export',
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: _export,
          ),
        ],
      ),
      body: ZelligeBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            // ---- Speed
            _title('Speed'),
            ZelligeCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'speech end → first word  p50 ${_ms(e2e.p50)}  '
                    'p95 ${_ms(e2e.p95)}  (n=${e2e.n}, target ≤1500)',
                    key: const Key('latency_line'),
                    style: _mono.copyWith(
                      color: (e2e.p50 ?? 0) > 1500
                          ? SahbiColors.coral
                          : SahbiColors.turquoise,
                    ),
                  ),
                  for (final s in LatencyStage.values)
                    if (s != LatencyStage.firstAudio)
                      Text(
                        '  → ${s.name.padRight(12)} p50 '
                        '${_ms(tracer.stats(s).p50)}',
                        style: _mono,
                      ),
                  const SizedBox(height: 4),
                  ValueListenableBuilder<double>(
                    valueListenable: FaceStats.fps,
                    builder: (_, fps, _) => Text(
                      'face ${fps.toStringAsFixed(0)} fps (target 60)',
                      style: _mono,
                    ),
                  ),
                  if (tracer.turns.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    for (final t in tracer.turns.reversed.take(5))
                      Text(
                        '${_hms(t.startedAt)} '
                        '${t.marks.keys.map((k) => '${k.name.substring(0, 3)}+${t.msTo(k)}').join(' ')}',
                        style: _mono.copyWith(fontSize: 11),
                      ),
                  ],
                ],
              ),
            ),

            // ---- Health
            _title(l.providerHealth),
            ZelligeCard(
              child: Text(
                'version ${AppConfig.appVersion}  calm=${settings.calmMode} '
                'motion=${settings.motionEnabled}\n'
                'network=${net.hasNetwork} backend=${net.backendReachable} '
                'lastError=${net.lastError?.name}\n'
                'stt=${voice.activeStt} tts=${voice.activeTts}\n'
                '${_voiceLine(voice)}\n'
                '${_lifeLine()}\n'
                'voiceState=${voice.state.name} lastVoiceError=${voice.lastError}',
                style: _mono,
              ),
            ),

            // ---- Bodies
            _title('Bodies'),
            ZelligeCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hub.bodies.isEmpty) const Text('–', style: _mono),
                  for (final b in hub.bodies)
                    Text(
                      '${b.label} (${b.id})\n  '
                      '${b.capabilities.map((c) => c.name).join(' ')}',
                      style: _mono,
                    ),
                  Text(
                    'motors ${hub.motionAllowed ? 'ALLOWED' : 'locked'}',
                    style: _mono,
                  ),
                ],
              ),
            ),

            // ---- Camera + perception
            _title('Eyes'),
            ZelligeCard(
              child: AspectRatio(
                aspectRatio: 4 / 3,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_frame != null)
                      Image.memory(
                        _frame!,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      )
                    else
                      const Center(
                        child: Text(
                          'no frame yet (eyes closed or resting)',
                          style: TextStyle(color: SahbiColors.textSecondary),
                        ),
                      ),
                    Positioned(
                      left: 6,
                      right: 6,
                      bottom: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_frameAt != null)
                            _chip('frame ${_hms(_frameAt!)}'),
                          for (final p in perception)
                            _chip('${_hms(p.at)} ${p.action} ${p.detail}'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ---- Face lab
            _title('Face'),
            ZelligeCard(
              child: Column(
                children: [
                  SizedBox(
                    height: 180,
                    child: RobotFace(
                      inputs: FaceInputs(
                        emotion: _labEmotion,
                        intensity: 0.8,
                        debugParams: _lab,
                        act: _labAct,
                        actSeq: _labSeq,
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final e in Emotion.values)
                        ActionChip(
                          label: Text(e.name),
                          onPressed: () {
                            setState(() {
                              _labEmotion = e;
                              _lab = null;
                            });
                            companion.show(
                              DetectedEmotion(e, 0.9, source: 'debug'),
                            );
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final a in FaceAct.values)
                        ActionChip(
                          avatar: const Icon(Icons.play_arrow_rounded),
                          label: Text(a.name),
                          onPressed: () {
                            setState(() {
                              _labAct = a;
                              _labSeq++;
                            });
                            companion.play(a);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ..._sliders(),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: _lab == null
                          ? null
                          : () => setState(() => _lab = null),
                      child: const Text('reset'),
                    ),
                  ),
                ],
              ),
            ),

            // ---- Music
            _title('Music queue'),
            ZelligeCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (q.queue.isEmpty) const Text('–', style: _mono),
                  for (var i = 0; i < q.queue.length && i < 30; i++)
                    InkWell(
                      onTap: () => music.skipTo(i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text(
                          '${i == q.index ? (q.playing ? '▶' : '❚❚') : ' '} '
                          '${q.queue[i].title}'
                          '${q.queue[i].artist == null ? '' : ' — ${q.queue[i].artist}'}',
                          style: _mono.copyWith(
                            color: i == q.index ? SahbiColors.turquoise : null,
                          ),
                        ),
                      ),
                    ),
                  if (q.error != null)
                    Text(
                      'error: ${q.error}',
                      style: _mono.copyWith(color: SahbiColors.coral),
                    ),
                ],
              ),
            ),

            // ---- Actions
            Row(
              children: [
                Expanded(child: _title('Last ${actions.capacity} actions')),
                TextButton(
                  onPressed: actions.items.isEmpty ? null : actions.clear,
                  child: Text(l.clear),
                ),
              ],
            ),
            ZelligeCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (actions.items.isEmpty) const Text('–', style: _mono),
                  for (final a in actions.items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        '${_hms(a.at)} [${a.source}] ${a.action} ${a.detail}',
                        style: _mono,
                      ),
                    ),
                ],
              ),
            ),

            // ---- Errors
            Row(
              children: [
                Expanded(child: _title(l.lastErrors)),
                TextButton(
                  onPressed: log.items.isEmpty ? null : log.clear,
                  child: Text(l.clear),
                ),
              ],
            ),
            if (log.items.isEmpty)
              Text(
                l.noErrors,
                style: const TextStyle(color: SahbiColors.textSecondary),
              ),
            for (final e in log.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  '${_hms(e.time)} [${e.area}] ${e.message}',
                  style: _mono,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Which voice really spoke, why the main one failed, cache stats.
  String _voiceLine(VoiceController voice) {
    final fb = ref.read(cloudTtsProvider);
    final server = ref.read(backendTtsProvider);
    final b = StringBuffer('voice=${voice.speakingVoice}');
    if (fb is FallbackTts) {
      if (fb.primaryCooling) b.write(' (live cooling)');
      final f = fb.lastPrimaryFailure;
      if (f != null) b.write('\n  live failed: ${_short(f)}');
    }
    final until = voice.cloudTtsCoolingUntil;
    if (until != null && until.isAfter(DateTime.now())) {
      b.write('\n  phone voice until ${_hms(until)}');
    }
    final tf = voice.lastTtsFailure;
    if (tf != null) b.write('\n  tts failed: ${_short(tf)}');
    if (server is CloudTts) {
      final c = server.cache;
      final fa = server.lastFirstAudio;
      b.write(
        '\n  server tts: ${server.requests} req, cache ${c.length} '
        '(${(c.bytes / 1024).round()} KB, hit ${c.hits}/${c.hits + c.misses})'
        '${fa == null ? '' : ', first audio ${fa.inMilliseconds} ms'}',
      );
    }
    return b.toString();
  }

  /// Life engine needs, nap, tricks, mute (roadmap step 3).
  String _lifeLine() {
    final c = ref.read(companionProvider);
    final l = c.life;
    String p(double v) => (v * 100).round().toString().padLeft(3);
    final t = c.tricks;
    final nap = l.napUntil;
    return 'life ${l.mood}: energy${p(l.energy)} fun${p(l.fun)} '
        'social${p(l.social)} love${p(l.affection)}'
        '${nap == null ? '' : ' nap→${_hms(nap)}'}'
        '${l.wantsToPlay ? ' wants-play' : ''}\n'
        '  tricks ${t?.unlocked.length ?? 0}/${WeeklyTricks.all.length} '
        '(week ${t?.week ?? 0})'
        '${ref.read(sensePlayProvider).muted ? '  MUTED (face down)' : ''}\n'
        '${_moroccoLine()}';
  }

  String _moroccoLine() {
    try {
      final m = ref.read(moroccoDayProvider);
      final now = DateTime.now();
      final h = m.hijri(now);
      final n = m.nextPrayer(now);
      final f = ref.read(footballWatchProvider);
      return 'morocco ${m.city.id}: hijri ${h.day}/${h.month}/${h.year} '
          'next ${n.$1.name} ${_hms(n.$2)}\n'
          '  ${m.appState(now)}\n'
          '  football ${ref.read(settingsProvider).favoriteTeam}: '
          'last ${f.lastResult?.home ?? '-'} ${f.lastResult?.homeScore ?? ''}'
          '-${f.lastResult?.awayScore ?? ''} ${f.lastResult?.away ?? ''} '
          'next ${f.nextMatch?.date ?? '-'}${f.lastError == null ? '' : ' err'}';
    } catch (e) {
      return 'morocco: $e';
    }
  }

  static String _short(String s) =>
      s.length > 80 ? '${s.substring(0, 80)}…' : s;

  Widget _chip(String t) => Container(
    margin: const EdgeInsets.only(top: 3),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      t,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: _mono.copyWith(color: SahbiColors.turquoise, fontSize: 11),
    ),
  );

  List<Widget> _sliders() {
    final p =
        _lab ?? const EmotionAnimationMapper().map(_labEmotion, 0.8).params;
    Widget s(
      String name,
      double v,
      double min,
      double max,
      FaceParams Function(double) set,
    ) => Row(
      children: [
        SizedBox(width: 84, child: Text(name, style: _mono)),
        Expanded(
          child: Slider(
            value: v.clamp(min, max),
            min: min,
            max: max,
            onChanged: (x) => setState(() => _lab = set(x)),
          ),
        ),
        SizedBox(width: 40, child: Text(v.toStringAsFixed(2), style: _mono)),
      ],
    );
    return [
      s('eyeOpen', p.eyeOpen, 0, 1, (x) => p.copyWith(eyeOpen: x)),
      s('eyeSmile', p.eyeSmile, 0, 1, (x) => p.copyWith(eyeSmile: x)),
      s('eyeScale', p.eyeScale, 0.5, 1.5, (x) => p.copyWith(eyeScale: x)),
      s('pupilSize', p.pupilSize, 0, 1, (x) => p.copyWith(pupilSize: x)),
      s('browAngle', p.browAngle, -1, 1, (x) => p.copyWith(browAngle: x)),
      s('browLift', p.browLift, -1, 1, (x) => p.copyWith(browLift: x)),
      s('mouthCurve', p.mouthCurve, -1, 1, (x) => p.copyWith(mouthCurve: x)),
      s('mouthOpen', p.mouthOpen, 0, 1, (x) => p.copyWith(mouthOpen: x)),
      s('mouthWidth', p.mouthWidth, 0, 1.5, (x) => p.copyWith(mouthWidth: x)),
      s('gazeX', p.gazeX, -1, 1, (x) => p.copyWith(gazeX: x)),
      s('gazeY', p.gazeY, -1, 1, (x) => p.copyWith(gazeY: x)),
      s('tilt', p.tilt, -0.5, 0.5, (x) => p.copyWith(tilt: x)),
      s('glow', p.glow, 0, 1, (x) => p.copyWith(glow: x)),
      s('blush', p.blush, 0, 1, (x) => p.copyWith(blush: x)),
    ];
  }

  static String _hms(DateTime t) => t.toIso8601String().substring(11, 19);

  Future<void> _export() async {
    final tracer = ref.read(latencyTracerProvider);
    final hub = ref.read(bodyHubProvider);
    final e2e = tracer.stats(LatencyStage.firstAudio);
    final s = ref.read(settingsProvider);
    final doc = {
      'version': AppConfig.appVersion,
      'exported_at': DateTime.now().toIso8601String(),
      'settings': {'calm': s.calmMode, 'motion': s.motionEnabled},
      'latency': {
        'p50': e2e.p50,
        'p95': e2e.p95,
        'n': e2e.n,
        'turns': [
          for (final t in tracer.turns)
            {
              'at': t.startedAt.toIso8601String(),
              for (final k in t.marks.keys) k.name: t.msTo(k),
            },
        ],
      },
      'face_fps': FaceStats.fps.value.round(),
      'voice': _voiceLine(ref.read(voiceControllerProvider)),
      'life': _lifeLine(),
      'bodies': [
        for (final b in hub.bodies)
          {
            'id': b.id,
            'caps': [for (final c in b.capabilities) c.name],
          },
      ],
      'actions': [
        for (final a in ref.read(actionLogProvider).items) a.toJson(),
      ],
      'errors': [
        for (final e in ref.read(errorLogProvider).items)
          {'at': e.time.toIso8601String(), 'area': e.area, 'msg': e.message},
      ],
    };
    final bytes = Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent('  ').convert(doc)),
    );
    final stamp = DateTime.now()
        .toIso8601String()
        .substring(0, 19)
        .replaceAll(':', '-');
    final ok = await ref
        .read(platformBridgeProvider)
        .saveDocument('mimo-debug-$stamp.json', bytes, 'application/json');
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(ok ? 'saved' : 'not saved')));
  }
}
