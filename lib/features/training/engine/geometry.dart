/// Một landmark ở toạ độ ảnh đã xoay thẳng (pixel), như ML Kit trả về.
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
