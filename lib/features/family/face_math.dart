import 'dart:math' as math;
import 'dart:typed_data';

/// Face recognition maths (roadmap step 5), pure Dart so it is unit-tested.
/// MobileFaceNet takes a 112×112 RGB face aligned like ArcFace: the eyes at
/// fixed places; values (p − 127.5) / 128. It returns a 192-number
/// embedding; two pictures of one person have a high cosine similarity.
/// Checked offline with the bundled model on press photos: same person
/// 0.59–0.99 (eye-aligned 0.89+), different people at most 0.24.
const faceSize = 112;
const embeddingSize = 192;

/// ArcFace template eye centres (left = smaller x in the picture).
const templateLeftEye = (38.2946, 51.6963);
const templateRightEye = (73.5318, 51.5014);

/// A point in picture pixels.
typedef Pt = (double, double);

/// Bilinear sample of channel [c] of an RGBA picture; outside = mid grey.
double _sample(Uint8List rgba, int w, int h, double x, double y, int c) {
  if (x < 0 || y < 0 || x > w - 1 || y > h - 1) return 127.5;
  final x0 = x.floor(), y0 = y.floor();
  final x1 = math.min(x0 + 1, w - 1), y1 = math.min(y0 + 1, h - 1);
  final fx = x - x0, fy = y - y0;
  double p(int xx, int yy) => rgba[(yy * w + xx) * 4 + c].toDouble();
  final top = p(x0, y0) * (1 - fx) + p(x1, y0) * fx;
  final bot = p(x0, y1) * (1 - fx) + p(x1, y1) * fx;
  return top * (1 - fy) + bot * fy;
}

/// The similarity transform (rotation + scale + shift) that puts [a] on
/// [ta] and [b] on [tb]; returns the inverse map (template → picture) as
/// (cos·s, sin·s, tx, ty) so x = c·u − s·v + tx, y = s·u + c·v + ty.
(double, double, double, double) _inverseMap(Pt a, Pt b, Pt ta, Pt tb) {
  // Template vector and picture vector.
  final tvx = tb.$1 - ta.$1, tvy = tb.$2 - ta.$2;
  final pvx = b.$1 - a.$1, pvy = b.$2 - a.$2;
  final tl = math.sqrt(tvx * tvx + tvy * tvy);
  final pl = math.sqrt(pvx * pvx + pvy * pvy);
  final scale = pl / tl; // template unit → picture pixels
  final ang = math.atan2(pvy, pvx) - math.atan2(tvy, tvx);
  final c = scale * math.cos(ang), s = scale * math.sin(ang);
  final tx = a.$1 - (c * ta.$1 - s * ta.$2);
  final ty = a.$2 - (s * ta.$1 + c * ta.$2);
  return (c, s, tx, ty);
}

/// Where template point (u, v) lands in the picture for eyes [l], [r]
/// (exposed for tests).
Pt templateToPicture(Pt l, Pt r, double u, double v) {
  final (c, s, tx, ty) = _inverseMap(l, r, templateLeftEye, templateRightEye);
  return (c * u - s * v + tx, s * u + c * v + ty);
}

/// The model input for one face: eyes [eyeA] / [eyeB] (any order) in an
/// RGBA picture [width]×[height]. 112×112×3 floats, (p − 127.5) / 128.
Float32List alignFace({
  required Uint8List rgba,
  required int width,
  required int height,
  required Pt eyeA,
  required Pt eyeB,
}) {
  final l = eyeA.$1 <= eyeB.$1 ? eyeA : eyeB;
  final r = identical(l, eyeA) ? eyeB : eyeA;
  final (c, s, tx, ty) = _inverseMap(l, r, templateLeftEye, templateRightEye);
  final out = Float32List(faceSize * faceSize * 3);
  var o = 0;
  for (var v = 0; v < faceSize; v++) {
    for (var u = 0; u < faceSize; u++) {
      final x = c * u - s * v + tx;
      final y = s * u + c * v + ty;
      for (var ch = 0; ch < 3; ch++) {
        out[o++] = (_sample(rgba, width, height, x, y, ch) - 127.5) / 128;
      }
    }
  }
  return out;
}

/// Fallback without eyes: the face box ([left], [top], [size] square),
/// resized to 112×112.
Float32List cropFace({
  required Uint8List rgba,
  required int width,
  required int height,
  required double left,
  required double top,
  required double size,
}) {
  final out = Float32List(faceSize * faceSize * 3);
  final k = size / faceSize;
  var o = 0;
  for (var v = 0; v < faceSize; v++) {
    for (var u = 0; u < faceSize; u++) {
      final x = left + (u + 0.5) * k - 0.5;
      final y = top + (v + 0.5) * k - 0.5;
      for (var ch = 0; ch < 3; ch++) {
        out[o++] = (_sample(rgba, width, height, x, y, ch) - 127.5) / 128;
      }
    }
  }
  return out;
}

/// Unit length copy of [v].
Float32List l2normalize(List<double> v) {
  var n = 0.0;
  for (final x in v) {
    n += x * x;
  }
  n = math.sqrt(n);
  final out = Float32List(v.length);
  if (n == 0) return out;
  for (var i = 0; i < v.length; i++) {
    out[i] = v[i] / n;
  }
  return out;
}

/// Cosine similarity of two unit vectors (−1…1).
double cosine(List<double> a, List<double> b) {
  final n = math.min(a.length, b.length);
  var d = 0.0;
  for (var i = 0; i < n; i++) {
    d += a[i] * b[i];
  }
  return d;
}

/// Who a face belongs to.
class FaceMatch {
  const FaceMatch(this.id, this.score, this.second);
  final String id;
  final double score;

  /// Best score of anybody else (−1 when nobody else is known).
  final double second;
}

/// The best person for [emb] among [people] (id → unit samples). A match
/// needs [threshold] and to beat the next person by [margin], otherwise
/// null ("I don't know you").
FaceMatch? bestMatch(
  List<double> emb,
  Map<String, List<List<double>>> people, {
  double threshold = 0.55,
  double margin = 0.06,
}) {
  String? best;
  var bs = -2.0, second = -1.0;
  for (final e in people.entries) {
    var s = -2.0;
    for (final sample in e.value) {
      final c = cosine(emb, sample);
      if (c > s) s = c;
    }
    if (s > bs) {
      second = math.max(second, bs);
      bs = s;
      best = e.key;
    } else if (s > second) {
      second = s;
    }
  }
  if (best == null || bs < threshold || bs - second < margin) return null;
  return FaceMatch(best, bs, second < -1 ? -1 : second);
}

Uint8List embeddingToBytes(Float32List e) =>
    e.buffer.asUint8List(e.offsetInBytes, e.lengthInBytes);

Float32List embeddingFromBytes(List<int> b) {
  final bytes = Uint8List.fromList(b);
  return bytes.buffer.asFloat32List(0, bytes.length ~/ 4);
}
