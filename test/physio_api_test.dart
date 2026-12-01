import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:physio_app/core/storage/token_storage.dart';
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
}
