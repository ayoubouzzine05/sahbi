import 'dart:typed_data';

/// One look at a camera picture.
class FaceScan {
  const FaceScan({
    required this.faces,
    this.embedding,
    this.share = 0,
    this.reason,
  });

  /// How many faces were found.
  final int faces;

  /// Unit embedding of the biggest usable face (null = none usable).
  final Float32List? embedding;

  /// Width of that face / width of the picture.
  final double share;

  /// Why there is no embedding ('small', 'turned', 'error: …').
  final String? reason;

  static const none = FaceScan(faces: 0);
}

/// Finds the biggest face in a JPEG and turns it into an embedding, on the
/// phone (ML Kit + MobileFaceNet in the app; fakes in tests).
abstract class FaceEngine {
  Future<FaceScan> scan(Uint8List jpeg);
  Future<void> dispose();
}
