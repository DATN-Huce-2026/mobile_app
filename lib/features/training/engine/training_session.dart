import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';
import '../../../data/models/plan.dart';
import '../../../data/models/session.dart';
import 'calibration.dart';
import 'geometry.dart';
import 'motion_analyzer.dart';
import 'rep_counter.dart';

enum TrainingPhase { calibrating, countdown, exercising, resting, paused, finished }

/// Callback phát giọng nói; [force] bỏ qua cooldown (dùng cho đếm số).
typedef Speak = void Function(String text, {bool force});

/// Điều phối một buổi tập: cân chỉnh → đếm ngược → tập/nghỉ theo set → kết thúc.
class TrainingSession extends ChangeNotifier {
  TrainingSession(this.assignment, {required this.speak, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now,
        analyzer = MotionAnalyzer(assignment.exercise.motion),
        counter = RepCounter(holdSeconds: assignment.holdSeconds);

  final AssignedExercise assignment;
  final Speak speak;
  final DateTime Function() _clock;
  final MotionAnalyzer analyzer;
  final RepCounter counter;

  TrainingPhase phase = TrainingPhase.calibrating;
  TrainingPhase? _phaseBeforePause;
  CalibrationResult? calibration;
  FrameAnalysis analysis = FrameAnalysis.empty;
  Landmarks landmarks = const {};
  Size imageSize = Size.zero;

  int currentSet = 1;
  int repsInSet = 0;
  int countdown = 0;
  int restRemaining = 0;
  String? lastMessage;
  bool lastRepCorrect = true;

  final List<RepRecord> reps = [];
  final Map<String, int> errorCounts = {};
  int incompleteReps = 0;
  DateTime? startedAt;
  DateTime? _calibratedSince;
  Timer? _timer;
  PainEvent? painEvent;

  // FPS
  int _framesThisSecond = 0;
  DateTime _fpsWindow = DateTime.now();
  double fps = 0;
  final List<double> _fpsSamples = [];

  PoseRecording? recording;

  int get completedReps => reps.length;
  int get correctReps => reps.where((r) => r.correct).length;
  int get elapsedSeconds =>
      startedAt == null ? 0 : _clock().difference(startedAt!).inSeconds;
  bool get isActive =>
      phase == TrainingPhase.exercising || phase == TrainingPhase.resting;

  /// Có cần xử lý frame này không (giảm tải khi nghỉ để tiết kiệm pin).
  bool get lowPowerMode => phase == TrainingPhase.resting || phase == TrainingPhase.paused;

  void onFrame(Landmarks? lms, Size size) {
    if (phase == TrainingPhase.finished || phase == TrainingPhase.paused) return;
    _tickFps();
    imageSize = size;
    landmarks = lms ?? const {};

    switch (phase) {
      case TrainingPhase.calibrating:
        _calibrate();
      case TrainingPhase.exercising:
        _exercise();
      case TrainingPhase.countdown:
      case TrainingPhase.resting:
        analysis = landmarks.isEmpty ? FrameAnalysis.empty : analyzer.analyze(landmarks);
      default:
        break;
    }
    notifyListeners();
  }

  void _tickFps() {
    _framesThisSecond++;
    final now = DateTime.now();
    final ms = now.difference(_fpsWindow).inMilliseconds;
    if (ms >= 1000) {
      fps = _framesThisSecond * 1000 / ms;
      if (phase == TrainingPhase.exercising) _fpsSamples.add(fps);
      _framesThisSecond = 0;
      _fpsWindow = now;
    }
  }

  void _calibrate() {
    final result = checkCalibration(landmarks, imageSize, assignment.exercise.motion);
    final hintChanged = result.firstHint != calibration?.firstHint;
    calibration = result;
    if (!result.ok) {
      _calibratedSince = null;
      if (hintChanged && result.firstHint != null) speak(result.firstHint!);
      return;
    }
    _calibratedSince ??= _clock();
    if (_clock().difference(_calibratedSince!).inMilliseconds >= AppConfig.calibrationStableMs) {
      _startCountdown();
    }
  }

  /// Bỏ qua cân chỉnh (bệnh nhân tự xác nhận).
  void skipCalibration() {
    if (phase == TrainingPhase.calibrating) _startCountdown();
  }

  void _startCountdown() {
    phase = TrainingPhase.countdown;
    countdown = 3;
    speak('Vị trí tốt. Bắt đầu sau 3 giây', force: true);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      countdown--;
      if (countdown <= 0) {
        t.cancel();
        _beginExercise();
      }
      notifyListeners();
    });
    notifyListeners();
  }

  void _beginExercise() {
    phase = TrainingPhase.exercising;
    startedAt ??= _clock();
    analyzer.reset();
    counter.reset();
    speak('Bắt đầu hiệp $currentSet', force: true);
  }

  void _exercise() {
    if (landmarks.isEmpty) {
      analysis = FrameAnalysis.empty;
      return;
    }
    analysis = analyzer.analyze(landmarks);
    final angle = analysis.angle;
    if (angle == null) return;

    final violations = analysis.violatedRuleIds;
    if (violations.isNotEmpty) {
      final msg = analysis.violations.first.rule.message;
      lastMessage = msg;
      speak(msg);
    }

    final now = _clock();
    final event = counter.update(analysis.progress, angle, violations, now);
    if (event == null) return;
    switch (event.kind) {
      case RepEventKind.holdStarted:
        speak('Giữ ${assignment.holdSeconds} giây', force: true);
      case RepEventKind.holdDone:
        speak('Tốt, trở về', force: true);
      case RepEventKind.incomplete:
        incompleteReps++;
        lastRepCorrect = false;
        lastMessage = event.reason;
        speak(event.reason ?? 'Chưa đạt', force: true);
      case RepEventKind.completed:
        _onRepCompleted(event);
    }
  }

  void _onRepCompleted(RepEvent e) {
    final correct = e.errors.isEmpty;
    repsInSet++;
    lastRepCorrect = correct;
    for (final id in e.errors) {
      errorCounts[id] = (errorCounts[id] ?? 0) + 1;
    }
    reps.add(RepRecord(
      index: reps.length + 1,
      set: currentSet,
      peakAngle: double.parse((e.peakAngle ?? 0).toStringAsFixed(1)),
      correct: correct,
      errors: e.errors.toList(),
      durationMs: e.durationMs,
    ));
    lastMessage = correct ? 'Rep $repsInSet đạt chuẩn' : 'Rep $repsInSet có lỗi tư thế';
    speak('$repsInSet', force: true);

    if (repsInSet >= assignment.reps) {
      if (currentSet >= assignment.sets) {
        finish(SessionStatus.completed);
      } else {
        _startRest();
      }
    }
  }

  void _startRest() {
    phase = TrainingPhase.resting;
    restRemaining = assignment.restSeconds;
    speak('Hoàn thành hiệp $currentSet. Nghỉ $restRemaining giây', force: true);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      restRemaining--;
      if (restRemaining == 3) speak('Chuẩn bị', force: true);
      if (restRemaining <= 0) {
        t.cancel();
        currentSet++;
        repsInSet = 0;
        _beginExercise();
      }
      notifyListeners();
    });
  }

  /// Bỏ qua thời gian nghỉ.
  void skipRest() {
    if (phase != TrainingPhase.resting) return;
    _timer?.cancel();
    currentSet++;
    repsInSet = 0;
    _beginExercise();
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
    switch (prev) {
      case TrainingPhase.resting:
        _startRest(); // đếm lại thời gian nghỉ
      case TrainingPhase.countdown:
        _startCountdown();
      default:
        phase = prev;
        counter.reset();
    }
    notifyListeners();
  }

  /// Dừng khẩn cấp vì đau: ghi lại trạng thái tại thời điểm bấm.
  void recordPain({required int painLevel, String? bodyArea, String? note}) {
    painEvent = PainEvent(
      at: _clock(),
      elapsedSeconds: elapsedSeconds,
      set: currentSet,
      rep: repsInSet + 1,
      painLevel: painLevel,
      bodyArea: bodyArea,
      note: note,
      currentAngle: analysis.angle == null
          ? null
          : double.parse(analysis.angle!.toStringAsFixed(1)),
      activeErrors: analysis.violatedRuleIds.toList(),
      phase: (_phaseBeforePause ?? phase).name,
    );
    finish(SessionStatus.painStopped);
  }

  SessionStatus? status;

  void finish(SessionStatus s) {
    if (phase == TrainingPhase.finished) return;
    _timer?.cancel();
    status = s;
    phase = TrainingPhase.finished;
    if (s == SessionStatus.completed) speak('Chúc mừng, bạn đã hoàn thành bài tập', force: true);
    notifyListeners();
  }

  double get score {
    final target = assignment.totalReps;
    if (target == 0) return 0;
    final completion = (completedReps / target).clamp(0.0, 1.0);
    final accuracy = completedReps == 0 ? 0.0 : correctReps / completedReps;
    return double.parse((100 * (0.6 * completion + 0.4 * accuracy)).toStringAsFixed(1));
  }

  SessionResult buildResult() {
    final ex = assignment.exercise;
    return SessionResult(
      id: '',
      assignmentId: assignment.id,
      exerciseId: ex.id,
      exerciseName: ex.name,
      startedAt: startedAt ?? _clock(),
      durationSeconds: elapsedSeconds,
      targetSets: assignment.sets,
      targetReps: assignment.totalReps,
      completedReps: completedReps,
      correctReps: correctReps,
      incompleteReps: incompleteReps,
      score: score,
      status: status ?? SessionStatus.stopped,
      reps: List.of(reps),
      errorCounts: Map.of(errorCounts),
      errorMessages: {for (final r in ex.motion.formRules) r.id: r.message},
      painEvent: painEvent,
      avgFps: _fpsSamples.isEmpty
          ? null
          : double.parse(
              (_fpsSamples.reduce((a, b) => a + b) / _fpsSamples.length).toStringAsFixed(1)),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
