import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sahbi/features/voice/speech_chunks.dart';

void main() {
  group('splitForSpeech', () {
    test('splits Darija sentences and keeps everything', () {
      const t =
          'أوف، الله يعاونك أ صاحبي! سير تكا شوية ودير ليك شي كاس ديال أتاي. '
          'وغدا نهار جديد إن شاء الله؟ ماتنساش تشرب الما.';
      final parts = splitForSpeech(t);
      expect(parts.length, greaterThan(1));
      expect(parts.first, 'أوف، الله يعاونك أ صاحبي!');
      expect(parts.join(' '), t);
    });
    test('tiny pieces are glued, one short line stays whole', () {
      expect(splitForSpeech('Wakha. Safi.'), ['Wakha. Safi.']);
      expect(splitForSpeech('Ah! Bonjour mon ami, ça va bien ?'), [
        'Ah! Bonjour mon ami, ça va bien ?',
      ]);
      expect(splitForSpeech('  '), isEmpty);
    });
    test('a long first sentence is cut at a comma', () {
      final t =
          '${List.filled(12, 'kalma').join(' ')}، ${List.filled(12, 'okhra').join(' ')}.';
      final parts = splitForSpeech(t);
      expect(parts.first.endsWith('،'), isTrue);
      expect(parts.first.length, lessThanOrEqualTo(90));
    });
  });

  group('TtsCache', () {
    test('LRU by entries and by bytes, hit/miss counters', () {
      final c = TtsCache(maxEntries: 2, maxBytes: 100);
      final k1 = TtsCache.key('salam', 'ar-MA', 'male', 1, 1);
      final k2 = TtsCache.key('salam', 'ar-MA', 'female', 1, 1);
      final k3 = TtsCache.key('bslama', 'ar-MA', 'male', 1, 1);
      c.put(k1, Uint8List(10));
      c.put(k2, Uint8List(10));
      expect(c.get(k1), isNotNull); // k1 now most recent
      c.put(k3, Uint8List(10));
      expect(c.get(k2), isNull); // evicted
      expect(c.get(k1), isNotNull);
      expect(c.hits, 2);
      expect(c.misses, 1);
      c.put(k1, Uint8List(90)); // too big for a third of the budget
      expect(c.bytes, lessThanOrEqualTo(100));
    });
  });
}
