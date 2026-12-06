import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/backend_client.dart';
import 'robot_voice_fx.dart';
import 'speech_chunks.dart';
import 'voice_types.dart';

/// Backend `/v1/tts` (Gemini TTS male/female voices, or Azure ar-MA
/// Jamal/Mouna). Audio is played from a temp file which is deleted
/// afterwards. No word timings are available here, so the face uses an
/// approximate rhythmic mouth loop.
class CloudTts implements TtsProvider {
  CloudTts(
    this._client, {
    required this.isConfigured,
    required this.voice,
    required this.gender,
    required this.rate,
    required this.pitch,
    TtsCache? cache,
  }) : cache = cache ?? TtsCache();

  final BackendClient _client;
  final bool Function() isConfigured;
  final String Function() voice;

  /// 'male' | 'female' — the backend picks a matching voice (Gemini or Azure).
  final String Function() gender;
  final double Function() rate; // 0..1 flutter_tts scale, 0.5 normal
  final double Function() pitch;
  AudioPlayer? _player;
  StreamController<TtsEvent>? _ctrl;

  @override
  String get id => 'cloud';

  @override
  Future<ProviderAvailability> availability() async => isConfigured()
      ? ProviderAvailability.available
      : ProviderAvailability.notConfigured;

  @override
  Future<List<TtsVoice>> voices() async => const [
    TtsVoice('ar-MA-JamalNeural', 'ar-MA'),
    TtsVoice('ar-MA-MounaNeural', 'ar-MA'),
  ];

  static String _azureLocale(String lang) => switch (lang) {
    'fr' => 'fr-FR',
    'en' => 'en-US',
    'ar' => 'ar-SA',
    _ => 'ar-MA',
  };

  /// Audio of recent lines, keyed by text + voice settings.
  final TtsCache cache;

  /// Total synthesis requests sent to the server (Debug screen).
  int requests = 0;

  /// Time to the first sound of the last line (Debug screen).
  Duration? lastFirstAudio;

  Future<Uint8List> _audio(String text, String locale) async {
    final g = gender();
    final r = (rate() * 2).clamp(0.5, 2.0).toDouble();
    final pi = pitch().clamp(0.5, 2.0).toDouble();
    final k = TtsCache.key(text, locale, g, r, pi);
    final hit = cache.get(k);
    if (hit != null) return hit;
    requests++;
    var bytes = await _client.synthesize(
      text: text,
      language: locale,
      // The backend picks a voice for this gender (Gemini prebuilt voice
      // or the Azure ar-MA voice).
      gender: g,
      rate: r,
      pitch: pi,
    );
    // Same small-robot voice as the main one (Gemini returns WAV).
    if (_isWav(bytes)) bytes = RobotVoiceFx.processWav(bytes);
    cache.put(k, bytes);
    return bytes;
  }

  /// Starts synthesis now; an error is kept for whoever awaits it later
  /// (never reported as uncaught if playback stops first).
  Future<Uint8List> _prefetch(String text, String locale) {
    final f = _audio(text, locale);
    f.ignore();
    return f;
  }

  static bool _isWav(Uint8List b) =>
      b.length > 4 && String.fromCharCodes(b.sublist(0, 4)) == 'RIFF';

  @override
  Stream<TtsEvent> speak(String text, {required String language}) {
    _ctrl?.close();
    final ctrl = StreamController<TtsEvent>();
    _ctrl = ctrl;
    final t0 = DateTime.now();
    () async {
      final locale = _azureLocale(language);
      // Sentence by sentence: the next one is synthesised while the
      // current one plays, so the first words come out sooner.
      final parts = [...splitForSpeech(text)];
      if (parts.isEmpty) parts.add(text);
      var played = 0;
      Future<Uint8List>? next = _prefetch(parts.first, locale);
      try {
        for (var i = 0; i < parts.length; i++) {
          final bytes = await next!;
          next = i + 1 < parts.length ? _prefetch(parts[i + 1], locale) : null;
          if (ctrl.isClosed) break;
          final dir = await getTemporaryDirectory();
          final file = File(
            '${dir.path}/sahbi_tts_${DateTime.now().microsecondsSinceEpoch}'
            '${_isWav(bytes) ? '.wav' : '.mp3'}',
          );
          try {
            await file.writeAsBytes(bytes, flush: true);
            final p = _player ??= AudioPlayer();
            await p.setFilePath(file.path);
            if (ctrl.isClosed) break;
            if (played == 0) {
              lastFirstAudio = DateTime.now().difference(t0);
              ctrl.add(const TtsStarted());
            }
            await p.play();
            played++;
            // play() completes when playback stops (end or stop()).
            if (p.processingState != ProcessingState.completed) {
              if (!ctrl.isClosed) {
                ctrl.add(const TtsDone(interrupted: true));
                await ctrl.close();
              }
              break;
            }
          } finally {
            try {
              await file.delete();
            } catch (_) {}
          }
        }
        if (!ctrl.isClosed) {
          ctrl.add(const TtsDone());
          await ctrl.close();
        }
      } catch (e) {
        if (!ctrl.isClosed) {
          // Something was already said: end there rather than letting the
          // caller repeat the whole answer with another voice.
          ctrl.add(
            played > 0
                ? const TtsDone()
                : TtsFailure(
                    e is BackendException
                        ? '${e.code.name}: ${e.message}'
                        : '$e',
                  ),
          );
          await ctrl.close();
        }
      }
    }();
    return ctrl.stream;
  }

  @override
  Future<void> stop() async {
    await _player?.stop();
    final c = _ctrl;
    if (c != null && !c.isClosed) {
      c.add(const TtsDone(interrupted: true));
      await c.close();
    }
  }
}
