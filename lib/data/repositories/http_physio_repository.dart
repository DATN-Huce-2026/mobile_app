import 'package:dio/dio.dart';

import '../../core/config/app_config.dart';
import '../../core/storage/token_storage.dart';
import '../models/app_notification.dart';
import '../models/feedback.dart';
import '../models/paging.dart';
import '../models/patient.dart';
import '../models/plan.dart';
import '../models/session.dart';
import 'physio_repository.dart';

/// Bản REST, hợp đồng API mô tả trong docs/API_CONTRACT.md.
class HttpPhysioRepository implements PhysioRepository {
  HttpPhysioRepository(this._tokens, {void Function()? onUnauthorized})
      : _dio = Dio(BaseOptions(
          baseUrl: AppConfig.apiBaseUrl,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 30),
        )) {
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await _tokens.read();
        if (token != null) options.headers['Authorization'] = 'Bearer $token';
        handler.next(options);
      },
      onError: (e, handler) {
        if (e.response?.statusCode == 401) onUnauthorized?.call();
        handler.next(e);
      },
    ));
  }

  final Dio _dio;
  final TokenStorage _tokens;

  Future<T> _call<T>(Future<T> Function() fn) async {
    try {
      return await fn();
    } on DioException catch (e) {
      final data = e.response?.data;
      final detail = data is Map ? (data['detail'] ?? data['message'])?.toString() : null;
      throw ApiException(
        detail ??
            switch (e.type) {
              DioExceptionType.connectionTimeout ||
              DioExceptionType.connectionError =>
                'Không kết nối được máy chủ',
              _ => 'Lỗi máy chủ (${e.response?.statusCode ?? '-'})',
            },
        statusCode: e.response?.statusCode,
      );
    }
  }

  @override
  Future<AuthSession> login(String phone, String password) => _call(() async {
        final r = await _dio.post('/auth/login', data: {'phone': phone, 'password': password});
        final token = r.data['access_token'] as String;
        await _tokens.write(token);
        return AuthSession(token: token, patient: Patient.fromJson(r.data['patient']));
      });

  @override
  Future<void> logout() => _tokens.clear();

  @override
  Future<Patient> getMe() => _call(() async {
        final r = await _dio.get('/patients/me');
        return Patient.fromJson(r.data);
      });

  @override
  Future<Patient> uploadAvatar(String filePath) => _call(() async {
        final form = FormData.fromMap({'file': await MultipartFile.fromFile(filePath)});
        final r = await _dio.post('/patients/me/avatar', data: form);
        return Patient.fromJson(r.data);
      });

  @override
  Future<Patient> deleteAvatar() => _call(() async {
        final r = await _dio.delete('/patients/me/avatar');
        return Patient.fromJson(r.data);
      });

  @override
  Future<HealthProfile> getHealthProfile() => _call(() async {
        final r = await _dio.get('/patients/me/health-profile');
        return HealthProfile.fromJson(r.data);
      });

  @override
  Future<HealthProfile> updateHealthProfile(HealthProfile profile) => _call(() async {
        final r = await _dio.put('/patients/me/health-profile', data: profile.toJson());
        return HealthProfile.fromJson(r.data);
      });

  @override
  Future<TreatmentPlan?> getActivePlan() => _call(() async {
        final r = await _dio.get('/patients/me/plan',
            options: Options(validateStatus: (s) => s == 200 || s == 404));
        return r.statusCode == 404 ? null : TreatmentPlan.fromJson(r.data);
      });

  @override
  Future<PagedResult<SessionResult>> getSessions(
    SessionQuery query, {
    String? cursor,
    int pageSize = 20,
  }) =>
      _call(() async {
        final r = await _dio.get('/patients/me/sessions', queryParameters: {
          ...query.toParams(),
          'cursor': ?cursor,
          'limit': pageSize,
        });
        return PagedResult(
          items: (r.data['items'] as List).map((e) => SessionResult.fromJson(e)).toList(),
          total: (r.data['total'] as num).toInt(),
          nextCursor: r.data['next_cursor'] as String?,
        );
      });

  @override
  Future<ProgressSummary> getProgressSummary(
    SessionQuery query, {
    StatBucket bucket = StatBucket.day,
  }) =>
      _call(() async {
        final r = await _dio.get('/patients/me/progress',
            queryParameters: {...query.toParams(), 'bucket': bucket.name});
        return ProgressSummary.fromJson(r.data);
      });

  @override
  Future<List<MonthCount>> getSessionMonths({String? exerciseId}) => _call(() async {
        final r = await _dio.get('/patients/me/sessions/months',
            queryParameters: {'exercise_id': ?exerciseId});
        return (r.data as List).map((e) => MonthCount.fromJson(e)).toList();
      });

  @override
  Future<SessionResult> getSession(String id) => _call(() async {
        final r = await _dio.get('/patients/me/sessions/$id');
        return SessionResult.fromJson(r.data);
      });

  @override
  Future<SessionResult> submitSession(SessionResult session, PoseRecording? recording) =>
      _call(() async {
        final r = await _dio.post('/patients/me/sessions', data: {
          'session': session.toJson(),
          'pose_recording': recording?.toJson(),
        });
        return SessionResult.fromJson(r.data);
      });

  @override
  Future<PagedResult<AppNotification>> getNotifications({
    String? cursor,
    int pageSize = 20,
    bool unreadOnly = false,
  }) =>
      _call(() async {
        final r = await _dio.get('/patients/me/notifications', queryParameters: {
          'cursor': ?cursor,
          'limit': pageSize,
          if (unreadOnly) 'unread': true,
        });
        return PagedResult(
          items: (r.data['items'] as List).map((e) => AppNotification.fromJson(e)).toList(),
          total: (r.data['total'] as num).toInt(),
          nextCursor: r.data['next_cursor'] as String?,
        );
      });

  @override
  Future<int> getUnreadNotificationCount() => _call(() async {
        final r = await _dio.get('/patients/me/notifications/unread-count');
        return (r.data['count'] as num).toInt();
      });

  @override
  Future<void> markNotificationRead(String id) =>
      _call(() => _dio.post('/patients/me/notifications/$id/read'));

  @override
  Future<void> markAllNotificationsRead() =>
      _call(() => _dio.post('/patients/me/notifications/read-all'));

  @override
  Future<List<DoctorFeedback>> getFeedback() => _call(() async {
        final r = await _dio.get('/patients/me/feedback');
        return (r.data as List).map((e) => DoctorFeedback.fromJson(e)).toList();
      });

  @override
  Future<void> markFeedbackRead(String id) =>
      _call(() => _dio.post('/patients/me/feedback/$id/read'));
}
