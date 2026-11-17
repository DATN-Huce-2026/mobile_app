import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/formatters.dart';
import '../mock/mock_data.dart';
import '../models/app_notification.dart';
import '../models/feedback.dart';
import '../models/paging.dart';
import '../models/patient.dart';
import '../models/plan.dart';
import '../models/session.dart';
import 'physio_repository.dart';

/// Backend giả lập, lưu buổi tập và hồ sơ vào SharedPreferences.
class MockPhysioRepository implements PhysioRepository {
  /// [seedSessions] thay dữ liệu mẫu mặc định (dùng trong test dữ liệu lớn).
  MockPhysioRepository({this.seedSessions, this.latency = const Duration(milliseconds: 300)});
  final List<SessionResult>? seedSessions;
  final Duration latency;

  static const _kSessions = 'mock_sessions';
  static const _kProfile = 'mock_profile';
  static const _kReadFeedback = 'mock_read_feedback';
  static const _kLoggedIn = 'mock_logged_in';
  static const _kAvatar = 'mock_avatar_path';

  Future<void> _delay() => Future.delayed(latency);

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<bool> isLoggedIn() async => (await _prefs).getBool(_kLoggedIn) ?? false;

  @override
  Future<AuthSession> login(String phone, String password) async {
    await _delay();
    final normalized = phone.replaceAll(RegExp(r'\s'), '');
    if (normalized != MockData.demoPhone || password != MockData.demoPassword) {
      throw ApiException('Số điện thoại hoặc mật khẩu không đúng', statusCode: 401);
    }
    await (await _prefs).setBool(_kLoggedIn, true);
    return AuthSession(token: 'mock-token', patient: MockData.patient);
  }

  @override
  Future<void> logout() async => (await _prefs).setBool(_kLoggedIn, false);

  @override
  Future<Patient> getMe() async {
    await _delay();
    final avatar = (await _prefs).getString(_kAvatar);
    // Bỏ đường dẫn cũ nếu file đã bị xoá
    if (avatar != null && File(avatar).existsSync()) {
      return MockData.patient.copyWith(avatarUrl: avatar);
    }
    return MockData.patient;
  }

  /// Chép ảnh vào thư mục của app (tên mới mỗi lần để Image không dùng cache cũ).
  @override
  Future<Patient> uploadAvatar(String filePath) async {
    final dir = await getApplicationDocumentsDirectory();
    final dest = '${dir.path}/avatar_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File(filePath).copy(dest);
    await _deleteAvatarFile();
    await (await _prefs).setString(_kAvatar, dest);
    return MockData.patient.copyWith(avatarUrl: dest);
  }

  @override
  Future<Patient> deleteAvatar() async {
    await _deleteAvatarFile();
    await (await _prefs).remove(_kAvatar);
    return MockData.patient;
  }

  Future<void> _deleteAvatarFile() async {
    final old = (await _prefs).getString(_kAvatar);
    if (old != null && File(old).existsSync()) await File(old).delete();
  }

  @override
  Future<HealthProfile> getHealthProfile() async {
    final raw = (await _prefs).getString(_kProfile);
    return raw == null ? MockData.healthProfile : HealthProfile.fromJson(jsonDecode(raw));
  }

  @override
  Future<HealthProfile> updateHealthProfile(HealthProfile profile) async {
    await _delay();
    final saved = profile.copyWith(updatedAt: DateTime.now());
    await (await _prefs).setString(_kProfile, jsonEncode(saved.toJson()));
    return saved;
  }

  @override
  Future<TreatmentPlan?> getActivePlan() async {
    await _delay();
    return MockData.plan();
  }

  Future<List<SessionResult>> _localSessions() async {
    final raw = (await _prefs).getStringList(_kSessions) ?? [];
    return raw.map((e) => SessionResult.fromJson(jsonDecode(e))).toList();
  }

  /// Toàn bộ buổi tập, mới nhất trước (chỉ dùng nội bộ để giả lập server).
  Future<List<SessionResult>> _all(SessionQuery q) async {
    final seed = seedSessions ?? MockData.sessions();
    final all = [...await _localSessions(), ...seed].where(q.matches).toList();
    // Mới → cũ, trùng giờ thì theo id: cùng thứ tự với con trỏ
    all.sort((a, b) => TimeCursor.newestFirst(a.startedAt, a.id, b.startedAt, b.id));
    return all;
  }

  /// Giả lập: SELECT ... WHERE (started_at, id) < cursor ORDER BY ... LIMIT n
  @override
  Future<PagedResult<SessionResult>> getSessions(
    SessionQuery query, {
    String? cursor,
    int pageSize = 20,
  }) async {
    await _delay();
    final all = await _all(query);
    final after = TimeCursor.decode(cursor);
    final rest =
        after == null ? all : all.where((s) => after.precedes(s.startedAt, s.id)).toList();
    final items = rest.take(pageSize).map((s) => s.toListItem()).toList();
    final more = rest.length > pageSize;
    return PagedResult(
      items: items,
      total: all.length,
      nextCursor: more ? TimeCursor(items.last.startedAt, items.last.id).encode() : null,
    );
  }

  @override
  Future<SessionResult> getSession(String id) async {
    await _delay();
    final all = await _all(const SessionQuery());
    return all.firstWhere((s) => s.id == id,
        orElse: () => throw ApiException('Không tìm thấy buổi tập'));
  }

  /// Giả lập phép gộp (GROUP BY ngày/tuần/tháng) mà server sẽ làm.
  @override
  Future<ProgressSummary> getProgressSummary(
    SessionQuery query, {
    StatBucket bucket = StatBucket.day,
  }) async {
    await _delay();
    final list = await _all(query);
    final byDay = <DateTime, List<SessionResult>>{};
    for (final s in list) {
      byDay.putIfAbsent(bucket.startOf(s.startedAt), () => []).add(s);
    }
    final daily = [
      for (final e in byDay.entries)
        DailyStat(
          date: e.key,
          sessions: e.value.length,
          avgScore: e.value.map((s) => s.score).reduce((a, b) => a + b) / e.value.length,
          completedReps: e.value.fold(0, (a, s) => a + s.completedReps),
          correctReps: e.value.fold(0, (a, s) => a + s.correctReps),
        ),
    ]..sort((a, b) => a.date.compareTo(b.date));

    // Chuỗi ngày tập luôn tính trên toàn bộ lịch sử của bài đang lọc
    final allDays = (await _all(SessionQuery(exerciseId: query.exerciseId)))
        .map((s) => dateOnly(s.startedAt))
        .toSet();
    var day = dateOnly(DateTime.now());
    if (!allDays.contains(day)) day = day.subtract(const Duration(days: 1));
    var streak = 0;
    while (allDays.contains(day)) {
      streak++;
      day = day.subtract(const Duration(days: 1));
    }

    final everything = await _all(const SessionQuery());
    return ProgressSummary(
      totalSessions: list.length,
      avgScore: list.isEmpty ? 0 : list.map((s) => s.score).reduce((a, b) => a + b) / list.length,
      totalReps: list.fold(0, (a, s) => a + s.completedReps),
      painStops: list.where((s) => s.status == SessionStatus.painStopped).length,
      streakDays: streak,
      lastSessionAt: list.firstOrNull?.startedAt,
      daily: daily,
      exercises: {for (final s in everything) s.exerciseId: s.exerciseName},
      bucket: bucket,
    );
  }

  /// Giả lập: SELECT date_trunc('month', started_at), count(*) ... GROUP BY 1
  @override
  Future<List<MonthCount>> getSessionMonths({String? exerciseId}) async {
    await _delay();
    final counts = <DateTime, int>{};
    for (final s in await _all(SessionQuery(exerciseId: exerciseId))) {
      final m = DateTime(s.startedAt.year, s.startedAt.month);
      counts[m] = (counts[m] ?? 0) + 1;
    }
    return [for (final e in counts.entries) MonthCount(e.key, e.value)]
      ..sort((a, b) => b.month.compareTo(a.month));
  }

  @override
  Future<SessionResult> submitSession(SessionResult session, PoseRecording? recording) async {
    await _delay();
    // Mock không chạy model AI, chỉ lưu kết quả đếm trên máy
    final saved = session.copyWith(id: 'local_${DateTime.now().millisecondsSinceEpoch}');
    final prefs = await _prefs;
    final list = prefs.getStringList(_kSessions) ?? [];
    list.insert(0, jsonEncode(saved.toJson()));
    await prefs.setStringList(_kSessions, list);

    // Giả lập server bắn thông báo sau khi nhận buổi tập
    final now = DateTime.now();
    if (saved.status == SessionStatus.painStopped) {
      await _pushNotification(AppNotification(
        id: 'ln_pain_${saved.id}',
        type: NotificationType.painReport,
        title: 'Đã gửi báo cáo đau tới bác sĩ',
        body: '${saved.exerciseName}: mức đau ${saved.painEvent?.painLevel ?? '-'}/10. '
            'Bác sĩ sẽ xem và điều chỉnh bài tập nếu cần.',
        createdAt: now,
        route: '/session/${saved.id}',
      ));
    }
    await _pushNotification(AppNotification(
      id: 'ln_ai_${saved.id}',
      type: NotificationType.aiResult,
      title: 'Đã có kết quả buổi tập',
      body: '${saved.exerciseName}: ${saved.score.toStringAsFixed(0)} điểm, '
          '${saved.correctReps}/${saved.targetReps} rep đúng chuẩn.',
      createdAt: now.add(const Duration(milliseconds: 1)),
      route: '/session/${saved.id}',
    ));
    return saved;
  }

  // ---------- Thông báo ----------
  static const _kNotifLocal = 'mock_notifs_local';
  static const _kNotifRead = 'mock_notif_read';
  static const _kNotifReadAllAt = 'mock_notif_read_all_at';

  Future<void> _pushNotification(AppNotification n) async {
    final prefs = await _prefs;
    await prefs.setStringList(
        _kNotifLocal, [jsonEncode(n.toJson()), ...prefs.getStringList(_kNotifLocal) ?? []]);
  }

  /// Toàn bộ thông báo (mẫu + phát sinh), áp trạng thái đã đọc, mới nhất trước.
  Future<List<AppNotification>> _allNotifications() async {
    final prefs = await _prefs;
    final readIds = (prefs.getStringList(_kNotifRead) ?? []).toSet();
    final readAllAt = DateTime.tryParse(prefs.getString(_kNotifReadAllAt) ?? '');
    final local = (prefs.getStringList(_kNotifLocal) ?? [])
        .map((e) => AppNotification.fromJson(jsonDecode(e)));
    final all = [
      for (final n in [...local, ...MockData.notifications()])
        (n.read ||
                readIds.contains(n.id) ||
                (readAllAt != null && !n.createdAt.isAfter(readAllAt)))
            ? n.markRead()
            : n,
    ];
    all.sort((a, b) => TimeCursor.newestFirst(a.createdAt, a.id, b.createdAt, b.id));
    return all;
  }

  @override
  Future<PagedResult<AppNotification>> getNotifications({
    String? cursor,
    int pageSize = 20,
    bool unreadOnly = false,
  }) async {
    await _delay();
    final all = (await _allNotifications()).where((n) => !unreadOnly || !n.read).toList();
    final after = TimeCursor.decode(cursor);
    final rest =
        after == null ? all : all.where((n) => after.precedes(n.createdAt, n.id)).toList();
    final items = rest.take(pageSize).toList();
    return PagedResult(
      items: items,
      total: all.length,
      nextCursor: rest.length > pageSize
          ? TimeCursor(items.last.createdAt, items.last.id).encode()
          : null,
    );
  }

  @override
  Future<int> getUnreadNotificationCount() async =>
      (await _allNotifications()).where((n) => !n.read).length;

  @override
  Future<void> markNotificationRead(String id) async {
    final prefs = await _prefs;
    final ids = prefs.getStringList(_kNotifRead) ?? [];
    if (!ids.contains(id)) await prefs.setStringList(_kNotifRead, [...ids, id]);
  }

  /// Ghi mốc thời gian thay vì từng id: thông báo đến sau mốc vẫn là chưa đọc.
  @override
  Future<void> markAllNotificationsRead() async {
    await _delay();
    await (await _prefs).setString(_kNotifReadAllAt, DateTime.now().toIso8601String());
  }

  @override
  Future<List<DoctorFeedback>> getFeedback() async {
    await _delay();
    final read = (await _prefs).getStringList(_kReadFeedback) ?? [];
    return MockData.feedback().map((f) => read.contains(f.id) ? f.markRead() : f).toList();
  }

  @override
  Future<void> markFeedbackRead(String id) async {
    final prefs = await _prefs;
    final read = prefs.getStringList(_kReadFeedback) ?? [];
    if (!read.contains(id)) await prefs.setStringList(_kReadFeedback, [...read, id]);
  }
}
