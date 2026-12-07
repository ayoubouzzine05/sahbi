import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../personality/hum_kind.dart';

export '../personality/hum_kind.dart';

class _Note {
  const _Note(this.f0, this.f1, this.ms, {this.gap = 0, this.vib = 0});
  final double f0, f1; // start / end pitch (Hz)
  final int ms;
  final int gap; // silence after (ms)
  final double vib; // vibrato depth (semitones)
}

/// Synthesises small robot hums as 16-bit mono WAV bytes.
class HumSynth {
  HumSynth._();

  static const rate = 22050;

  static List<_Note> _score(HumKind k) => switch (k) {
    HumKind.content => const [
      _Note(330, 350, 160, gap: 40),
      _Note(392, 370, 260, vib: 0.3),
    ],
    HumKind.happy => const [
      _Note(523, 659, 90, gap: 30),
      _Note(587, 784, 90, gap: 30),
      _Note(659, 988, 140),
    ],
    HumKind.curious => const [_Note(330, 520, 320, vib: 0.2)],
    HumKind.sleepy => const [_Note(392, 220, 900, vib: 0.4)],
    HumKind.sad => const [
      _Note(392, 370, 260, gap: 50),
      _Note(330, 262, 520, vib: 0.3),
    ],
    HumKind.surprised => const [_Note(440, 990, 180)],
    HumKind.grumble => const [
      _Note(196, 175, 180, gap: 40),
      _Note(185, 147, 260, vib: 0.6),
    ],
  };

  /// WAV bytes for [k] (about 0.2–1 s).
  static Uint8List wav(HumKind k, {double volume = 0.45}) {
    final notes = _score(k);
    final total = notes.fold<int>(0, (n, x) => n + x.ms + x.gap);
    final count = (total * rate / 1000).round();
    final pcm = Int16List(count);
    var i = 0;
    var phase = 0.0;
    for (final n in notes) {
      final len = (n.ms * rate / 1000).round();
      for (var j = 0; j < len && i < count; j++, i++) {
        final p = j / len;
        // Exponential glide sounds more natural than linear.
        var f = n.f0 * math.pow(n.f1 / n.f0, p);
        if (n.vib > 0) {
          f *= math.pow(2, n.vib * math.sin(2 * math.pi * 6 * j / rate) / 12);
        }
        phase += 2 * math.pi * f / rate;
        // A soft "mouth closed" timbre: sine + a little 2nd / 3rd harmonic.
        final s =
            math.sin(phase) +
            0.25 * math.sin(2 * phase) +
            0.08 * math.sin(3 * phase);
        // Envelope: 15 ms attack, smooth release.
        final att = math.min(1.0, j / (0.015 * rate));
        final rel = math.min(1.0, (len - j) / (0.06 * rate));
        final env = att * rel;
        pcm[i] = (s / 1.33 * env * volume * 32767).round().clamp(-32768, 32767);
      }
      i += (n.gap * rate / 1000).round();
    }
    return _wrap(pcm);
  }

  static Uint8List _wrap(Int16List pcm) {
    final data = pcm.buffer.asUint8List(pcm.offsetInBytes, pcm.lengthInBytes);
    final b = BytesBuilder();
    void s(String x) => b.add(x.codeUnits);
    void u32(int v) =>
        b.add(Uint8List(4)..buffer.asByteData().setUint32(0, v, Endian.little));
    void u16(int v) =>
        b.add(Uint8List(2)..buffer.asByteData().setUint16(0, v, Endian.little));
    s('RIFF');
    u32(36 + data.length);
    s('WAVE');
    s('fmt ');
    u32(16);
    u16(1); // PCM
    u16(1); // mono
    u32(rate);
    u32(rate * 2);
    u16(2);
    u16(16);
    s('data');
    u32(data.length);
    b.add(data);
    return b.toBytes();
  }
}

/// Plays MIMO's little sounds (one at a time).
///
/// With [speak] set, each sound is a short phrase said in MIMO's own voice
/// ([humVoiceLines], through the normal voice chain); the synth chirp is
/// only the fallback when the voice cannot speak (offline, voice off).
class HumPlayer {
  HumPlayer({this.enabled, this.speak, this.busy, this.volume});

  /// Extra check (sound off, muted…). Null = always.
  final bool Function()? enabled;

  /// Says [text] in MIMO's voice; false when it could not.
  final Future<bool> Function(String text)? speak;

  /// MIMO is already talking / listening: skip the sound.
  final bool Function()? busy;

  /// Chirp volume 0..1 (quieter in Calm mode). Null = 1.
  final double Function()? volume;
  AudioPlayer? _player;
  final Map<HumKind, String> _synth = {};
  final Map<HumKind, int> _turn = {};

  /// Last sound (Debug / tests) and whether it was MIMO's voice.
  HumKind? last;
  bool lastWasVoice = false;

  /// The next phrase for [k] (they alternate).
  String phrase(HumKind k) {
    final lines = humVoiceLines[k]!;
    final i = (_turn[k] ?? 0) % lines.length;
    _turn[k] = i + 1;
    return lines[i];
  }

  Future<String> _synthFile(HumKind k) async {
    var path = _synth[k];
    if (path == null || !File(path).existsSync()) {
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/mimo_hum_${k.name}.wav');
      await f.writeAsBytes(HumSynth.wav(k), flush: true);
      path = _synth[k] = f.path;
    }
    return path;
  }

  Future<void> play(HumKind k) async {
    if (!(enabled?.call() ?? true)) return;
    if (busy?.call() ?? false) return;
    last = k;
    final say = speak;
    if (say != null) {
      try {
        if (await say(phrase(k))) {
          lastWasVoice = true;
          return;
        }
      } catch (_) {}
    }
    lastWasVoice = false;
    await chirp(k);
  }

  /// The synth chirp only (offline fallback).
  Future<void> chirp(HumKind k) async {
    try {
      final path = await _synthFile(k);
      final p = _player ??= AudioPlayer();
      await p.stop();
      await p.setVolume((volume?.call() ?? 1).clamp(0.05, 1.0).toDouble());
      await p.setFilePath(path);
      unawaited(p.play());
    } catch (_) {
      // No audio output: a hum is decoration, never an error.
    }
  }

  Future<void> dispose() async {
    await _player?.dispose();
    _player = null;
  }
}
