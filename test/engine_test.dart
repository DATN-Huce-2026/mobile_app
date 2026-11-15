import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:physio_app/data/models/exercise.dart';
import 'package:physio_app/data/models/plan.dart';
import 'package:physio_app/data/models/session.dart';
import 'package:physio_app/features/training/engine/geometry.dart';
import 'package:physio_app/features/training/engine/motion_analyzer.dart';
import 'package:physio_app/features/training/engine/rep_counter.dart';
import 'package:physio_app/features/training/engine/training_session.dart';

/// Khung xương giả: góc khuỷu tay phải = [elbow] độ (vai-khuỷu-cổ tay).
Landmarks _arm(double elbow) {
  const shoulder = Lm(100, 100);
  const elbowPt = Lm(100, 200);
  final rad = (180 - elbow) * math.pi / 180;
  // cổ tay xoay quanh khuỷu, cách 100px
  final wrist = Lm(100 + 100 * _sin(rad), 200 + 100 * _cos(rad));
  return {'rightShoulder': shoulder, 'rightElbow': elbowPt, 'rightWrist': wrist};
}

double _sin(double x) => math.sin(x);
double _cos(double x) => math.cos(x);

const _motion = MotionConfig(
  primary: [AngleSpec(a: 'rightShoulder', b: 'rightElbow', c: 'rightWrist')],
  startAngle: 170,
  targetAngle: 60,
);

void main() {
  group('geometry', () {
    test('jointAngle vuông góc = 90', () {
      expect(jointAngle(const Lm(0, 0), const Lm(0, 1), const Lm(1, 1)), closeTo(90, 1e-6));
    });
    test('angleToVertical: đoạn thẳng đứng = 0, nằm ngang = 90', () {
      expect(angleToVertical(const Lm(0, 10), const Lm(0, 0)), closeTo(0, 1e-6));
      expect(angleToVertical(const Lm(0, 0), const Lm(10, 0)), closeTo(90, 1e-6));
    });
    test('landmark mờ thì không đo', () {
      final lms = {..._arm(90), 'rightWrist': const Lm(0, 0, likelihood: 0.1)};
      expect(measureAngle(_motion.primary.first, lms, 0.5), isNull);
    });
  });

  group('MotionAnalyzer', () {
    test('progress 0 ở tư thế nghỉ, 1 ở biên độ đích', () {
      final a = MotionAnalyzer(_motion, smoothing: 1);
      expect(a.analyze(_arm(170)).progress, closeTo(0, 0.02));
      expect(a.analyze(_arm(60)).progress, closeTo(1, 0.02));
    });

    test('lỗi tư thế chỉ báo sau đủ số frame liên tiếp', () {
      const cfg = MotionConfig(
        primary: [AngleSpec(a: 'rightShoulder', b: 'rightElbow', c: 'rightWrist')],
        startAngle: 170,
        targetAngle: 60,
        formRules: [
          FormRule(
            id: 'too_bent',
            message: 'Không gập quá',
            angles: [AngleSpec(a: 'rightShoulder', b: 'rightElbow', c: 'rightWrist')],
            min: 45,
          ),
        ],
      );
      final a = MotionAnalyzer(cfg, smoothing: 1, debounceFrames: 3);
      expect(a.analyze(_arm(30)).violations, isEmpty);
      expect(a.analyze(_arm(30)).violations, isEmpty);
      final r = a.analyze(_arm(30));
      expect(r.violatedRuleIds, {'too_bent'});
      expect(r.violatedJoints, contains('rightElbow'));
    });
  });

  group('RepCounter', () {
    final t0 = DateTime(2026);
    DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

    test('đếm rep khi đi hết biên độ rồi trở về', () {
      final c = RepCounter();
      final events = <RepEvent>[];
      var ms = 0;
      for (final p in [0.0, 0.3, 0.6, 1.0, 0.6, 0.1]) {
        final e = c.update(p, p * 100, {}, at(ms += 100));
        if (e != null) events.add(e);
      }
      expect(events.single.kind, RepEventKind.completed);
      expect(events.single.errors, isEmpty);
    });

    test('không đủ biên độ thì không tính rep', () {
      final c = RepCounter();
      final kinds = [
        for (final p in [0.0, 0.4, 0.7, 0.4, 0.1]) c.update(p, null, {}, t0)?.kind,
      ].nonNulls;
      expect(kinds, [RepEventKind.incomplete]);
    });

    test('phải giữ đủ thời gian', () {
      final c = RepCounter(holdSeconds: 2);
      expect(c.update(0.5, null, {}, at(0)), isNull);
      expect(c.update(1.0, null, {}, at(100))?.kind, RepEventKind.holdStarted);
      expect(c.update(0.5, null, {}, at(500))?.kind, RepEventKind.incomplete);
      expect(c.update(0.0, null, {}, at(700)), isNull);

      expect(c.update(0.5, null, {}, at(1000)), isNull);
      expect(c.update(1.0, null, {}, at(1100))?.kind, RepEventKind.holdStarted);
      expect(c.update(1.0, null, {}, at(3200))?.kind, RepEventKind.holdDone);
      expect(c.update(0.0, null, {}, at(3500))?.kind, RepEventKind.completed);
    });

    test('lỗi tư thế trong rep được ghi lại', () {
      final c = RepCounter();
      c.update(0.5, null, {'trunk'}, t0);
      c.update(1.0, null, {}, t0);
      final e = c.update(0.0, null, {}, t0);
      expect(e?.errors, {'trunk'});
    });
  });

  group('TrainingSession', () {
    test('đủ rep các set thì kết thúc và tính điểm', () {
      final item = AssignedExercise(
        id: 'a',
        exercise: const Exercise(
          id: 'e',
          code: 'T',
          name: 'Test',
          bodyRegion: '',
          description: '',
          steps: [],
          motion: _motion,
        ),
        sets: 1,
        reps: 2,
      );
      var now = DateTime(2026);
      final s = TrainingSession(item, speak: (_, {force = false}) {}, clock: () => now);
      s.skipCalibration();
      // bỏ qua đếm ngược 3 giây
      s.phase = TrainingPhase.exercising;
      s.startedAt = now;
      for (var rep = 0; rep < 2; rep++) {
        for (final angle in [170.0, 140.0, 100.0, 60.0, 60.0, 60.0, 60.0, 100.0, 170.0, 170.0, 170.0]) {
          now = now.add(const Duration(milliseconds: 100));
          s.onFrame(_arm(angle), const Size(480, 640));
        }
      }
      expect(s.completedReps, 2);
      expect(s.phase, TrainingPhase.finished);
      final r = s.buildResult();
      expect(r.status, SessionStatus.completed);
      expect(r.score, 100);
      s.dispose();
    });
  });
}
