import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:physio_app/core/providers.dart';
import 'package:physio_app/data/models/paging.dart';
import 'package:physio_app/data/models/session.dart';
import 'package:physio_app/data/repositories/mock_physio_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ~5.000 buổi trong ~4 năm (3-4 buổi/ngày).
List<SessionResult> _bigHistory() {
  final now = DateTime.now();
  return [
    for (var i = 0; i < 5000; i++)
      SessionResult(
        id: 'b${i.toString().padLeft(5, '0')}',
        assignmentId: 'a${i % 4 + 1}',
        exerciseId: 'ex_${i % 4}',
        exerciseName: 'Bài ${i % 4}',
        startedAt: now.subtract(Duration(hours: 7 * i + 1)),
        durationSeconds: 300,
        targetSets: 2,
        targetReps: 20,
        completedReps: 18,
        correctReps: 15,
        incompleteReps: 2,
        score: 80,
        status: SessionStatus.completed,
      ),
  ];
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final data = _bigHistory();
  final repo = MockPhysioRepository(seedSessions: data, latency: Duration.zero);

  test('đọc hết 5.000 buổi theo con trỏ: đủ, không trùng', () async {
    final ids = <String>{};
    String? cursor;
    var pages = 0;
    do {
      final r = await repo.getSessions(const SessionQuery(), cursor: cursor, pageSize: 100);
      ids.addAll(r.items.map((e) => e.id));
      cursor = r.nextCursor;
      pages++;
    } while (cursor != null);
    expect(ids.length, 5000);
    expect(pages, 50);
  });

  test('danh mục tháng: tổng số buổi khớp, tháng mới nhất trước', () async {
    final months = await repo.getSessionMonths();
    expect(months.fold<int>(0, (a, m) => a + m.count), 5000);
    for (var i = 1; i < months.length; i++) {
      expect(months[i - 1].month.isAfter(months[i].month), isTrue);
    }
  });

  test('biểu đồ "Tất cả" gộp theo tháng: vài chục điểm thay vì hàng nghìn', () async {
    const q = SessionQuery();
    expect(bucketFor(q), StatBucket.month);
    final s = await repo.getProgressSummary(q, bucket: bucketFor(q));
    expect(s.daily.length, lessThan(60));
    expect(s.daily.fold<int>(0, (a, d) => a + d.sessions), 5000);
  });

  test('mức gộp theo độ dài khoảng lọc', () {
    final now = DateTime.now();
    expect(bucketFor(SessionQuery(from: now.subtract(const Duration(days: 30)))), StatBucket.day);
    expect(bucketFor(SessionQuery(from: now.subtract(const Duration(days: 200)))), StatBucket.week);
    expect(bucketFor(SessionQuery(from: now.subtract(const Duration(days: 800)))), StatBucket.month);
  });

  test('danh sách dừng ở giới hạn bộ nhớ, không tải mãi', () async {
    final c = ProviderContainer(overrides: [repositoryProvider.overrideWithValue(repo)]);
    addTearDown(c.dispose);
    const q = SessionQuery();
    final p = historyListProvider(q);
    final sub = c.listen(p, (_, _) {});

    var page = await c.read(p.future);
    var calls = 0;
    while (!page.reachedCap && page.hasMore && calls++ < 100) {
      await c.read(p.notifier).loadMore();
      page = c.read(p).value!;
    }
    expect(page.items.length, HistoryListController.maxItems);
    expect(page.reachedCap, isTrue);
    expect(page.total, 5000);

    await c.read(p.notifier).loadMore(); // đã chạm trần: không tải thêm
    expect(c.read(p).value!.items.length, HistoryListController.maxItems);
    sub.close();
  });

  test('chọn một tháng cũ: tải ngay buổi của tháng đó, không qua các trang mới hơn', () async {
    final months = await repo.getSessionMonths();
    final old = months[months.length ~/ 2].month;
    final q = SessionQuery(from: old, to: DateTime(old.year, old.month + 1, 0));
    final r = await repo.getSessions(q, pageSize: 20);
    expect(r.items, isNotEmpty);
    expect(r.items.every((s) => s.startedAt.year == old.year && s.startedAt.month == old.month),
        isTrue);
  });
}
