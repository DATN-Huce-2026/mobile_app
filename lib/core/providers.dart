import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/care.dart';
import '../data/models/course.dart';
import '../data/models/exercise.dart';
import '../data/models/notification.dart';
import '../data/models/session.dart';
import '../data/models/user.dart';
import '../data/physio_api.dart';
import 'storage/token_storage.dart';

final tokenStorageProvider = Provider<TokenStorage>((_) => SecureTokenStorage());

final apiProvider = Provider<PhysioApi>(
  (ref) => PhysioApi(
    ref.read(tokenStorageProvider),
    onUnauthorized: () => ref.read(authProvider.notifier).logout(),
  ),
);

/// Người dùng đang đăng nhập (null = chưa đăng nhập).
class AuthController extends AsyncNotifier<AppUser?> {
  PhysioApi get _api => ref.read(apiProvider);

  @override
  Future<AppUser?> build() async {
    if (!await _api.hasToken()) return null;
    try {
      final me = await _api.me();
      return me.isPatient ? me : null;
    } on ApiException catch (e) {
      // Token hết hạn / sai: đăng nhập lại. Lỗi mạng: vẫn báo lỗi để thử lại.
      if (e.statusCode == 401 || e.statusCode == 403) {
        await _api.logout();
        return null;
      }
      rethrow;
    }
  }

  Future<void> login(String username, String password) async {
    state = AsyncData(await _api.login(username, password));
  }

  Future<void> logout() async {
    await _api.logout();
    state = const AsyncData(null);
  }
}

final authProvider = AsyncNotifierProvider<AuthController, AppUser?>(AuthController.new);

/// Danh sách bài tập trên backend.
final exercisesProvider = FutureProvider<List<Exercise>>(
  (ref) => ref.watch(apiProvider).exercises(),
);

/// Chi tiết một bài tập (GET /api/exercises/{id}).
final exerciseDetailProvider = FutureProvider.autoDispose.family<Exercise, int>(
  (ref, id) => ref.watch(apiProvider).exercise(id),
);

/// Máy chủ còn sống không (GET /health), dùng khi không tải được tài khoản.
final serverHealthProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(apiProvider).health(),
);

/// Id bệnh nhân đang đăng nhập (các API hồ sơ / phác đồ / báo cáo cần id này).
int _patientId(Ref ref) {
  final user = ref.watch(authProvider).value;
  if (user == null) throw StateError('Chưa đăng nhập');
  return user.id;
}

/// Hồ sơ bệnh án của tôi.
final profileProvider = FutureProvider.autoDispose<PatientProfile>(
  (ref) => ref.watch(apiProvider).profile(_patientId(ref)),
);

/// Các phác đồ bác sĩ giao (đang áp dụng trước, mới nhất trước).
final prescriptionsProvider = FutureProvider.autoDispose<List<Prescription>>((ref) async {
  final list = await ref.watch(apiProvider).prescriptions(_patientId(ref));
  final today = DateTime.now();
  return list..sort((a, b) {
    final cur = (b.isCurrent(today) ? 1 : 0) - (a.isCurrent(today) ? 1 : 0);
    return cur != 0 ? cur : b.startDate.compareTo(a.startDate);
  });
});

/// Một phác đồ theo id (lấy từ danh sách phác đồ).
final prescriptionProvider = FutureProvider.autoDispose.family<Prescription?, int>((ref, id) async {
  final list = await ref.watch(prescriptionsProvider.future);
  return list.where((p) => p.id == id).firstOrNull;
});

/// Kế hoạch tập hôm nay kèm tiến độ.
final todayPlanProvider = FutureProvider.autoDispose<List<PlanItem>>(
  (ref) => ref.watch(apiProvider).todayPlan(),
);

/// Khoá tập đang chạy (null: không có khoá nào).
final currentCourseProvider = FutureProvider.autoDispose<Course?>(
  (ref) => ref.watch(apiProvider).currentCourse(),
);

/// Mọi khoá tập của tôi, mới nhất trước.
final coursesProvider = FutureProvider.autoDispose<List<Course>>(
  (ref) => ref.watch(apiProvider).courses(_patientId(ref)),
);

/// Chi tiết một khoá tập theo id.
final courseProvider = FutureProvider.autoDispose.family<Course, int>(
  (ref, id) => ref.watch(apiProvider).course(id),
);

/// Số thông báo chưa đọc (badge chuông).
final unreadCountProvider = FutureProvider.autoDispose<int>((ref) {
  if (ref.watch(authProvider).value == null) return 0;
  return ref.watch(apiProvider).unreadNotificationCount();
});

/// Danh sách thông báo, mới nhất trước.
class NotificationsController extends AsyncNotifier<List<AppNotification>> {
  PhysioApi get _api => ref.read(apiProvider);

  @override
  Future<List<AppNotification>> build() => ref.watch(apiProvider).notifications(limit: 100);

  /// Đánh dấu đã đọc ngay trên máy rồi báo server.
  Future<void> markRead(AppNotification n) async {
    if (n.isRead) return;
    _replace((x) => x.id == n.id ? x.copyWith(readAt: DateTime.now()) : x);
    try {
      await _api.markNotificationRead(n.id);
    } finally {
      ref.invalidate(unreadCountProvider);
    }
  }

  Future<void> markAllRead() async {
    final now = DateTime.now();
    _replace((x) => x.isRead ? x : x.copyWith(readAt: now));
    try {
      await _api.markAllNotificationsRead();
    } finally {
      ref.invalidate(unreadCountProvider);
    }
  }

  void _replace(AppNotification Function(AppNotification) f) {
    final list = state.value;
    if (list != null) state = AsyncData([for (final x in list) f(x)]);
  }
}

final notificationsProvider =
    AsyncNotifierProvider.autoDispose<NotificationsController, List<AppNotification>>(
      NotificationsController.new,
    );

/// Tải lại dữ liệu có thể đổi khi quay lại app (thông báo, khoá tập, kế hoạch).
void refreshOnResume(WidgetRef ref) {
  ref.invalidate(unreadCountProvider);
  ref.invalidate(currentCourseProvider);
  ref.invalidate(todayPlanProvider);
}

/// Khoảng ngày của báo cáo tiến độ.
typedef ReportRange = ({DateTime from, DateTime to});

final reportProvider = FutureProvider.autoDispose.family<PatientReport, ReportRange>(
  (ref, range) => ref.watch(apiProvider).report(_patientId(ref), from: range.from, to: range.to),
);

/// Tên bài theo mã, để hiển thị trong lịch sử.
final exerciseNamesProvider = Provider<Map<String, String>>(
  (ref) => {
    for (final e in ref.watch(exercisesProvider).value ?? const <Exercise>[]) e.code: e.name,
  },
);

/// Vài buổi tập gần nhất cho trang chủ.
final recentSessionsProvider = FutureProvider.autoDispose<List<WorkoutSession>>(
  (ref) async => (await ref.watch(apiProvider).sessions(limit: 5)).items,
);

/// Chi tiết một buổi tập (kèm từng lần tập AI chấm).
final sessionDetailProvider = FutureProvider.autoDispose.family<WorkoutSession, int>(
  (ref, id) => ref.watch(apiProvider).session(id),
);

/// Link xem lại video của buổi tập. Link MinIO hết hạn sau vài phút nên chỉ lấy khi bấm xem.
final sessionVideoProvider = FutureProvider.autoDispose.family<SessionVideo, int>(
  (ref, id) => ref.watch(apiProvider).sessionVideo(id),
);

/// Bộ lọc lịch sử (null = tất cả).
typedef HistoryFilter = ({String? exerciseCode, SessionMode? mode, SessionStatus? status});

const HistoryFilter noHistoryFilter = (exerciseCode: null, mode: null, status: null);

/// Danh sách lịch sử đang phân trang.
class HistoryPage {
  const HistoryPage({
    required this.items,
    this.nextCursor,
    this.loadingMore = false,
    this.loadMoreError,
  });

  final List<WorkoutSession> items;
  final int? nextCursor;
  final bool loadingMore;
  final String? loadMoreError;

  bool get hasMore => nextCursor != null;
}

/// Lịch sử tải dần theo bộ lọc: trang đầu khi mở, trang sau khi cuộn gần cuối.
class HistoryListController extends AsyncNotifier<HistoryPage> {
  HistoryListController(this.filter);
  final HistoryFilter filter;
  static const pageSize = 20;

  Future<PagedResult<WorkoutSession>> _fetch(int cursor) => ref
      .read(apiProvider)
      .sessions(
        cursor: cursor,
        limit: pageSize,
        exerciseCode: filter.exerciseCode,
        mode: filter.mode,
        status: filter.status,
      );

  @override
  Future<HistoryPage> build() async {
    ref.watch(apiProvider);
    final r = await _fetch(0);
    return HistoryPage(items: r.items, nextCursor: r.nextCursor);
  }

  Future<void> loadMore() async {
    final cur = state.value;
    if (cur == null || cur.loadingMore || !cur.hasMore) return;
    state = AsyncData(HistoryPage(items: cur.items, nextCursor: cur.nextCursor, loadingMore: true));
    try {
      final r = await _fetch(cur.nextCursor!);
      if (!ref.mounted) return;
      // Lọc trùng theo id: có buổi tập mới chen vào đầu thì skip bị lệch 1
      final seen = {for (final s in cur.items) s.id};
      state = AsyncData(
        HistoryPage(
          items: [...cur.items, ...r.items.where((s) => seen.add(s.id))],
          nextCursor: r.nextCursor,
        ),
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = AsyncData(
        HistoryPage(items: cur.items, nextCursor: cur.nextCursor, loadMoreError: '$e'),
      );
    }
  }
}

final historyListProvider = AsyncNotifierProvider.autoDispose
    .family<HistoryListController, HistoryPage, HistoryFilter>(HistoryListController.new);

/// Gọi sau khi có buổi tập mới để các màn hình tải lại.
void invalidateSessions(WidgetRef ref) {
  ref.invalidate(recentSessionsProvider);
  ref.invalidate(historyListProvider);
  ref.invalidate(sessionDetailProvider);
  // Lần tập hợp lệ được cộng vào kế hoạch ngày và báo cáo
  ref.invalidate(todayPlanProvider);
  ref.invalidate(reportProvider);
  ref.invalidate(currentCourseProvider);
  ref.invalidate(courseProvider);
}

/// Cài đặt riêng trên máy (không phải dữ liệu backend).
class AppSettings {
  const AppSettings({this.themeMode = ThemeMode.system});
  final ThemeMode themeMode;

  AppSettings copyWith({ThemeMode? themeMode}) =>
      AppSettings(themeMode: themeMode ?? this.themeMode);
}

class SettingsController extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() async {
    final p = await SharedPreferences.getInstance();
    return AppSettings(
      themeMode: ThemeMode.values.asNameMap()[p.getString('theme_mode')] ?? ThemeMode.system,
    );
  }

  Future<void> save(AppSettings s) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('theme_mode', s.themeMode.name);
    state = AsyncData(s);
  }
}

final settingsProvider = AsyncNotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);
