import 'dart:typed_data';

import 'package:sahbi/features/family/face_engine.dart';
import 'package:sahbi/features/family/face_math.dart';

/// A unit embedding pointing mostly along [axis] (different axes = different
/// people, cosine ~0).
Float32List fakeEmbedding(int axis, {double noise = 0}) {
  final v = Float32List(embeddingSize);
  v[axis % embeddingSize] = 1;
  if (noise != 0) v[(axis + 1) % embeddingSize] = noise;
  return l2normalize(v);
}

/// Scans return whatever [next] says (the JPEG bytes are ignored).
class FakeFaceEngine implements FaceEngine {
  FakeFaceEngine([this.next = FaceScan.none]);
  FaceScan next;
  int scans = 0;
  bool disposed = false;

  void showPerson(int axis, {double noise = 0}) => next = FaceScan(
    faces: 1,
    embedding: fakeEmbedding(axis, noise: noise),
    share: 0.3,
  );

  void showNobody() => next = FaceScan.none;

  @override
  Future<FaceScan> scan(Uint8List jpeg) async {
    scans++;
    return next;
  }

  @override
  Future<void> dispose() async => disposed = true;
}
