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
  'nose',
  'leftShoulder',
  'rightShoulder',
  'leftElbow',
  'rightElbow',
  'leftWrist',
  'rightWrist',
  'leftHip',
  'rightHip',
  'leftKnee',
  'rightKnee',
  'leftAnkle',
  'rightAnkle',
  'leftHeel',
  'rightHeel',
  'leftFootIndex',
  'rightFootIndex',
};

/// Vẽ khung xương overlay; khớp vi phạm tô đỏ.
/// Vẽ khung xương overlay lên hình camera.
class PosePainter extends CustomPainter {
  PosePainter({
    required this.landmarks,
    required this.imageSize,
    required this.mirror,
    this.minLikelihood = 0.5,
  });

  final Landmarks landmarks;
  final Size imageSize;
  final bool mirror; // camera trước: lật phần hiển thị (dữ liệu gửi AI vẫn là ảnh gốc)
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
      ..strokeCap = StrokeCap.round
      ..color = AppColors.boneOk.withValues(alpha: 0.9);

    for (final b in _bones) {
      if (!_vis(b[0]) || !_vis(b[1])) continue;
      canvas.drawLine(_map(landmarks[b[0]]!, size), _map(landmarks[b[1]]!, size), bone);
    }

    final shadow = Paint()..color = Colors.black45;
    final joint = Paint()..color = AppColors.jointOk;
    for (final n in _joints) {
      if (!_vis(n)) continue;
      final o = _map(landmarks[n]!, size);
      canvas.drawCircle(o, 7, shadow);
      canvas.drawCircle(o, 5, joint);
    }
  }

  @override
  bool shouldRepaint(PosePainter old) => true;
}
