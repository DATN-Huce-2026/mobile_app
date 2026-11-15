import 'dart:math' as math;
import 'dart:ui';

import '../../../core/config/app_config.dart';
import '../../../data/models/exercise.dart';
import 'geometry.dart';

class CalibrationCheck {
  const CalibrationCheck(this.label, this.ok, [this.hint]);
  final String label;
  final bool ok;
  final String? hint; // hướng dẫn khi chưa đạt
}

class CalibrationResult {
  const CalibrationResult(this.checks);
  final List<CalibrationCheck> checks;
  bool get ok => checks.every((c) => c.ok);
  String? get firstHint => checks.where((c) => !c.ok).map((c) => c.hint).firstOrNull;
}

const landmarkVi = {
  'nose': 'đầu',
  'leftShoulder': 'vai trái',
  'rightShoulder': 'vai phải',
  'leftElbow': 'khuỷu trái',
  'rightElbow': 'khuỷu phải',
  'leftWrist': 'cổ tay trái',
  'rightWrist': 'cổ tay phải',
  'leftHip': 'hông trái',
  'rightHip': 'hông phải',
  'leftKnee': 'gối trái',
  'rightKnee': 'gối phải',
  'leftAnkle': 'cổ chân trái',
  'rightAnkle': 'cổ chân phải',
};

/// Kiểm tra vị trí đặt camera: thấy đủ khớp, khoảng cách, căn giữa, hướng đứng.
CalibrationResult checkCalibration(
  Landmarks lms,
  Size imageSize,
  MotionConfig config, {
  double minLikelihood = AppConfig.minLandmarkLikelihood,
}) {
  final needed = config.allLandmarks;
  final missing = needed.where((n) => !isVisible(lms, n, minLikelihood)).toList();
  final checks = <CalibrationCheck>[];

  checks.add(CalibrationCheck(
    'Thấy đủ các khớp cần theo dõi',
    missing.isEmpty,
    missing.isEmpty
        ? null
        : 'Chưa thấy ${missing.take(3).map((e) => landmarkVi[e] ?? e).join(', ')} – lùi ra xa hoặc chỉnh góc camera',
  ));
  if (missing.isNotEmpty || imageSize.isEmpty) return CalibrationResult(checks);

  final pts = [for (final n in {...needed, 'nose'}) if (lms[n] != null) lms[n]!];
  final minX = pts.map((p) => p.x).reduce(math.min), maxX = pts.map((p) => p.x).reduce(math.max);
  final minY = pts.map((p) => p.y).reduce(math.min), maxY = pts.map((p) => p.y).reduce(math.max);

  // Khoảng cách: cơ thể chiếm 40-90% chiều lớn nhất của khung hình
  final bodySpan = math.max((maxY - minY) / imageSize.height, (maxX - minX) / imageSize.width);
  checks.add(CalibrationCheck(
    'Khoảng cách phù hợp',
    bodySpan >= 0.4 && bodySpan <= 0.9,
    bodySpan < 0.4 ? 'Tiến lại gần camera hơn' : 'Lùi ra xa camera hơn',
  ));

  final cx = (minX + maxX) / 2 / imageSize.width;
  final cy = (minY + maxY) / 2 / imageSize.height;
  checks.add(CalibrationCheck(
    'Đứng giữa khung hình',
    cx > 0.25 && cx < 0.75 && cy > 0.2 && cy < 0.8,
    cx <= 0.25 || cx >= 0.75 ? 'Di chuyển vào giữa khung hình' : 'Chỉnh độ cao camera cho cân',
  ));

  // Hướng: tỉ lệ bề rộng vai / chiều dài thân
  final ls = lms['leftShoulder'], rs = lms['rightShoulder'];
  final lh = lms['leftHip'], rh = lms['rightHip'];
  if (ls != null && rs != null && lh != null && rh != null) {
    final torso = distance(midpoint(ls, rs), midpoint(lh, rh));
    final ratio = torso == 0 ? 0 : distance(ls, rs) / torso;
    final wantFront = config.cameraView == CameraView.front;
    checks.add(CalibrationCheck(
      wantFront ? 'Quay mặt về phía camera' : 'Đứng/nằm nghiêng với camera',
      wantFront ? ratio > 0.4 : ratio < 0.45,
      wantFront ? 'Xoay người quay mặt về phía camera' : 'Xoay người nghiêng một bên về phía camera',
    ));
  }
  return CalibrationResult(checks);
}
