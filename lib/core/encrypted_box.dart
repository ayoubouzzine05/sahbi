import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import '../features/memory/memory_store.dart' show BlobStorage;
import 'backend_client.dart' show KeyValueStore;

/// One JSON document encrypted at rest with AES-256-GCM (like the memory):
/// the 256-bit key is created on first use and kept in [keyStore] (Android
/// Keystore-backed secure storage in the app). Used for the family faces and
/// the diary (roadmap step 5). Nothing here leaves the phone.
class EncryptedBox {
  EncryptedBox({
    required KeyValueStore keyStore,
    required BlobStorage blob,
    required this.keyName,
  }) : _keys = keyStore,
       _blob = blob;

  final KeyValueStore _keys;
  final BlobStorage _blob;
  final String keyName;
  final _aes = AesGcm.with256bits();

  Future<SecretKey> _key() async {
    var b64 = await _keys.read(keyName);
    if (b64 == null) {
      final r = Random.secure();
      b64 = base64Encode(List<int>.generate(32, (_) => r.nextInt(256)));
      await _keys.write(keyName, b64);
    }
    return SecretKey(base64Decode(b64));
  }

  /// The stored document; null when there is none. Throws when it cannot
  /// be decrypted (wrong key / corrupt file).
  Future<Map<String, dynamic>?> read() async {
    final data = await _blob.read();
    if (data == null || data.length <= 28) return null;
    final box = SecretBox.fromConcatenation(
      data,
      nonceLength: 12,
      macLength: 16,
    );
    final clear = await _aes.decrypt(box, secretKey: await _key());
    return jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
  }

  Future<void> write(Map<String, dynamic> doc) async {
    final clear = utf8.encode(jsonEncode(doc));
    final box = await _aes.encrypt(clear, secretKey: await _key());
    await _blob.write(box.concatenation());
  }

  /// Deletes the document and its key.
  Future<void> delete() async {
    await _blob.delete();
    await _keys.delete(keyName);
  }
}
