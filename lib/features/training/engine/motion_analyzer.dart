import '../../../core/config/app_config.dart';
import '../../../data/models/exercise.dart';
import 'geometry.dart';

class FormViolation {
  const FormViolation(this.rule, this.joints, this.value);
  final FormRule rule;
  final Set<String> joints; // khớp tô đỏ
  final double value;
}

class FrameAnalysis {
  const FrameAnalysis({
    required this.angle,
    required this.progress,
    required this.violations,
  });

  static const empty = FrameAnalysis(angle: null, progress: 0, violations: []);

  final double? angle; // góc chính đã làm mượt
  final double progress; // 0 = tư thế nghỉ, 1 = đạt biên độ
  final List<FormViolation> violations;

  Set<String> get violatedJoints => {for (final v in violations) ...v.joints};
  Set<String> get violatedRuleIds => {for (final v in violations) v.rule.id};
}

/// Tính góc chính, tiến độ biên độ và lỗi tư thế cho từng frame.
class MotionAnalyzer {
  MotionAnalyzer(
    this.config, {
    this.minLikelihood = AppConfig.minLandmarkLikelihood,
    this.smoothing = AppConfig.angleSmoothing,
    this.debounceFrames = 3,
  });

  final MotionConfig config;
  final double minLikelihood;
  final double smoothing;
  final int debounceFrames; // số frame liên tiếp mới tính là lỗi

  double? _smoothed;
  final Map<String, int> _violationStreak = {};

  void reset() {
    _smoothed = null;
    _violationStreak.clear();
  }

  double progressOf(double angle) {
    final span = config.targetAngle - config.startAngle;
    if (span == 0) return 0;
    return ((angle - config.startAngle) / span).clamp(-0.5, 1.5);
  }

  FrameAnalysis analyze(Landmarks lms) {
    final values = [
      for (final spec in config.primary) measureAngle(spec, lms, minLikelihood),
    ].whereType<double>().toList();

    double? angle;
    if (values.isNotEmpty) {
      final raw = values.reduce((a, b) => a + b) / values.length;
      _smoothed = _smoothed == null ? raw : smoothing * raw + (1 - smoothing) * _smoothed!;
      angle = _smoothed;
    }

    final violations = <FormViolation>[];
    for (final rule in config.formRules) {
      FormViolation? hit;
      for (final spec in rule.angles) {
        final v = measureAngle(spec, lms, minLikelihood);
        if (v == null) continue;
        final bad = (rule.min != null && v < rule.min!) || (rule.max != null && v > rule.max!);
        if (bad) {
          final joints = {spec.b, if (spec.c == null) spec.a};
          hit = hit == null
              ? FormViolation(rule, joints, v)
              : FormViolation(rule, {...hit.joints, ...joints}, v);
        }
      }
      final streak = hit == null ? 0 : (_violationStreak[rule.id] ?? 0) + 1;
      _violationStreak[rule.id] = streak;
      if (hit != null && streak >= debounceFrames) violations.add(hit);
    }

    return FrameAnalysis(
      angle: angle,
      progress: angle == null ? 0 : progressOf(angle),
      violations: violations,
    );
  }
}
