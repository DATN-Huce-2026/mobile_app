import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';
import '../../../data/models/exercise.dart';
import '../../../data/models/session.dart';
import 'ai_capture.dart';
import 'calibration.dart';
import 'geometry.dart';

enum TrainingPhase { calibrating, countdown, exercising, paused, finished }

/// Có một lần tập đủ dữ liệu để gửi AI chấm. [index] = số thứ tự lần tập.
typedef AttemptReady = void Function(int index, AttemptPayload payload);

/// Một lần tập trong buổi: đã gửi, đang chờ hoặc đã có kết quả AI.
class AttemptEntry {
  AttemptEntry(this.index, this.durationSeconds);
  final int index;
  final double durationSeconds;
  AttemptAssessment? result;
  String? error; // không gửi được (mất mạng...)

  bool get pending => result == null && error == null;
}

/// Điều phối một buổi tập: cân chỉnh → đếm ngược → các lần tập → kết thúc.
///
/// Người tập bấm "Bắt đầu lần tập" / "Xong" cho từng lần. Mỗi lần được cắt
/// từ bộ đệm khung xương, gửi qua [onAttempt] để AI trên backend chấm, kết
/// quả trả về qua [applyAiResult].
class TrainingSession extends ChangeNotifier {
  TrainingSession(this.exercise, {this.onAttempt, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final Exercise exercise;
  final AttemptReady? onAttempt;
  final DateTime Function() _clock;
  final AttemptRecorder recorder = AttemptRecorder();

  TrainingPhase phase = TrainingPhase.calibrating;
  TrainingPhase? _phaseBeforePause;
  CalibrationResult? calibration;
  Landmarks landmarks = const {};
  Size imageSize = Size.zero;
  int countdown = 0;
  String? lastMessage;

  final List<AttemptEntry> attempts = [];
  DateTime? startedAt;
  DateTime? _calibratedSince;
  DateTime? _t0; // mốc thời gian của bộ đệm khung xương
  Timer? _timer;
  double? _attemptStart; // thời điểm bấm "Bắt đầu lần tập"
  bool stoppedForPain = false;

  // FPS
  int _framesThisSecond = 0;
  DateTime _fpsWindow = DateTime.now();
  double fps = 0;

  bool get attemptRunning => _attemptStart != null;

  /// Số giây của lần tập đang ghi.
  double get attemptElapsed =>
      _attemptStart == null ? 0 : (_now() - _attemptStart!).clamp(0, double.infinity);

  /// Lần tập phải đủ dài để backend chấm (cộng thêm phần đứng yên trước/sau).
  bool get canFinishAttempt => attemptElapsed >= AppConfig.minAttemptSeconds - 0.5;

  int get aiPending => attempts.where((a) => a.pending).length;
  int get passedCount => attempts.where((a) => a.result?.passed == true).length;
  int get failedCount => attempts.where((a) => a.result?.passed == false).length;
  AttemptAssessment? get lastAi =>
      attempts.reversed.map((a) => a.result).whereType<AttemptAssessment>().firstOrNull;

  int get elapsedSeconds => startedAt == null ? 0 : _clock().difference(startedAt!).inSeconds;

  double _now() => _t0 == null ? 0 : _clock().difference(_t0!).inMicroseconds / 1e6;

  void onFrame(Landmarks? lms, Size size) {
    if (phase == TrainingPhase.finished || phase == TrainingPhase.paused) return;
    _tickFps();
    imageSize = size;
    landmarks = lms ?? const {};

    // Ghi khung xương từ lúc đếm ngược (người tập đứng yên = phần "chuẩn bị")
    if (_t0 != null) {
      recorder.add(_now(), landmarks.isEmpty ? emptyWorldFrame() : toWorldFrame(landmarks));
    }
    if (phase == TrainingPhase.calibrating) _calibrate();
    _dispatch(recorder.takeReady(exerciseCode: exercise.code));
    notifyListeners();
  }

  void _dispatch(List<(int, AttemptPayload)> ready) {
    for (final (index, payload) in ready) {
      onAttempt?.call(index, payload);
    }
  }

  void _tickFps() {
    _framesThisSecond++;
    final now = DateTime.now();
    final ms = now.difference(_fpsWindow).inMilliseconds;
    if (ms >= 1000) {
      fps = _framesThisSecond * 1000 / ms;
      _framesThisSecond = 0;
      _fpsWindow = now;
    }
  }

  void _calibrate() {
    final result = checkCalibration(landmarks, imageSize);
    calibration = result;
    if (!result.ok) {
      _calibratedSince = null;
      return;
    }
    _calibratedSince ??= _clock();
    if (_clock().difference(_calibratedSince!).inMilliseconds >= AppConfig.calibrationStableMs) {
      _startCountdown();
    }
  }

  /// Bỏ qua cân chỉnh (người tập tự xác nhận).
  void skipCalibration() {
    if (phase == TrainingPhase.calibrating) _startCountdown();
  }

  void _startCountdown() {
    phase = TrainingPhase.countdown;
    countdown = 3;
    _t0 ??= _clock();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      countdown--;
      if (countdown <= 0) {
        t.cancel();
        phase = TrainingPhase.exercising;
        startedAt ??= _clock();
      }
      notifyListeners();
    });
    notifyListeners();
  }

  /// Bắt đầu ghi một lần tập.
  void startAttempt() {
    if (phase != TrainingPhase.exercising || _attemptStart != null) return;
    _attemptStart = _now();
    notifyListeners();
  }

  /// Kết thúc lần tập đang ghi; khung xương sẽ được gửi AI chấm.
  void finishAttempt() {
    final start = _attemptStart;
    if (start == null || !canFinishAttempt) return;
    _attemptStart = null;
    final end = _now();
    final entry = AttemptEntry(attempts.length + 1, end - start);
    attempts.add(entry);
    recorder.mark(entry.index, start, end);
    lastMessage = 'Đã ghi lần tập ${entry.index}, đang chấm...';
    notifyListeners();
  }

  /// Kết quả AI cho lần tập [index].
  void applyAiResult(int index, AttemptAssessment a) {
    final entry = attempts.where((e) => e.index == index).firstOrNull;
    if (entry == null) return;
    entry.result = a;
    lastMessage = 'Lần $index: ${a.summary}';
    notifyListeners();
  }

  /// Không gửi được lần tập [index] (mất mạng, lỗi server...).
  void applyAiError(int index, String message) {
    final entry = attempts.where((e) => e.index == index).firstOrNull;
    if (entry == null) return;
    entry.error = message;
    lastMessage = 'Lần $index chưa được chấm: $message';
    notifyListeners();
  }

  void pause() {
    if (phase == TrainingPhase.paused || phase == TrainingPhase.finished) return;
    _phaseBeforePause = phase;
    phase = TrainingPhase.paused;
    _timer?.cancel();
    notifyListeners();
  }

  void resume() {
    if (phase != TrainingPhase.paused) return;
    final prev = _phaseBeforePause ?? TrainingPhase.calibrating;
    if (prev == TrainingPhase.countdown) {
      _startCountdown();
    } else {
      phase = prev;
    }
    notifyListeners();
  }

  /// Kết thúc buổi tập. [pain]: dừng khẩn cấp vì đau.
  void finish({bool pain = false}) {
    if (phase == TrainingPhase.finished) return;
    _timer?.cancel();
    stoppedForPain = pain;
    // Lần tập đang ghi dở mà đủ dài thì vẫn tính
    if (_attemptStart != null && canFinishAttempt) {
      finishAttempt();
    }
    _attemptStart = null;
    phase = TrainingPhase.finished;
    // Gửi nốt lần tập đã bấm Xong nhưng chưa đủ phần "trở về"
    _dispatch(recorder.flush(exerciseCode: exercise.code));
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
