// Kiểm tra tích hợp với backend thật (bỏ qua nếu không đặt BACKEND_URL):
//   BACKEND_URL=http://127.0.0.1:8001 BACKEND_USER=0912345678 BACKEND_PASS=123456 \
//     flutter test test/backend_integration_test.dart
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:physio_app/data/models/session.dart';
import 'package:physio_app/features/training/engine/ai_capture.dart';
import 'package:physio_app/features/training/engine/geometry.dart';

final _url = Platform.environment['BACKEND_URL'];

/// Động tác ELK ở toạ độ ảnh (pixel) như ML Kit trả về: đứng yên → giơ tay
/// phải qua đầu + nghiêng thân sang trái → trở về. [p] = 0..1 mức động tác.
Landmarks elkPixels(double p) {
  const s = 300.0, ox = 240.0, oy = 420.0;
  final tilt = p * 0.15;
  Lm at(double x, double y, [double z = 0]) {
    // thân trên (y < 0) nghiêng theo p
    final dx = y < -0.05 ? tilt * (-y) : 0.0;
    return Lm(ox + (x + dx) * s, oy + y * s, z: z * s, likelihood: 0.97);
  }

  final a = p * 150 * math.pi / 180; // tay phải từ dọc thân lên qua đầu
  Lm arm(double r) => at(-0.18 - r * math.sin(a), -0.45 + r * math.cos(a));
  return {
    for (final n in blazePoseNames) n: at(0, -0.62, -0.08),
    'leftShoulder': at(0.18, -0.45),
    'rightShoulder': at(-0.18, -0.45),
    'leftElbow': at(0.22, -0.2),
    'leftWrist': at(0.23, 0.02),
    'leftPinky': at(0.23, 0.05),
    'leftIndex': at(0.23, 0.06),
    'leftThumb': at(0.22, 0.04),
    'rightElbow': arm(0.25),
    'rightWrist': arm(0.5),
    'rightPinky': arm(0.55),
    'rightIndex': arm(0.56),
    'rightThumb': arm(0.54),
    'leftHip': at(0.1, 0),
    'rightHip': at(-0.1, 0),
    'leftKnee': at(0.1, 0.45),
    'rightKnee': at(-0.1, 0.45),
    'leftAnkle': at(0.1, 0.85, 0.02),
    'rightAnkle': at(-0.1, 0.85, 0.02),
    'leftHeel': at(0.1, 0.9, 0.06),
    'rightHeel': at(-0.1, 0.9, 0.06),
    'leftFootIndex': at(0.1, 0.92, -0.1),
    'rightFootIndex': at(-0.1, 0.92, -0.1),
  };
}

void main() {
  test('app → backend: lần tập ELK từ toạ độ pixel được model AI chấm', () async {
    final dio = Dio(BaseOptions(baseUrl: _url!, receiveTimeout: const Duration(seconds: 60)));
    final login = await dio.post(
      '/api/auth/login',
      data: {
        'username': Platform.environment['BACKEND_USER'] ?? '0912345678',
        'password': Platform.environment['BACKEND_PASS'] ?? '123456',
      },
    );
    dio.options.headers['Authorization'] = 'Bearer ${login.data['access_token']}';

    final session = await dio.post('/api/sessions', data: {'expected_exercise_code': 'ELK'});
    final id = session.data['id'];

    // Đi đúng đường của app: pixel → toWorldFrame → AttemptRecorder → payload
    final rec = AttemptRecorder();
    for (var i = 0; i <= 6 * 15; i++) {
      final t = i / 15;
      final p = t < 1.5
          ? 0.0
          : (t < 2.7 ? (t - 1.5) / 1.2 : (t < 3.4 ? 1.0 : math.max(0.0, 1 - (t - 3.4) / 1.0)));
      rec.add(t, toWorldFrame(elkPixels(p.toDouble())));
    }
    rec.mark(1, 1.5, 4.4); // rep đếm trên máy: từ lúc giơ tay tới khi trở về
    final payload = rec.takeReady(exerciseCode: 'ELK').single.$2;

    final res = await dio.post('/api/sessions/$id/attempts', data: payload.toJson());
    final ai = AttemptAssessment.fromApi(res.data['attempt']);
    // ignore: avoid_print
    print(
      'AI: verdict=${ai.verdict} passed=${ai.passed} score=${ai.score} '
      'skipped=${ai.skippedReason} warnings=${ai.warnings} '
      'detected=${res.data['attempt']['detected_exercise_code']}',
    );
    expect(ai.skipped, isFalse, reason: ai.skippedReason);
    expect(ai.verdict, isNotNull);
    expect(res.data['attempt']['visible_ratio'], greaterThanOrEqualTo(0.7));

    final done = await dio.post('/api/sessions/$id/complete');
    expect(done.data['status'], 'completed');
  }, skip: _url == null ? 'Đặt BACKEND_URL để chạy test với backend thật' : false);

  test(
    'tập theo phác đồ: buổi tập gắn prescription_id, kế hoạch hôm nay cộng lần hợp lệ',
    () async {
      final dio = Dio(BaseOptions(baseUrl: _url!, receiveTimeout: const Duration(seconds: 60)));
      final login = await dio.post(
        '/api/auth/login',
        data: {
          'username': Platform.environment['BACKEND_USER'] ?? '0912345678',
          'password': Platform.environment['BACKEND_PASS'] ?? '123456',
        },
      );
      dio.options.headers['Authorization'] = 'Bearer ${login.data['access_token']}';

      final plan = (await dio.get('/api/prescriptions/me/today')).data as List;
      final item = plan.cast<Map<String, dynamic>>().firstWhere(
        (i) => i['prescription']['exercise_code'] == 'ELK',
        orElse: () => fail('Cần một phác đồ ELK có lịch hôm nay'),
      );
      final rxId = item['prescription']['id'] as int;
      final before = item['valid_reps'] as int;

      final session = await dio.post('/api/sessions', data: {'prescription_id': rxId});
      expect(session.data['prescription_id'], rxId);
      expect(session.data['expected_exercise_code'], 'ELK');
      final id = session.data['id'];

      final rec = AttemptRecorder();
      for (var i = 0; i <= 6 * 15; i++) {
        final t = i / 15;
        final p = t < 1.5
            ? 0.0
            : (t < 2.7 ? (t - 1.5) / 1.2 : (t < 3.4 ? 1.0 : math.max(0.0, 1 - (t - 3.4) / 1.0)));
        rec.add(t, toWorldFrame(elkPixels(p.toDouble())));
      }
      rec.mark(1, 1.5, 4.4);
      final payload = rec.takeReady(exerciseCode: 'ELK').single.$2;
      final res = await dio.post('/api/sessions/$id/attempts', data: payload.toJson());
      final scored = res.data['attempt']['skipped_reason'] == null;
      await dio.post('/api/sessions/$id/complete');

      final after = ((await dio.get('/api/prescriptions/me/today')).data as List)
          .cast<Map<String, dynamic>>()
          .firstWhere((i) => i['prescription']['id'] == rxId);
      // ignore: avoid_print
      print('valid_reps: $before → ${after['valid_reps']} (status ${after['status']})');
      expect(after['valid_reps'], before + (scored ? 1 : 0));
    },
    skip: _url == null ? 'Đặt BACKEND_URL để chạy test với backend thật' : false,
  );
}
