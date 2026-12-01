import 'dart:math' as math;

import '../../../data/models/session.dart';
import 'geometry.dart';

/// 33 điểm BlazePose theo đúng thứ tự chỉ số của MediaPipe Pose (0..32).
/// Tên trùng PoseLandmarkType của ML Kit.
const blazePoseNames = [
  'nose',
  'leftEyeInner',
  'leftEye',
  'leftEyeOuter',
  'rightEyeInner',
  'rightEye',
  'rightEyeOuter',
  'leftEar',
  'rightEar',
  'leftMouth',
  'rightMouth',
  'leftShoulder',
  'rightShoulder',
  'leftElbow',
  'rightElbow',
  'leftWrist',
  'rightWrist',
  'leftPinky',
  'rightPinky',
  'leftIndex',
  'rightIndex',
  'leftThumb',
  'rightThumb',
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
];

/// Chiều dài thân (giữa vai → giữa hông) của người trưởng thành, dùng để quy đổi ra mét.
const torsoLengthMeters = 0.5;

/// Frame không thấy người: 33 điểm có visibility = 0 (backend coi là frame khuất).
List<List<double>> emptyWorldFrame() => [
  for (var i = 0; i < 33; i++) const [0.0, 0.0, 0.0, 0.0],
];

/// Quy đổi landmark ML Kit (pixel, ảnh gốc chưa lật gương) sang dạng
/// MediaPipe `poseWorldLandmarks`: gốc ở giữa hông, đơn vị ~mét, y hướng xuống,
/// mỗi điểm `[x, y, z, visibility]`.
///
/// Model v11 dùng 12 góc khớp 3D (không phụ thuộc tỉ lệ), nên chỉ cần đúng
/// gốc toạ độ, chiều các trục và tỉ lệ đồng đều giữa 3 trục.
List<List<double>> toWorldFrame(Landmarks lms) {
  final ls = lms['leftShoulder'], rs = lms['rightShoulder'];
  final lh = lms['leftHip'], rh = lms['rightHip'];
  if (ls == null || rs == null || lh == null || rh == null) return emptyWorldFrame();

  final ox = (lh.x + rh.x) / 2, oy = (lh.y + rh.y) / 2;
  final sx = (ls.x + rs.x) / 2, sy = (ls.y + rs.y) / 2;
  final torsoPx = math.sqrt(math.pow(sx - ox, 2) + math.pow(sy - oy, 2));
  if (torsoPx < 1) return emptyWorldFrame();
  final scale = torsoPx / torsoLengthMeters; // pixel trên 1 mét

  double r(double v) => (v * 10000).roundToDouble() / 10000; // gọn payload
  return [
    for (final name in blazePoseNames)
      () {
        final p = lms[name];
        if (p == null) return const [0.0, 0.0, 0.0, 0.0];
        // z của ML Kit cùng gốc (giữa hông) và xấp xỉ cùng tỉ lệ với x
        return [r((p.x - ox) / scale), r((p.y - oy) / scale), r(p.z / scale), r(p.likelihood)];
      }(),
  ];
}

class _Segment {
  _Segment(this.tag, this.start, this.end);
  final int tag; // số thứ tự lần tập
  final double start;
  final double end;
}

/// Giữ bộ đệm khung xương và cắt từng lần tập để gửi AI.
///
/// Backend chấm "1 lần tập hoàn chỉnh" dài 3–60 giây: đứng yên → động tác →
/// trở về. Rep đếm trên máy thường chỉ 1–3 giây nên được nới thêm phần trước
/// ([preRoll]) và sau ([postRoll]), tối thiểu [minDuration] giây.
class AttemptRecorder {
  AttemptRecorder({
    this.preRoll = 1.2,
    this.postRoll = 0.8,
    this.minDuration = 3.3,
    this.maxDuration = 58,
    this.bufferSeconds = 70,
  });

  final double preRoll;
  final double postRoll;
  final double minDuration;
  final double maxDuration;
  final double bufferSeconds;

  final List<double> _times = [];
  final List<List<List<double>>> _frames = [];
  final List<_Segment> _pending = [];

  double? get lastTime => _times.isEmpty ? null : _times.last;
  int get pendingCount => _pending.length;

  void add(double t, List<List<double>> frame) {
    if (_times.isNotEmpty && t <= _times.last) return; // timestamps phải tăng chặt
    _times.add(t);
    _frames.add(frame);
    // Bỏ frame quá cũ, nhưng không bỏ phần đang chờ cắt
    final keepFrom = math.min(
      t - bufferSeconds,
      _pending.isEmpty ? double.infinity : _pending.map((s) => s.start).reduce(math.min),
    );
    var drop = 0;
    while (drop < _times.length - 1 && _times[drop] < keepFrom) {
      drop++;
    }
    if (drop > 0) {
      _times.removeRange(0, drop);
      _frames.removeRange(0, drop);
    }
  }

  /// Đánh dấu một lần tập từ [repStart] đến [repEnd]; cắt khi đủ phần [postRoll].
  void mark(int tag, double repStart, double repEnd) {
    final end = repEnd + postRoll;
    var start = repStart - preRoll;
    if (end - start < minDuration) start = end - minDuration;
    if (end - start > maxDuration) start = end - maxDuration;
    _pending.add(_Segment(tag, start, end));
  }

  /// Các lần tập đã đủ dữ liệu, sẵn sàng gửi.
  List<(int, AttemptPayload)> takeReady({String? exerciseCode}) =>
      _take((s) => lastTime != null && s.end <= lastTime!, exerciseCode);

  /// Cắt ngay mọi lần tập đang chờ (khi kết thúc buổi tập).
  List<(int, AttemptPayload)> flush({String? exerciseCode}) => _take((_) => true, exerciseCode);

  List<(int, AttemptPayload)> _take(bool Function(_Segment) ready, String? code) {
    final out = <(int, AttemptPayload)>[];
    for (final s in _pending.where(ready).toList()) {
      _pending.remove(s);
      final p = _build(s, code);
      if (p != null) out.add((s.tag, p));
    }
    return out;
  }

  AttemptPayload? _build(_Segment s, String? code) {
    if (_times.isEmpty) return null;
    // Cắt sớm (kết thúc buổi tập) thì chưa có đủ phần sau: lùi điểm đầu cho đủ dài
    final end = math.min(s.end, _times.last);
    final start = math.min(s.start, end - minDuration);
    final ts = <double>[];
    final fs = <List<List<double>>>[];
    for (var i = 0; i < _times.length; i++) {
      if (_times[i] >= start && _times[i] <= end) {
        ts.add(_times[i]);
        fs.add(_frames[i]);
      }
    }
    if (ts.length < 2) return null;
    final t0 = ts.first;
    return AttemptPayload(
      timestamps: [for (final t in ts) ((t - t0) * 1000).roundToDouble() / 1000],
      landmarks: fs,
      expectedExerciseCode: code,
    );
  }
}
