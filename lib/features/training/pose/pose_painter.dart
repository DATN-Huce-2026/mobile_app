import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../engine/geometry.dart';

const _bones = [
  ['leftShoulder', 'rightShoulder'],
  ['leftShoulder', 'leftElbow'],
  ['leftElbow', 'leftWrist'],
  ['rightShoulder', 'rightElbow'],
  ['rightElbow', 'rightWrist'],
  ['leftShoulder', 'leftHip'],
  ['rightShoulder', 'rightHip'],
  ['leftHip', 'rightHip'],
  ['leftHip', 'leftKnee'],
  ['leftKnee', 'leftAnkle'],
  ['rightHip', 'rightKnee'],
  ['rightKnee', 'rightAnkle'],
  ['leftAnkle', 'leftHeel'],
  ['leftHeel', 'leftFootIndex'],
  ['rightAnkle', 'rightHeel'],
  ['rightHeel', 'rightFootIndex'],
  ['leftWrist', 'leftIndex'],
  ['rightWrist', 'rightIndex'],
];

const _joints = {
  'nose', 'leftShoulder', 'rightShoulder', 'leftElbow', 'rightElbow', 'leftWrist',
  'rightWrist', 'leftHip', 'rightHip', 'leftKnee', 'rightKnee', 'leftAnkle', 'rightAnkle',
  'leftHeel', 'rightHeel', 'leftFootIndex', 'rightFootIndex',
};

/// Vẽ khung xương overlay; khớp vi phạm tô đỏ.
class PosePainter extends CustomPainter {
  PosePainter({
    required this.landmarks,
    required this.imageSize,
    required this.mirror,
    required this.violated,
    required this.tracked,
    this.angle,
    this.angleAt,
    this.minLikelihood = 0.5,
  });

  final Landmarks landmarks;
  final Size imageSize;
  final bool mirror; // camera trước
  final Set<String> violated;
  final Set<String> tracked; // khớp bài tập đang theo dõi
  final double? angle;
  final String? angleAt;
  final double minLikelihood;

  Offset _map(Lm p, Size canvas) {
    // Ảnh được hiển thị kiểu BoxFit.cover
    final scale = (canvas.width / imageSize.width) > (canvas.height / imageSize.height)
        ? canvas.width / imageSize.width
        : canvas.height / imageSize.height;
    final dx = (canvas.width - imageSize.width * scale) / 2;
    final dy = (canvas.height - imageSize.height * scale) / 2;
    final x = p.x * scale + dx;
    return Offset(mirror ? canvas.width - x : x, p.y * scale + dy);
  }

  bool _vis(String n) => (landmarks[n]?.likelihood ?? 0) >= minLikelihood;

  @override
  void paint(Canvas canvas, Size size) {
    if (landmarks.isEmpty || imageSize.isEmpty) return;
    final bone = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    for (final b in _bones) {
      if (!_vis(b[0]) || !_vis(b[1])) continue;
      final bad = violated.contains(b[0]) || violated.contains(b[1]);
      bone.color = bad ? AppColors.danger : AppColors.boneOk.withValues(alpha: 0.9);
      canvas.drawLine(_map(landmarks[b[0]]!, size), _map(landmarks[b[1]]!, size), bone);
    }

    for (final n in _joints) {
      if (!_vis(n)) continue;
      final o = _map(landmarks[n]!, size);
      final bad = violated.contains(n);
      final r = bad ? 10.0 : (tracked.contains(n) ? 7.0 : 5.0);
      canvas.drawCircle(o, r + 2, Paint()..color = Colors.black45);
      canvas.drawCircle(
        o,
        r,
        Paint()
          ..color = bad
              ? AppColors.danger
              : (tracked.contains(n) ? AppColors.warning : AppColors.jointOk),
      );
    }

    if (angle != null && angleAt != null && _vis(angleAt!)) {
      final o = _map(landmarks[angleAt]!, size);
      final tp = TextPainter(
        text: TextSpan(
          text: '${angle!.round()}°',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
            shadows: [Shadow(blurRadius: 4)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, o + const Offset(12, -28));
    }
  }

  @override
  bool shouldRepaint(PosePainter old) => true;
}
