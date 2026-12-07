import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import 'face_engine.dart';
import 'face_math.dart';

/// The real engine: Google ML Kit face detection (bundled model, on the
/// phone) finds the face and the eyes, the face is aligned to 112×112, and
/// MobileFaceNet (TensorFlow Lite, assets/models, MIT) gives the embedding
/// in a background isolate. Pictures never leave the phone.
class MlKitFaceEngine implements FaceEngine {
  MlKitFaceEngine({this.minShare = 0.12});

  /// Faces smaller than this share of the picture width are ignored.
  final double minShare;

  static const modelAsset = 'assets/models/mobilefacenet.tflite';

  FaceDetector? _detector;
  Interpreter? _interpreter;
  IsolateInterpreter? _isolate;
  String? _path;
  bool _disposed = false;

  Future<void> _init() async {
    _detector ??= FaceDetector(
      options: FaceDetectorOptions(
        enableLandmarks: true,
        performanceMode: FaceDetectorMode.fast,
        minFaceSize: 0.1,
      ),
    );
    if (_interpreter == null) {
      final i = await Interpreter.fromAsset(
        modelAsset,
        options: InterpreterOptions()..threads = 2,
      );
      _interpreter = i;
      _isolate = await IsolateInterpreter.create(address: i.address);
    }
    _path ??= '${(await getTemporaryDirectory()).path}/mimo_face.jpg';
  }

  @override
  Future<FaceScan> scan(Uint8List jpeg) async {
    if (_disposed) return FaceScan.none;
    try {
      await _init();
      final path = _path!;
      await File(path).writeAsBytes(jpeg, flush: true);
      final faces = await _detector!.processImage(
        InputImage.fromFilePath(path),
      );
      if (faces.isEmpty) return FaceScan.none;
      faces.sort(
        (a, b) => (b.boundingBox.width * b.boundingBox.height).compareTo(
          a.boundingBox.width * a.boundingBox.height,
        ),
      );
      final f = faces.first;
      // Decode the same picture (EXIF orientation applied, like ML Kit).
      final codec = await ui.instantiateImageCodec(jpeg);
      final frame = await codec.getNextFrame();
      final w = frame.image.width, h = frame.image.height;
      final data = await frame.image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      frame.image.dispose();
      codec.dispose();
      if (data == null) return FaceScan(faces: faces.length, reason: 'decode');
      final share = f.boundingBox.width / w;
      if (share < minShare) {
        return FaceScan(faces: faces.length, share: share, reason: 'small');
      }
      final yaw = (f.headEulerAngleY ?? 0).abs();
      if (yaw > 32) {
        return FaceScan(faces: faces.length, share: share, reason: 'turned');
      }
      final rgba = data.buffer.asUint8List();
      final le = f.landmarks[FaceLandmarkType.leftEye]?.position;
      final re = f.landmarks[FaceLandmarkType.rightEye]?.position;
      final Float32List input;
      if (le != null && re != null && (le.x - re.x).abs() > 4) {
        input = alignFace(
          rgba: rgba,
          width: w,
          height: h,
          eyeA: (le.x.toDouble(), le.y.toDouble()),
          eyeB: (re.x.toDouble(), re.y.toDouble()),
        );
      } else {
        final b = f.boundingBox;
        final size = b.width > b.height ? b.width : b.height;
        input = cropFace(
          rgba: rgba,
          width: w,
          height: h,
          left: b.center.dx - size / 2,
          top: b.center.dy - size / 2,
          size: size,
        );
      }
      final emb = await _embed(input);
      return FaceScan(faces: faces.length, embedding: emb, share: share);
    } catch (e) {
      return FaceScan(faces: 0, reason: 'error: $e');
    }
  }

  Future<Float32List> _embed(Float32List face) async {
    // The model runs a batch of 2: the same face twice.
    final n = faceSize * faceSize * 3;
    final batch = Float32List(n * 2)
      ..setAll(0, face)
      ..setAll(n, face);
    final out = Uint8List(2 * embeddingSize * 4);
    await _isolate!.run(batch.buffer.asUint8List(), out);
    final v = out.buffer.asFloat32List(0, embeddingSize);
    return l2normalize(v);
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _detector?.close();
    await _isolate?.close();
    _interpreter?.close();
    _detector = null;
    _isolate = null;
    _interpreter = null;
  }
}
