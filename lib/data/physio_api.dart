import 'package:dio/dio.dart';

import '../core/config/server_config.dart';
import '../core/storage/token_storage.dart';
import 'models/care.dart';
import 'models/course.dart';
import 'models/exercise.dart';
import 'models/notification.dart';
import 'models/session.dart';
import 'models/user.dart';

/// Gọi backend FastAPI theo docs/MOBILE_API.md. Chỉ gồm các API backend đang có.
class PhysioApi {
  PhysioApi(this._tokens, {Dio? dio, void Function()? onUnauthorized})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: ServerConfig.current,
              connectTimeout: const Duration(seconds: 10),
              // Tải dữ liệu thường: mạng treo thì báo lỗi sớm
              receiveTimeout: const Duration(seconds: 20),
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
        onError: (e, handler) async {
          final req = e.requestOptions;
          if (e.response?.statusCode != 401 ||
              _isAuthCall(req.path) ||
              req.extra['retried'] == true) {
            return handler.next(e);
          }
          // Access token hết hạn: làm mới một lần rồi gửi lại request
          if (await _refreshOnce(req.headers['Authorization'] as String?)) {
            try {
              req.extra['retried'] = true;
              if (req.data is FormData) req.data = (req.data as FormData).clone();
              final token = await _tokens.read();
              req.headers['Authorization'] = 'Bearer $token';
              return handler.resolve(await _dio.fetch(req));
            } on DioException catch (e2) {
              return handler.next(e2);
            }
          }
          // Mất mạng lúc làm mới thì giữ phiên; token đã bị xoá thì về màn đăng nhập
          if (await _tokens.readRefresh() == null) onUnauthorized?.call();
          handler.next(e);
        },
      ),
    );
  }

  final Dio _dio;
  final TokenStorage _tokens;

  String get baseUrl => _dio.options.baseUrl;

  /// Đổi máy chủ (màn đăng nhập), áp dụng ngay cho mọi request sau.
  set baseUrl(String url) => _dio.options.baseUrl = url;

  Future<bool>? _refreshing;

  static bool _isAuthCall(String path) =>
      path.endsWith('/api/auth/login') ||
      path.endsWith('/api/auth/refresh') ||
      path.endsWith('/api/auth/logout');

  /// Gom mọi request cùng gặp 401 vào một lần gọi refresh: refresh token chỉ dùng
  /// được một lần, gọi 2 lần với cùng token thì server thu hồi mọi phiên.
  Future<bool> _refreshOnce(String? failedAuth) async {
    // Request khác đã làm mới xong trong lúc request này đang chạy
    final current = await _tokens.read();
    if (current != null && failedAuth != null && failedAuth != 'Bearer $current') return true;
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  Future<bool> _refresh() async {
    final refresh = await _tokens.readRefresh();
    if (refresh == null) return false;
    try {
      // Dio riêng, không qua interceptor để tránh vòng lặp
      final plain = Dio(
        BaseOptions(baseUrl: _dio.options.baseUrl, connectTimeout: const Duration(seconds: 10)),
      )..httpClientAdapter = _dio.httpClientAdapter;
      final r = await plain.post('/api/auth/refresh', data: {'refresh_token': refresh});
      await _saveTokens(r.data as Map);
      return true;
    } on DioException catch (e) {
      // 401/403: token hỏng hoặc tài khoản bị khoá, phải đăng nhập lại
      final code = e.response?.statusCode;
      if (code == 401 || code == 403) await _tokens.clear();
      return false;
    }
  }

  Future<void> _saveTokens(Map data) =>
      _tokens.write(data['access_token'] as String, refresh: data['refresh_token'] as String?);

  /// Chấm AI / upload video có thể mất vài chục giây.
  static final _slow = Options(receiveTimeout: const Duration(seconds: 90));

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
        'Không kết nối được máy chủ. Máy chủ có thể đang tắt, hãy thử lại sau.',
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
    await _saveTokens(r.data as Map);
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

  /// Thu hồi refresh token trên server rồi xoá token, kể cả khi mất mạng.
  Future<void> logout() async {
    final refresh = await _tokens.readRefresh();
    if (refresh != null) {
      try {
        await _dio.post(
          '/api/auth/logout',
          data: {'refresh_token': refresh},
          options: Options(receiveTimeout: const Duration(seconds: 5)),
        );
      } on DioException {
        // bỏ qua: vẫn xoá token trên máy
      }
    }
    await _tokens.clear();
  }

  // ---------- Bài tập ----------

  Future<List<Exercise>> exercises() => _call(() async {
    final r = await _dio.get('/api/exercises', queryParameters: {'limit': 200});
    return [for (final e in (r.data as List).cast<Map<String, dynamic>>()) Exercise.fromJson(e)];
  });

  Future<Exercise> exercise(int id) => _call(() async {
    final r = await _dio.get('/api/exercises/$id');
    return Exercise.fromJson(r.data as Map<String, dynamic>);
  });

  /// Ghép đường dẫn tương đối của backend (ảnh/video hướng dẫn) thành link đầy đủ.
  String resolveUrl(String url) =>
      url.startsWith('http') ? url : Uri.parse(_dio.options.baseUrl).resolve(url).toString();

  // ---------- Hồ sơ & phác đồ ----------

  /// Hồ sơ bệnh án của bệnh nhân [patientId] (chính mình).
  Future<PatientProfile> profile(int patientId) => _call(() async {
    final r = await _dio.get('/api/patients/$patientId/profile');
    return PatientProfile.fromJson(r.data as Map<String, dynamic>);
  });

  /// Tất cả phác đồ (đang áp dụng và đã kết thúc).
  Future<List<Prescription>> prescriptions(int patientId) => _call(() async {
    final r = await _dio.get('/api/patients/$patientId/prescriptions');
    return [
      for (final p in (r.data as List).cast<Map<String, dynamic>>()) Prescription.fromJson(p),
    ];
  });

  /// Kế hoạch tập trong ngày [day] (mặc định hôm nay theo giờ Việt Nam).
  Future<List<PlanItem>> todayPlan({DateTime? day}) => _call(() async {
    final r = await _dio.get(
      '/api/prescriptions/me/today',
      queryParameters: {if (day != null) 'day': apiDate(day)},
    );
    return [for (final p in (r.data as List).cast<Map<String, dynamic>>()) PlanItem.fromJson(p)];
  });

  /// Báo cáo tiến độ từ [from] tới [to] (tối đa 93 ngày).
  Future<PatientReport> report(int patientId, {required DateTime from, required DateTime to}) =>
      _call(() async {
        final r = await _dio.get(
          '/api/patients/$patientId/report',
          queryParameters: {'from': apiDate(from), 'to': apiDate(to)},
        );
        return PatientReport.fromJson(r.data as Map<String, dynamic>);
      });

  // ---------- Khoá tập ----------

  /// Khoá đang tập (null: chưa có khoá nào đang chạy).
  Future<Course?> currentCourse() => _call(() async {
    final r = await _dio.get('/api/courses/me/current');
    final j = r.data;
    return j is Map<String, dynamic> ? Course.fromJson(j) : null;
  });

  /// Mọi khoá tập của bệnh nhân, mới nhất trước.
  Future<List<Course>> courses(int patientId) => _call(() async {
    final r = await _dio.get('/api/patients/$patientId/courses');
    return [for (final c in (r.data as List).cast<Map<String, dynamic>>()) Course.fromJson(c)];
  });

  Future<Course> course(int id) => _call(() async {
    final r = await _dio.get('/api/courses/$id');
    return Course.fromJson(r.data as Map<String, dynamic>);
  });

  // ---------- Thông báo ----------

  Future<List<AppNotification>> notifications({
    bool unreadOnly = false,
    int skip = 0,
    int limit = 50,
  }) => _call(() async {
    final r = await _dio.get(
      '/api/notifications',
      queryParameters: {'unread_only': unreadOnly, 'skip': skip, 'limit': limit},
    );
    return [
      for (final n in (r.data as List).cast<Map<String, dynamic>>()) AppNotification.fromJson(n),
    ];
  });

  Future<int> unreadNotificationCount() => _call(() async {
    final r = await _dio.get('/api/notifications/unread-count');
    return ((r.data as Map)['count'] as num).toInt();
  });

  Future<void> markNotificationRead(int id) =>
      _call(() => _dio.post('/api/notifications/$id/read'));

  Future<void> markAllNotificationsRead() => _call(() => _dio.post('/api/notifications/read-all'));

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

  /// Mở buổi tập realtime cho bài [exerciseCode]. Có [prescriptionId] thì buổi tập được
  /// tính vào kế hoạch ngày, backend tự lấy bài và ngưỡng điểm từ phác đồ.
  Future<WorkoutSession> startSession(String exerciseCode, {int? prescriptionId}) =>
      _call(() async {
        final r = await _dio.post(
          '/api/sessions',
          data: prescriptionId != null
              ? {'prescription_id': prescriptionId}
              : {'expected_exercise_code': exerciseCode},
        );
        return WorkoutSession.fromJson(r.data as Map<String, dynamic>);
      });

  /// Gửi một lần tập (chuỗi khung xương), AI chấm và trả kết quả ngay.
  Future<AttemptAssessment> submitAttempt(int sessionId, AttemptPayload payload) => _call(() async {
    final r = await _dio.post(
      '/api/sessions/$sessionId/attempts',
      data: payload.toJson(),
      options: _slow,
    );
    return AttemptAssessment.fromApi(r.data['attempt'] as Map<String, dynamic>);
  });

  Future<WorkoutSession> completeSession(int sessionId) => _call(() async {
    final r = await _dio.post('/api/sessions/$sessionId/complete', options: _slow);
    return WorkoutSession.fromJson(r.data as Map<String, dynamic>);
  });

  /// Upload video một lần tập của bài [exerciseCode] (hoặc theo phác đồ [prescriptionId]);
  /// server chấm ngầm (`status = processing`).
  Future<WorkoutSession> uploadVideo(
    String filePath, {
    required String exerciseCode,
    int? prescriptionId,
    void Function(double progress)? onProgress,
  }) => _call(() async {
    final form = FormData.fromMap({
      'file': await MultipartFile.fromFile(filePath),
      if (prescriptionId != null)
        'prescription_id': '$prescriptionId'
      else
        'expected_exercise_code': exerciseCode,
    });
    final r = await _dio.post(
      '/api/sessions/video',
      data: form,
      options: _slow,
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
