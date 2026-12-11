import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:physio_app/core/storage/token_storage.dart';
import 'package:physio_app/data/models/care.dart';
import 'package:physio_app/data/models/course.dart';
import 'package:physio_app/data/models/notification.dart';
import 'package:physio_app/data/models/session.dart';
import 'package:physio_app/data/physio_api.dart';

/// Backend giả: trả JSON theo đúng mẫu trong docs/MOBILE_API.md.
class FakeBackend implements HttpClientAdapter {
  FakeBackend(this.handler);
  final (int, Object?) Function(RequestOptions req) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions req,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    requests.add(req);
    final (status, data) = handler(req);
    return ResponseBody.fromString(
      jsonEncode(data),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> me({String role = 'patient'}) => {
  'id': 2,
  'username': '0912345678',
  'full_name': 'Nguyễn Văn An',
  'role': role,
  'is_active': true,
  'created_by_id': 1,
  'created_at': '2026-11-21T06:30:00Z',
};

Map<String, dynamic> sessionJson(int id, {String status = 'completed', List? attempts}) => {
  'id': id,
  'user_id': 2,
  'exercise_id': 1,
  'expected_exercise_code': 'ELK',
  'detected_exercise_code': 'ELK',
  'mode': 'realtime',
  'status': status,
  'score': status == 'completed' ? 92.9 : null,
  'is_correct': true,
  'total_reps': 2,
  'valid_reps': 1,
  'correct_reps': 1,
  'errors_detail': [],
  'duration_seconds': 8.5,
  'video_url': null,
  'error_message': null,
  'notes': 'Tập tốt, giữ lưng thẳng hơn',
  'created_at': '2026-11-21T09:10:00Z',
  'completed_at': '2026-11-21T09:12:00Z',
  'attempts': ?attempts,
};

const attemptOk = {
  'id': 15,
  'session_id': 10,
  'attempt_index': 1,
  'duration_seconds': 4.85,
  'visible_ratio': 0.98,
  'skipped_reason': null,
  'detected_exercise_code': 'ELK',
  'exercise_name': 'ELK',
  'exercise_confidence': 0.97,
  'verdict': 'ĐÚNG',
  'passed': true,
  'score': 92.4,
  'grade': 'Tốt',
  'correctness': 91.0,
  'quality': 95.6,
  'error_type': null,
  'body_part': null,
  'severity': null,
  'error_detail': null,
  'warnings': [],
  'raw_assessment': {},
  'created_at': '2026-11-21T07:00:10Z',
};

final attemptSkipped = <String, dynamic>{
  ...attemptOk,
  'attempt_index': 2,
  'skipped_reason': 'Lần tập quá ngắn (< 3 giây)',
  'verdict': null,
  'passed': null,
  'score': null,
  'grade': null,
};

final attemptWrong = <String, dynamic>{
  ...attemptOk,
  'attempt_index': 3,
  'verdict': 'SAI',
  'passed': false,
  'score': 46.8,
  'grade': 'Chưa đạt',
  'body_part': 'Spine',
  'severity': 'LargeError',
  'error_detail': {
    'description': 'Thân chưa nghiêng đủ',
    'message': 'Sai động tác: Thân chưa nghiêng đủ (70%)',
  },
};

void main() {
  group('refresh token & model v15', refreshTokenTests);

  (PhysioApi, FakeBackend, MemoryTokenStorage) build((int, Object?) Function(RequestOptions) h) {
    final dio = Dio(BaseOptions(baseUrl: 'http://test'));
    final fake = FakeBackend(h);
    dio.httpClientAdapter = fake;
    final tokens = MemoryTokenStorage();
    return (PhysioApi(tokens, dio: dio), fake, tokens);
  }

  test('đăng nhập: lưu token, gửi Bearer, đọc /me', () async {
    final (api, fake, tokens) = build(
      (req) => switch (req.path) {
        '/api/auth/login' => (200, {'access_token': 'tok', 'token_type': 'bearer'}),
        '/api/auth/me' => (200, me()),
        _ => (404, {'detail': 'not found'}),
      },
    );
    final user = await api.login(' 0912345678 ', '123456');
    expect(user.fullName, 'Nguyễn Văn An');
    expect(await tokens.read(), 'tok');
    expect(fake.requests.first.data, {'username': '0912345678', 'password': '123456'});
    expect(fake.requests.last.headers['Authorization'], 'Bearer tok');
  });

  test('tài khoản admin không dùng app bệnh nhân, token bị xoá', () async {
    final (api, _, tokens) = build(
      (req) => switch (req.path) {
        '/api/auth/login' => (200, {'access_token': 'tok'}),
        _ => (200, me(role: 'admin')),
      },
    );
    await expectLater(api.login('admin', 'x'), throwsA(isA<ApiException>()));
    expect(await tokens.read(), isNull);
  });

  test('sai mật khẩu: hiện đúng thông báo của backend', () async {
    final (api, _, _) = build((_) => (401, {'detail': 'Invalid username or password.'}));
    await expectLater(
      api.login('a', 'b'),
      throwsA(
        isA<ApiException>().having((e) => e.message, 'message', 'Invalid username or password.'),
      ),
    );
  });

  test('lịch sử: lấy dư 1 bản ghi để biết còn trang sau, gửi skip/limit/exercise_code', () async {
    final (api, fake, _) = build((req) {
      final skip = req.queryParameters['skip'] as int;
      final limit = req.queryParameters['limit'] as int;
      const total = 5;
      return (200, [for (var i = skip; i < total && i < skip + limit; i++) sessionJson(100 - i)]);
    });
    final p1 = await api.sessions(limit: 2, exerciseCode: 'ELK');
    expect(p1.items.map((s) => s.id), [100, 99]);
    expect(p1.nextCursor, 2);
    expect(fake.requests.last.queryParameters, {'skip': 0, 'limit': 3, 'exercise_code': 'ELK'});

    final p3 = await api.sessions(cursor: 4, limit: 2);
    expect(p3.items.map((s) => s.id), [96]);
    expect(p3.hasMore, isFalse);
  });

  test('chi tiết buổi tập: đọc điểm, nhận xét bác sĩ và kết quả AI từng lần', () async {
    final (api, _, _) = build(
      (_) => (200, sessionJson(10, attempts: [attemptOk, attemptSkipped, attemptWrong])),
    );
    final s = await api.session(10);
    expect(s.exerciseCode, 'ELK');
    expect(s.mode, SessionMode.realtime);
    expect(s.status, SessionStatus.completed);
    expect(s.score, 92.9);
    expect(s.notes, 'Tập tốt, giữ lưng thẳng hơn');
    expect(s.attempts.length, 3);
    expect(s.attempts[0].passed, isTrue);
    expect(s.attempts[1].skipped, isTrue);
    expect(s.attempts[1].summary, contains('quá ngắn'));
    expect(s.attempts[2].passed, isFalse);
    expect(s.attempts[2].description, 'Thân chưa nghiêng đủ');
  });

  test('buổi tập video đang chấm: score null, chưa kết thúc', () async {
    final (api, _, _) = build(
      (_) => (
        200,
        {...sessionJson(11, status: 'processing'), 'mode': 'offline_video', 'completed_at': null},
      ),
    );
    final s = await api.session(11);
    expect(s.mode, SessionMode.offlineVideo);
    expect(s.isFinal, isFalse);
    expect(s.score, isNull);
  });

  test('gửi lần tập đúng định dạng và đọc kết quả attempt', () async {
    final (api, fake, _) = build(
      (_) => (200, {'attempt': attemptWrong, 'session': sessionJson(10)}),
    );
    final a = await api.submitAttempt(
      10,
      const AttemptPayload(
        timestamps: [0, 0.5],
        landmarks: [
          [
            [0.0, 0.0, 0.0, 1.0],
          ],
          [
            [0.0, 0.0, 0.0, 1.0],
          ],
        ],
        expectedExerciseCode: 'ELK',
      ),
    );
    expect(fake.requests.single.path, '/api/sessions/10/attempts');
    expect((fake.requests.single.data as Map)['expected_exercise_code'], 'ELK');
    expect(a.passed, isFalse);
    expect(a.message, startsWith('Sai động tác'));
  });

  test('lịch sử: lọc theo hình thức và trạng thái', () async {
    final (api, fake, _) = build((_) => (200, <Object>[]));
    await api.sessions(mode: SessionMode.offlineVideo, status: SessionStatus.failed);
    expect(fake.requests.single.queryParameters, {
      'skip': 0,
      'limit': 21,
      'mode': 'offline_video',
      'status': 'failed',
    });
  });

  test('chi tiết bài tập theo id', () async {
    final (api, fake, _) = build(
      (_) => (
        200,
        {
          'id': 1,
          'code': 'elk',
          'name': 'ELK - Kéo giãn bên',
          'description': 'Nghiêng thân',
          'guide_url': null,
          'is_active': true,
          'created_at': '2026-11-21T06:30:00Z',
        },
      ),
    );
    final e = await api.exercise(1);
    expect(fake.requests.single.path, '/api/exercises/1');
    expect(e.code, 'ELK');
  });

  test('health: true khi máy chủ trả ok, false khi không kết nối được', () async {
    final (ok, _, _) = build((_) => (200, {'status': 'ok'}));
    expect(await ok.health(), isTrue);
    final (down, _, _) = build((_) => (503, {'detail': 'down'}));
    expect(await down.health(), isFalse);
  });

  test('link xem video MinIO: dùng nguyên link ký sẵn, không gửi token', () async {
    final (api, fake, tokens) = build(
      (_) => (
        200,
        {
          'video_url': 'http://10.0.2.2:9000/physio-videos/videos/user_2/a.mp4?X-Amz-Signature=x',
          'expires_in': 900,
          'storage_backend': 's3',
        },
      ),
    );
    await tokens.write('tok');
    final v = await api.sessionVideo(11);
    expect(fake.requests.single.path, '/api/sessions/11/video-url');
    expect(v.url, startsWith('http://10.0.2.2:9000/physio-videos/'));
    expect(v.headers, isEmpty);
    expect(v.expiresIn, 900);
  });

  test('link xem video lưu trên máy chủ (local): ghép địa chỉ backend và kèm token', () async {
    final (api, _, tokens) = build(
      (_) => (
        200,
        {'video_url': '/api/sessions/11/video', 'expires_in': null, 'storage_backend': 'local'},
      ),
    );
    await tokens.write('tok');
    final v = await api.sessionVideo(11);
    expect(v.url, 'http://test/api/sessions/11/video');
    expect(v.headers, {'Authorization': 'Bearer tok'});
  });

  test(
    'bài tập: ảnh/video hướng dẫn tương đối được ghép địa chỉ backend, đọc lỗi hay gặp',
    () async {
      final (api, _, _) = build(
        (_) => (
          200,
          {
            'id': 2,
            'code': 'ELK',
            'name': 'ELK - Kéo giãn bên',
            'guide_url': '',
            'guide_image_url': '/api/exercises/2/media/image',
            'guide_video_url': null,
            'common_errors': {'Error1': 'Tay đối diện không giữ dọc theo thân'},
            'created_at': '2026-11-21T06:00:00Z',
          },
        ),
      );
      final e = await api.exercise(2);
      expect(e.guideUrl, isNull);
      expect(api.resolveUrl(e.guideImageUrl!), 'http://test/api/exercises/2/media/image');
      expect(e.commonErrors['Error1'], 'Tay đối diện không giữ dọc theo thân');
    },
  );

  final rxJson = {
    'id': 17,
    'patient_id': 2,
    'doctor_id': 3,
    'exercise_id': 2,
    'exercise_code': 'ELK',
    'exercise_name': 'ELK - Kéo giãn bên',
    'guide_url': null,
    'target_reps': 5,
    'sets': 2,
    'rest_seconds': 60,
    'weekdays': [4, 0, 2],
    'start_date': '2026-12-01',
    'end_date': '2026-12-31',
    'pass_score': 50,
    'notes': 'Nghiêng chậm',
    'is_active': true,
    'created_at': '2026-12-01T08:00:00Z',
  };

  test('hồ sơ bệnh án: chưa có hồ sơ thì các trường rỗng', () async {
    final (api, fake, _) = build(
      (_) => (
        200,
        {
          'patient_id': 2,
          'doctor_id': 3,
          'doctor_full_name': 'Trần Thị Lan',
          'diagnosis': null,
          'injury_history': '',
          'treatment_goals': null,
          'safety_notes': null,
        },
      ),
    );
    final p = await api.profile(2);
    expect(fake.requests.single.path, '/api/patients/2/profile');
    expect(p.doctorName, 'Trần Thị Lan');
    expect(p.isEmpty, isTrue);
  });

  test('phác đồ: đọc chỉ tiêu, lịch theo thứ (0 = thứ 2) và thời gian áp dụng', () async {
    final (api, fake, _) = build((_) => (200, [rxJson]));
    final p = (await api.prescriptions(2)).single;
    expect(fake.requests.single.path, '/api/patients/2/prescriptions');
    expect(p.totalReps, 10);
    expect(p.weekdays, [0, 2, 4]);
    expect(weekdaysLabel(p.weekdays), 'T2, T4, T6');
    expect(p.scheduledOn(DateTime(2026, 12, 4)), isTrue); // thứ 6
    expect(p.scheduledOn(DateTime(2026, 12, 5)), isFalse); // thứ 7
    expect(p.scheduledOn(DateTime(2027, 1, 1)), isFalse); // hết hạn
  });

  test('kế hoạch hôm nay: gửi ngày dạng YYYY-MM-DD, đọc tiến độ', () async {
    final (api, fake, _) = build(
      (_) => (
        200,
        [
          {
            'prescription': rxJson,
            'status': 'in_progress',
            'valid_reps': 3,
            'target_total_reps': 10,
          },
        ],
      ),
    );
    final item = (await api.todayPlan(day: DateTime(2026, 12, 4))).single;
    expect(fake.requests.single.path, '/api/prescriptions/me/today');
    expect(fake.requests.single.queryParameters, {'day': '2026-12-04'});
    expect(item.status, PlanStatus.inProgress);
    expect(item.progress, closeTo(0.3, 1e-9));
  });

  test('báo cáo tiến độ: gửi from/to, đọc tổng hợp và số liệu theo ngày', () async {
    final (api, fake, _) = build(
      (_) => (
        200,
        {
          'patient_id': 2,
          'from_date': '2026-12-01',
          'to_date': '2026-12-07',
          'total_sessions': 1,
          'valid_reps': 10,
          'correct_reps': 8,
          'correct_rate_percent': 80.0,
          'average_score': 75.5,
          'scheduled_exercises': 2,
          'completed_exercises': 1,
          'adherence_percent': 50.0,
          'error_types': {'Error1': 2},
          'body_parts': {'LeftArm': 2},
          'severities': {'SmallError': 2},
          'daily': [
            {
              'date': '2026-12-01',
              'sessions': 1,
              'valid_reps': 10,
              'correct_reps': 8,
              'average_score': 75.5,
            },
          ],
        },
      ),
    );
    final r = await api.report(2, from: DateTime(2026, 12, 1), to: DateTime(2026, 12, 7));
    expect(fake.requests.single.path, '/api/patients/2/report');
    expect(fake.requests.single.queryParameters, {'from': '2026-12-01', 'to': '2026-12-07'});
    expect(r.adherencePercent, 50);
    expect(r.daily.single.validReps, 10);
    expect(bodyPartLabel(r.bodyParts.keys.single), 'Tay trái');
    expect(severityLabel('LargeError'), 'Lỗi nặng');
    expect(errorTypeLabel('Error1'), 'Lỗi số 1');
    expect(errorTypeLabel('WrongExercise'), 'Sai bài tập');
  });

  test('mở buổi tập theo phác đồ: chỉ gửi prescription_id, đọc ngưỡng điểm', () async {
    final (api, fake, _) = build(
      (_) => (
        201,
        {...sessionJson(30, status: 'in_progress'), 'prescription_id': 17, 'pass_score': 50},
      ),
    );
    final s = await api.startSession('ELK', prescriptionId: 17);
    expect(fake.requests.single.data, {'prescription_id': 17});
    expect(s.prescriptionId, 17);
    expect(s.passScore, 50);

    final (free, fake2, _) = build((_) => (201, sessionJson(31, status: 'in_progress')));
    final s2 = await free.startSession('ELK');
    expect(fake2.requests.single.data, {'expected_exercise_code': 'ELK'});
    expect(s2.prescriptionId, isNull);
  });
}

void refreshTokenTests() {
  // Backend giả: access token "new" mới hợp lệ, refresh "r1" đổi được một lần.
  (PhysioApi, FakeBackend, MemoryTokenStorage, List<int>) build() {
    final dio = Dio(BaseOptions(baseUrl: 'http://test'));
    var used = false;
    final fake = FakeBackend((req) {
      if (req.path == '/api/auth/refresh') {
        if (used || req.data['refresh_token'] != 'r1') return (401, {'detail': 'revoked'});
        used = true;
        return (200, {'access_token': 'new', 'refresh_token': 'r2', 'expires_in': 1800});
      }
      if (req.path == '/api/auth/logout') return (204, null);
      return req.headers['Authorization'] == 'Bearer new'
          ? (200, me())
          : (401, {'detail': 'expired'});
    });
    dio.httpClientAdapter = fake;
    final tokens = MemoryTokenStorage();
    final kicked = <int>[];
    return (PhysioApi(tokens, dio: dio, onUnauthorized: () => kicked.add(1)), fake, tokens, kicked);
  }

  test('gặp 401: tự làm mới token rồi gửi lại request', () async {
    final (api, _, tokens, kicked) = build();
    await tokens.write('old', refresh: 'r1');
    expect((await api.me()).username, '0912345678');
    expect(await tokens.read(), 'new');
    expect(await tokens.readRefresh(), 'r2');
    expect(kicked, isEmpty);
  });

  test('5 request cùng gặp 401: chỉ gọi refresh đúng 1 lần', () async {
    final (api, fake, tokens, kicked) = build();
    await tokens.write('old', refresh: 'r1');
    final users = await Future.wait([for (var i = 0; i < 5; i++) api.me()]);
    expect(users, hasLength(5));
    expect(fake.requests.where((r) => r.path == '/api/auth/refresh'), hasLength(1));
    expect(kicked, isEmpty);
  });

  test('refresh token hỏng: xoá token và về màn đăng nhập', () async {
    final (api, _, tokens, kicked) = build();
    await tokens.write('old', refresh: 'bad');
    await expectLater(api.me(), throwsA(isA<ApiException>()));
    expect(await tokens.read(), isNull);
    expect(kicked, isNotEmpty);
  });

  test('đăng xuất: gửi refresh token lên server rồi xoá cả hai token', () async {
    final (api, fake, tokens, _) = build();
    await tokens.write('new', refresh: 'r1');
    await api.logout();
    final req = fake.requests.singleWhere((r) => r.path == '/api/auth/logout');
    expect(req.data, {'refresh_token': 'r1'});
    expect(await tokens.read(), isNull);
    expect(await tokens.readRefresh(), isNull);
  });

  test('model v15: đọc lần tập sai bài và số liệu mới của buổi tập', () {
    final s = WorkoutSession.fromJson({
      'id': 42,
      'mode': 'offline_video',
      'status': 'completed',
      'created_at': '2026-12-08T03:00:00Z',
      'expected_exercise_code': 'SAR',
      'score': 71.4,
      'total_reps': 6,
      'valid_reps': 4,
      'correct_reps': 3,
      'wrong_exercise_reps': 1,
      'large_error_reps': 1,
      'needs_attention': false,
      'attempts': [
        {
          'attempt_index': 1,
          'passed': false,
          'score': 0,
          'error_type': 'WrongExercise',
          'detected_exercise_code': 'SFE',
          'error_detail': {'description': 'Tập sai bài: cần tập SAR, nhưng đang tập SFE'},
        },
        {
          'attempt_index': 2,
          'passed': true,
          'score': 90,
          'warnings': ['Nhắc nhở nhẹ: giữ thẳng lưng'],
        },
      ],
    });
    expect(s.wrongExerciseReps, 1);
    expect(s.largeErrorReps, 1);
    expect(s.needsAttention, isFalse);
    expect(s.attempts[0].wrongExercise, isTrue);
    expect(s.attempts[0].detectedExerciseCode, 'SFE');
    expect(s.attempts[0].summary, startsWith('Tập sai bài'));
    expect(s.attempts[1].wrongExercise, isFalse);
    expect(s.attempts[1].gentleReminder, 'Nhắc nhở nhẹ: giữ thẳng lưng');
  });

  group('khoá tập và thông báo', () {
    (PhysioApi, FakeBackend) build((int, Object?) Function(RequestOptions) h) {
      final dio = Dio(BaseOptions(baseUrl: 'http://test'));
      final fake = FakeBackend(h);
      dio.httpClientAdapter = fake;
      return (PhysioApi(MemoryTokenStorage(), dio: dio), fake);
    }

    final courseJson = {
      'id': 4,
      'patient_id': 2,
      'doctor_id': 3,
      'doctor_full_name': 'Nguyễn Thị B',
      'name': 'Phục hồi gối',
      'notes': 'Dừng lại nếu đau tăng',
      'start_date': '2026-12-10',
      'end_date': '2026-12-12',
      'status': 'active',
      'total_days': 3,
      'current_day': 2,
      'total_items': 4,
      'completed_items': 1,
      'missed_items': 1,
      'cancelled_at': null,
      'created_at': '2026-12-09T08:00:00Z',
      'days': [
        {
          'day': 1,
          'date': '2026-12-10',
          'status': 'missed',
          'items': [
            {
              'prescription_id': 21,
              'exercise_id': 2,
              'exercise_code': 'ctk',
              'exercise_name': 'CTK - Che mặt',
              'guide_url': null,
              'guide_image_url': '/api/exercises/2/media/image',
              'guide_video_url': null,
              'target_reps': 3,
              'pass_score': null,
              'notes': null,
              'status': 'missed',
              'valid_reps': 1,
              'sessions': [
                {
                  'id': 40,
                  'status': 'completed',
                  'score': 78.5,
                  'valid_reps': 1,
                  'correct_reps': 1,
                  'needs_attention': false,
                  'review_status': 'reviewed',
                  'review_result': 'needs_retry',
                  'reviewed_at': '2026-12-10T12:00:00Z',
                  'created_at': '2026-12-10T09:00:00Z',
                },
              ],
            },
          ],
        },
        {'day': 2, 'date': '2026-12-11', 'status': 'not_started', 'items': []},
      ],
    };

    test('khoá hiện tại: đọc ngày, trạng thái bài, kết luận bác sĩ; null khi không có khoá', () async {
      var body = <String, dynamic>{...courseJson} as Object?;
      final (api, fake) = build((_) => (200, body));
      final c = (await api.currentCourse())!;
      expect(fake.requests.single.path, '/api/courses/me/current');
      expect(c.currentDay, 2);
      expect(c.today?.date, DateTime(2026, 12, 11));
      expect(c.progress, 0.25);
      final item = c.days.first.items.single;
      expect(item.exerciseCode, 'CTK');
      expect(item.status, CourseItemStatus.missed);
      expect(item.isTrainable, isFalse);
      expect(item.sessions.single.reviewResult, ReviewResult.needsRetry);

      body = null;
      expect(await api.currentCourse(), isNull);
    });

    test('thông báo: đọc danh sách, route theo type, đánh dấu đã đọc', () async {
      final (api, fake) = build(
        (req) => switch (req.path) {
          '/api/notifications' => (200, [
            {
              'id': 12,
              'type': 'session_reviewed',
              'title': 'Bác sĩ đã đánh giá video',
              'body': 'Cần tập lại',
              'data': {'session_id': 40, 'course_id': 4, 'review_result': 'needs_retry'},
              'read_at': null,
              'created_at': '2026-12-10T12:00:00Z',
            },
            {
              'id': 13,
              'type': 'course_assigned',
              'title': 'Khoá mới',
              'body': '',
              'data': {'course_id': 4},
              'read_at': '2026-12-10T13:00:00Z',
              'created_at': '2026-12-10T12:30:00Z',
            },
          ]),
          '/api/notifications/unread-count' => (200, {'count': 1}),
          _ => (200, {'updated': 1}),
        },
      );
      final list = await api.notifications();
      expect(fake.requests.single.queryParameters['unread_only'], false);
      expect(list[0].isRead, isFalse);
      expect(list[0].route, '/session/40');
      expect(list[1].isRead, isTrue);
      expect(list[1].route, '/course/4');
      expect(await api.unreadNotificationCount(), 1);
      await api.markNotificationRead(12);
      await api.markAllNotificationsRead();
      expect(fake.requests.map((r) => '${r.method} ${r.path}').skip(2), [
        'POST /api/notifications/12/read',
        'POST /api/notifications/read-all',
      ]);
    });

    test('buổi tập video: đọc trạng thái bác sĩ đánh giá', () {
      final s = WorkoutSession.fromJson({
        ...sessionJson(7),
        'review_status': 'pending',
        'review_result': null,
      });
      expect(s.reviewStatus, ReviewStatus.pending);
      expect(s.reviewResult, isNull);
      expect(AppNotification.fromJson({
        'id': 1,
        'type': 'daily_reminder',
        'title': 't',
        'body': 'b',
        'data': {},
        'read_at': null,
        'created_at': '2026-12-10T00:00:00Z',
      }).route, '/home');
    });
  });
}
