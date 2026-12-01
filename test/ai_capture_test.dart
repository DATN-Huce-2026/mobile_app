import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:physio_app/data/models/exercise.dart';
import 'package:physio_app/data/models/session.dart';
import 'package:physio_app/features/training/engine/ai_capture.dart';
import 'package:physio_app/features/training/engine/geometry.dart';
import 'package:physio_app/features/training/engine/training_session.dart';

/// Khung xương đứng thẳng ở toạ độ ảnh (pixel), 300 px ứng với 1 m.
Landmarks standing({double armAngleDeg = 20, double ox = 240, double oy = 400}) {
  const s = 300.0;
  Lm p(double x, double y, [double z = 0]) =>
      Lm(ox + x * s, oy + y * s, z: z * s, likelihood: 0.95);
  final a = armAngleDeg * math.pi / 180;
  return {
    for (final n in blazePoseNames) n: p(0, -0.6),
    'leftShoulder': p(0.18, -0.5), 'rightShoulder': p(-0.18, -0.5),
    'leftElbow': p(0.22, -0.25), 'leftWrist': p(0.23, 0),
    // tay phải dang ra theo góc a so với thân
    'rightElbow': p(-0.18 - 0.25 * math.sin(a), -0.5 + 0.25 * math.cos(a)),
    'rightWrist': p(-0.18 - 0.5 * math.sin(a), -0.5 + 0.5 * math.cos(a)),
    'leftHip': p(0.1, 0), 'rightHip': p(-0.1, 0),
    'leftKnee': p(0.1, 0.45), 'rightKnee': p(-0.1, 0.45),
    'leftAnkle': p(0.1, 0.85), 'rightAnkle': p(-0.1, 0.85),
    'leftFootIndex': p(0.1, 0.92, -0.1), 'rightFootIndex': p(-0.1, 0.92, -0.1),
  };
}

void main() {
  group('toWorldFrame', () {
    test('gốc ở giữa hông, đơn vị ~mét, đúng 33 điểm × 4', () {
      final f = toWorldFrame(standing());
      expect(f.length, 33);
      expect(f.every((p) => p.length == 4), isTrue);
      final lh = f[23], rh = f[24], ls = f[11];
      expect((lh[0] + rh[0]) / 2, closeTo(0, 1e-3));
      expect((lh[1] + rh[1]) / 2, closeTo(0, 1e-3));
      // thân dài 0.5 m (gốc quy ước), vai cao hơn hông nên y âm
      expect(ls[1], closeTo(-0.5, 1e-3));
      expect(ls[0], closeTo(0.18, 1e-3));
      expect(f[31][2], closeTo(-0.1, 1e-3)); // z quy đổi cùng tỉ lệ
      expect(ls[3], closeTo(0.95, 1e-6)); // visibility = likelihood
    });

    test('không phụ thuộc người đứng gần / xa camera', () {
      final near = toWorldFrame(standing());
      // giả lập đứng xa: thu nhỏ quanh một điểm khác
      final far = toWorldFrame({
        for (final e in standing().entries)
          e.key: Lm(
            100 + (e.value.x - 240) / 2,
            150 + (e.value.y - 400) / 2,
            z: e.value.z / 2,
            likelihood: e.value.likelihood,
          ),
      });
      for (var i = 0; i < 33; i++) {
        for (var k = 0; k < 3; k++) {
          expect(far[i][k], closeTo(near[i][k], 1e-3));
        }
      }
    });

    test('không thấy vai/hông thì trả frame khuất (visibility 0)', () {
      final f = toWorldFrame({...standing()}..remove('leftHip'));
      expect(f.every((p) => p[3] == 0), isTrue);
    });
  });

  group('AttemptRecorder', () {
    List<List<double>> frame() => toWorldFrame(standing());

    test('rep ngắn được nới đủ tối thiểu 3.3 giây, timestamps bắt đầu từ 0, tăng chặt', () {
      final r = AttemptRecorder();
      for (var i = 0; i <= 100; i++) {
        r.add(i / 10, frame()); // 10 FPS trong 10 giây
      }
      r.mark(1, 5.0, 6.0); // rep 1 giây
      final ready = r.takeReady();
      expect(ready.length, 1);
      final p = ready.single.$2;
      expect(p.duration, greaterThanOrEqualTo(3.2));
      expect(p.timestamps.first, 0);
      for (var i = 1; i < p.timestamps.length; i++) {
        expect(p.timestamps[i], greaterThan(p.timestamps[i - 1]));
      }
      expect(p.landmarks.first.length, 33);
    });

    test('chờ đủ phần "trở về" mới cắt; kết thúc sớm thì lùi điểm đầu', () {
      final r = AttemptRecorder();
      for (var i = 0; i <= 50; i++) {
        r.add(i / 10, frame());
      }
      r.mark(1, 4.0, 5.0); // cần dữ liệu tới 5.8s, mới có tới 5.0s
      expect(r.takeReady(), isEmpty);
      final flushed = r.flush(exerciseCode: 'ELK');
      expect(flushed.single.$2.duration, greaterThanOrEqualTo(3.2));
      expect(flushed.single.$2.expectedExerciseCode, 'ELK');
    });

    test('timestamps không tăng thì bỏ frame', () {
      final r = AttemptRecorder();
      r.add(1.0, frame());
      r.add(1.0, frame());
      r.add(0.5, frame());
      expect(r.lastTime, 1.0);
    });
  });

  group('TrainingSession + AI', () {
    const elk = Exercise(id: 1, code: 'ELK', name: 'ELK - Kéo giãn bên');

    /// Phiên đã qua cân chỉnh, đang ở pha tập; [frames] đẩy khung xương với tốc độ 15 FPS.
    (TrainingSession, void Function(double)) start(List<(int, AttemptPayload)> sent) {
      var now = DateTime(2026);
      final s = TrainingSession(elk, clock: () => now, onAttempt: (i, p) => sent.add((i, p)));
      s.skipCalibration(); // bắt đầu ghi khung xương từ lúc đếm ngược
      s.phase = TrainingPhase.exercising;
      s.startedAt = now;
      void frames(double seconds) {
        for (var i = 0; i < seconds * 15; i++) {
          now = now.add(const Duration(milliseconds: 67));
          s.onFrame(standing(), const Size(480, 640));
        }
      }

      return (s, frames);
    }

    test('Bắt đầu / Xong gửi lần tập >= 3 giây kèm mã bài, nhận kết quả AI', () {
      final sent = <(int, AttemptPayload)>[];
      final (s, frames) = start(sent);
      frames(1.5);
      s.startAttempt();
      frames(1.0);
      expect(s.canFinishAttempt, isFalse); // chưa đủ dài
      frames(2.0);
      s.finishAttempt();
      frames(1.5); // phần "trở về"
      expect(sent.length, 1);
      expect(sent.single.$1, 1);
      expect(sent.single.$2.duration, greaterThanOrEqualTo(3.2));
      expect(sent.single.$2.expectedExerciseCode, 'ELK');
      expect(s.aiPending, 1);

      s.applyAiResult(
        1,
        const AttemptAssessment(
          index: 1,
          verdict: 'SAI',
          passed: false,
          score: 46.8,
          description: 'Thân chưa nghiêng đủ',
        ),
      );
      expect(s.aiPending, 0);
      expect(s.failedCount, 1);
      expect(s.lastAi?.score, 46.8);
      expect(s.lastMessage, contains('Thân chưa nghiêng đủ'));
      s.dispose();
    });

    test('lỗi gửi được ghi lại, không treo số lần chờ chấm', () {
      final sent = <(int, AttemptPayload)>[];
      final (s, frames) = start(sent);
      s.startAttempt();
      frames(3.5);
      s.finishAttempt();
      frames(1.0);
      s.applyAiError(1, 'Không kết nối được máy chủ');
      expect(s.aiPending, 0);
      expect(s.attempts.single.error, isNotNull);
      s.dispose();
    });

    test('kết thúc buổi tập: lần đang ghi đủ dài vẫn được gửi ngay', () {
      final sent = <(int, AttemptPayload)>[];
      final (s, frames) = start(sent);
      frames(1.0);
      s.startAttempt();
      frames(3.5);
      s.finish(pain: true);
      expect(s.phase, TrainingPhase.finished);
      expect(s.stoppedForPain, isTrue);
      expect(sent.map((e) => e.$1), [1]);
      expect(sent.single.$2.duration, greaterThanOrEqualTo(3.2));
      s.dispose();
    });
  });
}
