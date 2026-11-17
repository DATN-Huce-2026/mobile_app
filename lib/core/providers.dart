import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/app_notification.dart';
import '../data/models/feedback.dart';
import '../data/models/paging.dart';
import '../data/models/patient.dart';
import '../data/models/plan.dart';
import '../data/models/session.dart';
import '../data/repositories/http_physio_repository.dart';
import '../data/repositories/mock_physio_repository.dart';
import '../data/repositories/physio_repository.dart';
import '../services/notification_service.dart';
import 'config/app_config.dart';
import 'storage/token_storage.dart';

final tokenStorageProvider = Provider((_) => TokenStorage());

final repositoryProvider = Provider<PhysioRepository>((ref) {
  if (AppConfig.useMock) return MockPhysioRepository();
  return HttpPhysioRepository(
    ref.read(tokenStorageProvider),
    onUnauthorized: () => ref.read(authProvider.notifier).logout(),
  );
});

/// Bệnh nhân đang đăng nhập (null = chưa đăng nhập).
class AuthController extends AsyncNotifier<Patient?> {
  PhysioRepository get _repo => ref.read(repositoryProvider);

  @override
  Future<Patient?> build() async {
    final repo = _repo;
    if (repo is MockPhysioRepository) {
      return await repo.isLoggedIn() ? repo.getMe() : null;
    }
    if (await ref.read(tokenStorageProvider).read() == null) return null;
    try {
      return await repo.getMe();
    } on ApiException {
      return null;
    }
  }

  Future<void> login(String phone, String password) async {
    final session = await _repo.login(phone, password);
    state = AsyncData(session.patient);
  }

  Future<void> updateAvatar(String filePath) async {
    state = AsyncData(await _repo.uploadAvatar(filePath));
  }

  Future<void> removeAvatar() async {
    state = AsyncData(await _repo.deleteAvatar());
  }

  Future<void> logout() async {
    await _repo.logout();
    await NotificationService.instance.cancelDaily();
    state = const AsyncData(null);
  }
}

final authProvider = AsyncNotifierProvider<AuthController, Patient?>(AuthController.new);

final planProvider = FutureProvider<TreatmentPlan?>(
  (ref) => ref.watch(repositoryProvider).getActivePlan(),
);

/// Buổi tập trong một khoảng ngày ngắn (hôm nay, một tuần) cho trang chủ / lộ trình.
/// Khoảng ngắn nên lấy 1 trang lớn là đủ, không tải toàn bộ lịch sử.
final sessionsInRangeProvider =
    FutureProvider.autoDispose.family<List<SessionResult>, SessionQuery>(
  (ref, query) async =>
      (await ref.watch(repositoryProvider).getSessions(query, pageSize: 100)).items,
);

/// Thống kê + số liệu gộp (server tính sẵn) cho biểu đồ và trang tổng quan.
/// Mức gộp tự chọn theo độ dài khoảng lọc nên số điểm biểu đồ luôn nhỏ.
final progressSummaryProvider =
    FutureProvider.autoDispose.family<ProgressSummary, SessionQuery>(
  (ref, query) =>
      ref.watch(repositoryProvider).getProgressSummary(query, bucket: bucketFor(query)),
);

/// Danh mục tháng có buổi tập (theo bài đang lọc) để nhảy nhanh tới dữ liệu cũ.
final sessionMonthsProvider = FutureProvider.autoDispose.family<List<MonthCount>, String?>(
  (ref, exerciseId) => ref.watch(repositoryProvider).getSessionMonths(exerciseId: exerciseId),
);

/// Trạng thái danh sách lịch sử đang phân trang.
class HistoryPage {
  const HistoryPage({
    required this.items,
    required this.total,
    this.nextCursor,
    this.loadingMore = false,
    this.loadMoreError,
  });

  final List<SessionResult> items;
  final int total;
  final String? nextCursor; // null = đã tải hết
  final bool loadingMore;
  final String? loadMoreError;

  bool get hasMore => nextCursor != null;

  /// Đã chạm giới hạn bộ nhớ mà server vẫn còn: dừng tải, gợi ý chọn tháng.
  bool get reachedCap => hasMore && items.length >= HistoryListController.maxItems;
}

/// Danh sách lịch sử tải dần theo con trỏ: trang đầu khi mở, trang tiếp khi cuộn gần cuối.
class HistoryListController extends AsyncNotifier<HistoryPage> {
  HistoryListController(this.query);
  final SessionQuery query;
  static const pageSize = 20;

  /// Giữ tối đa chừng này buổi trong bộ nhớ; muốn xem cũ hơn thì nhảy theo tháng.
  static const maxItems = 300;

  @override
  Future<HistoryPage> build() async {
    final r = await ref.watch(repositoryProvider).getSessions(query, pageSize: pageSize);
    return HistoryPage(items: r.items, total: r.total, nextCursor: r.nextCursor);
  }

  Future<void> loadMore() async {
    final current = state.value;
    // Không gọi chồng khi đang tải hoặc đã hết dữ liệu
    if (current == null || current.loadingMore || !current.hasMore || current.reachedCap) {
      return;
    }
    state = AsyncData(_with(current, loadingMore: true));
    try {
      final r = await ref
          .read(repositoryProvider)
          .getSessions(query, cursor: current.nextCursor, pageSize: pageSize);
      // Bộ lọc đã đổi / rời màn hình trong lúc chờ mạng thì bỏ kết quả
      if (!ref.mounted) return;
      // Lọc trùng theo id để an toàn nếu server trả lặp
      final seen = {for (final s in current.items) s.id};
      state = AsyncData(HistoryPage(
        items: [...current.items, ...r.items.where((s) => seen.add(s.id))],
        total: r.total,
        nextCursor: r.nextCursor,
      ));
    } catch (e) {
      if (!ref.mounted) return;
      state = AsyncData(_with(current, loadMoreError: '$e'));
    }
  }

  HistoryPage _with(HistoryPage p, {bool loadingMore = false, String? loadMoreError}) =>
      HistoryPage(
        items: p.items,
        total: p.total,
        nextCursor: p.nextCursor,
        loadingMore: loadingMore,
        loadMoreError: loadMoreError,
      );
}

final historyListProvider = AsyncNotifierProvider.autoDispose
    .family<HistoryListController, HistoryPage, SessionQuery>(HistoryListController.new);

// ---------- Trung tâm thông báo ----------

/// Số thông báo chưa đọc cho huy hiệu chuông (chỉ một con số, không tải danh sách).
final unreadNotificationCountProvider = FutureProvider<int>(
  (ref) => ref.watch(repositoryProvider).getUnreadNotificationCount(),
);

class NotificationPage {
  const NotificationPage({
    required this.items,
    this.nextCursor,
    this.loadingMore = false,
    this.loadMoreError,
  });

  final List<AppNotification> items;
  final String? nextCursor;
  final bool loadingMore;
  final String? loadMoreError;

  bool get hasMore => nextCursor != null;

  NotificationPage copyWith({
    List<AppNotification>? items,
    bool? loadingMore,
    String? loadMoreError,
  }) =>
      NotificationPage(
        items: items ?? this.items,
        nextCursor: nextCursor,
        loadingMore: loadingMore ?? this.loadingMore,
        loadMoreError: loadMoreError,
      );
}

/// Danh sách thông báo tải dần theo con trỏ. Tham số: chỉ lấy chưa đọc hay không.
class NotificationListController extends AsyncNotifier<NotificationPage> {
  NotificationListController(this.unreadOnly);
  final bool unreadOnly;
  static const pageSize = 20;

  PhysioRepository get _repo => ref.read(repositoryProvider);

  @override
  Future<NotificationPage> build() async {
    final r = await ref
        .watch(repositoryProvider)
        .getNotifications(pageSize: pageSize, unreadOnly: unreadOnly);
    return NotificationPage(items: r.items, nextCursor: r.nextCursor);
  }

  Future<void> loadMore() async {
    final cur = state.value;
    if (cur == null || cur.loadingMore || !cur.hasMore) return;
    state = AsyncData(cur.copyWith(loadingMore: true));
    try {
      final r = await _repo.getNotifications(
          cursor: cur.nextCursor, pageSize: pageSize, unreadOnly: unreadOnly);
      if (!ref.mounted) return;
      final seen = {for (final n in cur.items) n.id};
      state = AsyncData(NotificationPage(
        items: [...cur.items, ...r.items.where((n) => seen.add(n.id))],
        nextCursor: r.nextCursor,
      ));
    } catch (e) {
      if (!ref.mounted) return;
      state = AsyncData(cur.copyWith(loadingMore: false, loadMoreError: '$e'));
    }
  }

  /// Đánh dấu đã đọc: cập nhật giao diện ngay, lỗi thì hoàn tác.
  Future<void> markRead(String id) async {
    final cur = state.value;
    final target = cur?.items.where((n) => n.id == id).firstOrNull;
    if (cur == null || target == null || target.read) return;
    state = AsyncData(cur.copyWith(
        items: [for (final n in cur.items) n.id == id ? n.markRead() : n]));
    try {
      await _repo.markNotificationRead(id);
    } catch (_) {
      if (ref.mounted) state = AsyncData(cur);
      rethrow;
    } finally {
      ref.invalidate(unreadNotificationCountProvider);
    }
  }

  Future<void> markAllRead() async {
    final cur = state.value;
    if (cur == null) return;
    state = AsyncData(cur.copyWith(items: [for (final n in cur.items) n.markRead()]));
    try {
      await _repo.markAllNotificationsRead();
    } catch (_) {
      if (ref.mounted) state = AsyncData(cur);
      rethrow;
    } finally {
      ref.invalidate(unreadNotificationCountProvider);
    }
  }
}

final notificationListProvider = AsyncNotifierProvider.autoDispose
    .family<NotificationListController, NotificationPage, bool>(NotificationListController.new);

/// Làm mới chuông + danh sách thông báo (khi mở lại app, có thông báo mới...).
void refreshNotifications(WidgetRef ref) {
  ref.invalidate(unreadNotificationCountProvider);
  ref.invalidate(notificationListProvider);
}

/// Gọi sau khi có buổi tập mới để mọi màn hình tải lại.
void invalidateSessionData(WidgetRef ref) {
  ref.invalidate(sessionsInRangeProvider);
  ref.invalidate(progressSummaryProvider);
  ref.invalidate(historyListProvider);
  ref.invalidate(sessionMonthsProvider);
  refreshNotifications(ref); // server sinh thông báo kết quả buổi tập
}

final feedbackProvider = FutureProvider<List<DoctorFeedback>>(
  (ref) => ref.watch(repositoryProvider).getFeedback(),
);

final healthProfileProvider = FutureProvider<HealthProfile>(
  (ref) => ref.watch(repositoryProvider).getHealthProfile(),
);

/// Cài đặt cục bộ trên máy.
class AppSettings {
  const AppSettings({
    this.reminderEnabled = true,
    this.reminderHour = 8,
    this.reminderMinute = 0,
    this.voiceFeedback = true,
    this.showAngle = true,
    this.themeMode = ThemeMode.system,
  });

  final bool reminderEnabled;
  final int reminderHour;
  final int reminderMinute;
  final bool voiceFeedback;
  final bool showAngle;
  final ThemeMode themeMode; // giao diện sáng / tối / theo hệ thống

  AppSettings copyWith({
    bool? reminderEnabled,
    int? reminderHour,
    int? reminderMinute,
    bool? voiceFeedback,
    bool? showAngle,
    ThemeMode? themeMode,
  }) =>
      AppSettings(
        reminderEnabled: reminderEnabled ?? this.reminderEnabled,
        reminderHour: reminderHour ?? this.reminderHour,
        reminderMinute: reminderMinute ?? this.reminderMinute,
        voiceFeedback: voiceFeedback ?? this.voiceFeedback,
        showAngle: showAngle ?? this.showAngle,
        themeMode: themeMode ?? this.themeMode,
      );
}

class SettingsController extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() async {
    final p = await SharedPreferences.getInstance();
    return AppSettings(
      reminderEnabled: p.getBool('reminder_enabled') ?? true,
      reminderHour: p.getInt('reminder_hour') ?? 8,
      reminderMinute: p.getInt('reminder_minute') ?? 0,
      voiceFeedback: p.getBool('voice_feedback') ?? true,
      showAngle: p.getBool('show_angle') ?? true,
      themeMode: ThemeMode.values.asNameMap()[p.getString('theme_mode')] ?? ThemeMode.system,
    );
  }

  Future<void> save(AppSettings s) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('reminder_enabled', s.reminderEnabled);
    await p.setInt('reminder_hour', s.reminderHour);
    await p.setInt('reminder_minute', s.reminderMinute);
    await p.setBool('voice_feedback', s.voiceFeedback);
    await p.setBool('show_angle', s.showAngle);
    await p.setString('theme_mode', s.themeMode.name);
    state = AsyncData(s);
    await applyReminder(s);
  }

  Future<void> applyReminder(AppSettings s) async {
    final n = NotificationService.instance;
    if (s.reminderEnabled) {
      await n.scheduleDaily(s.reminderHour, s.reminderMinute);
    } else {
      await n.cancelDaily();
    }
  }
}

final settingsProvider =
    AsyncNotifierProvider<SettingsController, AppSettings>(SettingsController.new);
