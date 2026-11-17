import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:physio_app/core/providers.dart';
import 'package:physio_app/data/models/app_notification.dart';
import 'package:physio_app/data/models/session.dart';
import 'package:physio_app/data/repositories/mock_physio_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

SessionResult _session(SessionStatus status) => SessionResult(
      id: '',
      assignmentId: 'a1',
      exerciseId: 'ex_elk',
      exerciseName: 'Kéo giãn bên',
      startedAt: DateTime.now(),
      durationSeconds: 60,
      targetSets: 1,
      targetReps: 8,
      completedReps: 3,
      correctReps: 2,
      incompleteReps: 0,
      score: 40,
      status: status,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  MockPhysioRepository repo() => MockPhysioRepository(latency: Duration.zero);

  test('phân trang đủ, không trùng, mới nhất trước', () async {
    final r = repo();
    final all = <AppNotification>[];
    String? cursor;
    do {
      final p = await r.getNotifications(cursor: cursor, pageSize: 7);
      all.addAll(p.items);
      cursor = p.nextCursor;
    } while (cursor != null);
    expect(all.length, greaterThan(20));
    expect(all.map((n) => n.id).toSet().length, all.length);
    for (var i = 1; i < all.length; i++) {
      expect(all[i].createdAt.isAfter(all[i - 1].createdAt), isFalse);
    }
  });

  test('có đủ các nguồn thông báo', () async {
    final items = (await repo().getNotifications(pageSize: 1000)).items;
    expect(items.map((n) => n.type).toSet(), containsAll(NotificationType.values));
  });

  test('đánh dấu đã đọc làm giảm số chưa đọc; lọc chưa đọc đúng', () async {
    final r = repo();
    final before = await r.getUnreadNotificationCount();
    expect(before, greaterThan(0));
    final unread = (await r.getNotifications(unreadOnly: true, pageSize: 1000)).items;
    expect(unread.length, before);
    expect(unread.every((n) => !n.read), isTrue);

    await r.markNotificationRead(unread.first.id);
    expect(await r.getUnreadNotificationCount(), before - 1);
  });

  test('đọc tất cả theo mốc thời gian: thông báo đến sau vẫn chưa đọc', () async {
    final r = repo();
    await r.markAllNotificationsRead();
    expect(await r.getUnreadNotificationCount(), 0);

    await Future<void>.delayed(const Duration(milliseconds: 5));
    await r.submitSession(_session(SessionStatus.completed), null);
    expect(await r.getUnreadNotificationCount(), 1);
  });

  test('lưu buổi dừng do đau sinh 2 thông báo, mở đúng buổi tập', () async {
    final r = repo();
    final before = await r.getUnreadNotificationCount();
    final saved = await r.submitSession(_session(SessionStatus.painStopped), null);
    expect(await r.getUnreadNotificationCount(), before + 2);

    final top = (await r.getNotifications(pageSize: 2)).items;
    expect(top.map((n) => n.type).toSet(),
        {NotificationType.aiResult, NotificationType.painReport});
    expect(top.every((n) => n.safeRoute == '/session/${saved.id}'), isTrue);
  });

  test('chỉ mở đường dẫn nội bộ, loại mới không làm vỡ app', () {
    AppNotification n(String? route) => AppNotification(
        id: 'x', type: NotificationType.system, title: '', body: '',
        createdAt: DateTime(2026), route: route);
    expect(n('/session/1').safeRoute, '/session/1');
    expect(n('https://evil.example').safeRoute, isNull);
    expect(n('//evil.example').safeRoute, isNull);
    expect(NotificationTypeX.parse('loai_moi_cua_server'), NotificationType.system);
  });

  test('controller: đánh dấu đã đọc cập nhật ngay danh sách và chuông', () async {
    final c = ProviderContainer(overrides: [repositoryProvider.overrideWithValue(repo())]);
    addTearDown(c.dispose);
    final p = notificationListProvider(false);
    final sub = c.listen(p, (_, _) {});
    final before = await c.read(unreadNotificationCountProvider.future);

    final page = await c.read(p.future);
    final target = page.items.firstWhere((n) => !n.read);
    final pending = c.read(p.notifier).markRead(target.id);
    // Giao diện đổi ngay, chưa cần chờ server
    expect(c.read(p).value!.items.firstWhere((n) => n.id == target.id).read, isTrue);
    await pending;
    expect(await c.read(unreadNotificationCountProvider.future), before - 1);
    sub.close();
  });
}
