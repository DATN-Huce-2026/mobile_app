import 'dart:math' as math;

import '../../../data/models/exercise.dart';

/// Một landmark ở toạ độ ảnh đã xoay thẳng (pixel).
class Lm {
  const Lm(this.x, this.y, {this.z = 0, this.likelihood = 1});
  final double x;
  final double y;
  final double z;
  final double likelihood;
}

typedef Landmarks = Map<String, Lm>;

bool isVisible(Landmarks lms, String name, double minLikelihood) {
  final p = lms[name];
  return p != null && p.likelihood >= minLikelihood;
}

/// Góc (độ) theo [spec]; null nếu thiếu landmark.
double? measureAngle(AngleSpec spec, Landmarks lms, double minLikelihood) {
  for (final n in spec.landmarks) {
    if (!isVisible(lms, n, minLikelihood)) return null;
  }
  final a = lms[spec.a]!;
  final b = lms[spec.b]!;
  if (spec.c == null) return angleToVertical(a, b);
  return jointAngle(a, b, lms[spec.c]!);
}

/// Góc tại đỉnh [b] tạo bởi b→a và b→c, trong [0, 180].
double jointAngle(Lm a, Lm b, Lm c) {
  final v1x = a.x - b.x, v1y = a.y - b.y;
  final v2x = c.x - b.x, v2y = c.y - b.y;
  final n1 = math.sqrt(v1x * v1x + v1y * v1y);
  final n2 = math.sqrt(v2x * v2x + v2y * v2y);
  if (n1 == 0 || n2 == 0) return 0;
  final cos = ((v1x * v2x + v1y * v2y) / (n1 * n2)).clamp(-1.0, 1.0);
  return math.acos(cos) * 180 / math.pi;
}

/// Góc giữa đoạn a→b và trục thẳng đứng hướng lên (0 = thẳng đứng).
double angleToVertical(Lm a, Lm b) {
  final dx = b.x - a.x, dy = b.y - a.y;
  final n = math.sqrt(dx * dx + dy * dy);
  if (n == 0) return 0;
  // Trục y ảnh hướng xuống nên vector lên là (0, -1)
  final cos = (-dy / n).clamp(-1.0, 1.0);
  return math.acos(cos) * 180 / math.pi;
}

double distance(Lm a, Lm b) => math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));

Lm midpoint(Lm a, Lm b) =>
    Lm((a.x + b.x) / 2, (a.y + b.y) / 2, likelihood: math.min(a.likelihood, b.likelihood));
