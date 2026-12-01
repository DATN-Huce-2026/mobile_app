import 'package:dio/dio.dart';

import '../core/config/app_config.dart';
import '../core/storage/token_storage.dart';
import 'models/exercise.dart';
import 'models/session.dart';
import 'models/user.dart';

/// Gọi backend FastAPI theo docs/MOBILE_API.md. Chỉ gồm các API backend đang có.
class PhysioApi {
  PhysioApi(this._tokens, {Dio? dio, void Function()? onUnauthorized})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: AppConfig.apiBaseUrl,
              connectTimeout: const Duration(seconds: 10),
              // Chấm AI một lần tập / upload video có thể mất vài chục giây
              receiveTimeout: const Duration(seconds: 90),
              sendTimeout: const Duration(seconds: 120),
            ),
          ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _tokens.read();
          if (token != null) options.headers['Authorization'] = 'Bearer $token';
          handler.next(options);
        },
        onError: (e, handler) {
          final isLogin = e.requestOptions.path.endsWith('/api/auth/login');
          if (e.response?.statusCode == 401 && !isLogin) onUnauthorized?.call();
          handler.next(e);
        },
      ),
    );
  }

  final Dio _dio;
  final TokenStorage _tokens;

  Future<T> _call<T>(Future<T> Function() fn) async {
    try {
      return await fn();
    } on DioException catch (e) {
      throw ApiException(messageOf(e), statusCode: e.response?.statusCode);
    }
  }

  /// Thông báo lỗi tiếng Việt từ phản hồi của backend.
  static String messageOf(DioException e) {
    final data = e.response?.data;
    if (data is Map) {
      final detail = data['detail'];
      if (detail is String && detail.isNotEmpty) return detail;
      // Lỗi validate 422 của FastAPI: danh sách {loc, msg}
      if (detail is List && detail.isNotEmpty) {
        return detail.map((d) => d is Map ? d['msg'] : '$d').join('; ');
      }
    }
    return switch (e.type) {
      DioExceptionType.connectionTimeout || DioExceptionType.connectionError =>
        'Không kết nối được máy chủ (${e.requestOptions.baseUrl})',
      DioExceptionType.receiveTimeout || DioExceptionType.sendTimeout => 'Máy chủ phản hồi quá lâu',
      _ => 'Lỗi máy chủ (${e.response?.statusCode ?? '-'})',
    };
  }

  /// Máy chủ còn sống không (GET /health, không cần đăng nhập).
  Future<bool> health() async {
    try {
      final r = await _dio.get('/health');
      return r.data is Map && r.data['status'] == 'ok';
    } on DioException {
      return false;
    }
  }

  // ---------- Tài khoản ----------

  /// Đăng nhập; chỉ tài khoản bệnh nhân được dùng app.
  Future<AppUser> login(String username, String password) => _call(() async {
    final r = await _dio.post(
      '/api/auth/login',
      data: {'username': username.trim(), 'password': password},
    );
    await _tokens.write(r.data['access_token'] as String);
    try {
      final me = await _meOrThrow();
      if (!me.isPatient) {
        throw ApiException(
          'Tài khoản quản trị / bác sĩ không dùng ứng dụng bệnh nhân. '
          'Vui lòng đăng nhập trang quản trị.',
          statusCode: 403,
        );
      }
      return me;
    } catch (_) {
      await _tokens.clear(); // không giữ token của tài khoản không hợp lệ
      rethrow;
    }
  });

  Future<AppUser> _meOrThrow() async =>
      AppUser.fromJson((await _dio.get('/api/auth/me')).data as Map<String, dynamic>);

  Future<AppUser> me() => _call(_meOrThrow);

  Future<bool> hasToken() async => await _tokens.read() != null;

  Future<void> logout() => _tokens.clear();

  // ---------- Bài tập ----------

  Future<List<Exercise>> exercises() => _call(() async {
    final r = await _dio.get('/api/exercises', queryParameters: {'limit': 200});
    return [for (final e in (r.data as List).cast<Map<String, dynamic>>()) Exercise.fromJson(e)];
  });

  Future<Exercise> exercise(int id) => _call(() async {
    final r = await _dio.get('/api/exercises/$id');
    return Exercise.fromJson(r.data as Map<String, dynamic>);
  });

  // ---------- Buổi tập ----------

  /// Lịch sử buổi tập, mới nhất trước. [cursor] = số bản ghi bỏ qua (skip).
  Future<PagedResult<WorkoutSession>> sessions({
    int cursor = 0,
    int limit = 20,
    String? exerciseCode,
    SessionMode? mode,
    SessionStatus? status,
  }) => _call(() async {
    // Lấy dư 1 bản ghi để biết còn trang sau hay không
    final r = await _dio.get(
      '/api/sessions/me',
      queryParameters: {
        'skip': cursor,
        'limit': limit + 1,
        'exercise_code': ?exerciseCode,
        'mode': ?mode?.apiValue,
        'status': ?status?.apiValue,
      },
    );
    final rows = (r.data as List).cast<Map<String, dynamic>>();
    return PagedResult(
      items: [for (final s in rows.take(limit)) WorkoutSession.fromJson(s)],
      nextCursor: rows.length > limit ? cursor + limit : null,
    );
  });

  Future<WorkoutSession> session(int id) => _call(() async {
    final r = await _dio.get('/api/sessions/$id');
    return WorkoutSession.fromJson(r.data as Map<String, dynamic>);
  });

  /// Link xem lại video đã upload (GET /api/sessions/{id}/video-url).
  /// MinIO (s3): link ký sẵn, hết hạn sau [SessionVideo.expiresIn] giây.
  /// Lưu trên máy chủ (local): đường dẫn tương đối, phải kèm token.
  Future<SessionVideo> sessionVideo(int sessionId) => _call(() async {
    final r = await _dio.get('/api/sessions/$sessionId/video-url');
    final j = r.data as Map<String, dynamic>;
    final raw = j['video_url'] as String;
    final isRelative = !raw.startsWith('http');
    final token = isRelative ? await _tokens.read() : null;
    return SessionVideo(
      url: isRelative ? Uri.parse(_dio.options.baseUrl).resolve(raw).toString() : raw,
      headers: {if (token != null) 'Authorization': 'Bearer $token'},
      expiresIn: (j['expires_in'] as num?)?.toInt(),
      storageBackend: j['storage_backend'] as String? ?? 's3',
    );
  });

  /// Mở buổi tập realtime cho bài [exerciseCode].
  Future<WorkoutSession> startSession(String exerciseCode) => _call(() async {
    final r = await _dio.post('/api/sessions', data: {'expected_exercise_code': exerciseCode});
    return WorkoutSession.fromJson(r.data as Map<String, dynamic>);
  });

  /// Gửi một lần tập (chuỗi khung xương), AI chấm và trả kết quả ngay.
  Future<AttemptAssessment> submitAttempt(int sessionId, AttemptPayload payload) => _call(() async {
    final r = await _dio.post('/api/sessions/$sessionId/attempts', data: payload.toJson());
    return AttemptAssessment.fromApi(r.data['attempt'] as Map<String, dynamic>);
  });

  Future<WorkoutSession> completeSession(int sessionId) => _call(() async {
    final r = await _dio.post('/api/sessions/$sessionId/complete');
    return WorkoutSession.fromJson(r.data as Map<String, dynamic>);
  });

  /// Upload video một lần tập của bài [exerciseCode]; server chấm ngầm (`status = processing`).
  Future<WorkoutSession> uploadVideo(
    String filePath, {
    required String exerciseCode,
    void Function(double progress)? onProgress,
  }) => _call(() async {
    final form = FormData.fromMap({
      'file': await MultipartFile.fromFile(filePath),
      'expected_exercise_code': exerciseCode,
    });
    final r = await _dio.post(
      '/api/sessions/video',
      data: form,
      onSendProgress: (sent, total) {
        if (total > 0) onProgress?.call(sent / total);
      },
    );
    return WorkoutSession.fromJson(r.data as Map<String, dynamic>);
  });
}

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}
