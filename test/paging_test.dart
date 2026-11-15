import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:physio_app/core/providers.dart';
import 'package:physio_app/data/models/paging.dart';
import 'package:physio_app/data/models/session.dart';
import 'package:physio_app/data/repositories/mock_physio_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lưu 1 buổi tập mới (giả lập buổi vừa tập xong trong lúc người dùng đang cuộn).
Future<void> _insertNewSession(String id) async {
  final prefs = await SharedPreferences.getInstance();
  final s = SessionResult(
    id: id,
    assignmentId: 'a1',
    exerciseId: 'ex_elk',
    exerciseName: 'Mới',
    startedAt: DateTime.now(),
    durationSeconds: 60,
    targetSets: 1,
    targetReps: 1,
    completedReps: 1,
    correctReps: 1,
    incompleteReps: 0,
    score: 100,
    status: SessionStatus.completed,
  );
  await prefs.setStringList('mock_sessions', [
    jsonEncode(s.toJson()),
    ...prefs.getStringList('mock_sessions') ?? [],
  ]);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final repo = MockPhysioRepository(latency: Duration.zero);

  Future<List<String>> readAll(SessionQuery q) async {
    final ids = <String>[];
    String? cursor;
    do {
      final r = await repo.getSessions(q, cursor: cursor, pageSize: 20);
      ids.addAll(r.items.map((e) => e.id));
      cursor = r.nextCursor;
    } while (cursor != null);
    return ids;
  }

  test('các trang nối nhau đủ, không trùng, mới nhất trước', () async {
    const q = SessionQuery();
    final first = await repo.getSessions(q, pageSize: 20);
    expect(first.items.length, 20);
    expect(first.hasMore, isTrue);

    final ids = await readAll(q);
    expect(ids.length, first.total);
    expect(ids.toSet().length, ids.length);
  });

  test('có buổi mới chen vào giữa chừng: không lặp, không sót', () async {
    const q = SessionQuery();
    final p1 = await repo.getSessions(q, pageSize: 20);
    await _insertNewSession('new_1'); // offset sẽ đẩy lệch 1 bản ghi
    final p2 = await repo.getSessions(q, cursor: p1.nextCursor, pageSize: 20);

    final ids = [...p1.items, ...p2.items].map((e) => e.id).toList();
    expect(ids.toSet().length, ids.length, reason: 'không lặp bản ghi');
    expect(p2.items.first.startedAt.isAfter(p1.items.last.startedAt), isFalse);
    expect(ids.contains('new_1'), isFalse, reason: 'buổi mới nằm ở đầu, chỉ hiện khi làm mới');
  });

  test('danh sách chỉ trả bản rút gọn, chi tiết lấy riêng', () async {
    final r = await repo.getSessions(const SessionQuery(), pageSize: 5);
    expect(r.items.every((s) => s.reps.isEmpty && s.errorCounts.isEmpty), isTrue);
  });

  test('lọc theo khoảng ngày và bài tập', () async {
    final from = DateTime.now().subtract(const Duration(days: 6));
    final q = SessionQuery(from: from, exerciseId: 'ex_elk');
    final r = await repo.getSessions(q, pageSize: 1000);
    expect(r.items, isNotEmpty);
    for (final s in r.items) {
      expect(s.exerciseId, 'ex_elk');
      expect(s.startedAt.isBefore(DateTime(from.year, from.month, from.day)), isFalse);
    }
  });

  test('số tổng hợp khớp với danh sách', () async {
    final q = SessionQuery(from: DateTime.now().subtract(const Duration(days: 29)));
    final list = (await repo.getSessions(q, pageSize: 1000)).items;
    final s = await repo.getProgressSummary(q);
    expect(s.totalSessions, list.length);
    expect(s.totalReps, list.fold<int>(0, (a, e) => a + e.completedReps));
    expect(s.daily.fold<int>(0, (a, d) => a + d.sessions), list.length);
  });

  test('HistoryListController tải thêm đến hết rồi dừng', () async {
    final c = ProviderContainer(overrides: [repositoryProvider.overrideWithValue(repo)]);
    addTearDown(c.dispose);
    final q = SessionQuery(from: DateTime.now().subtract(const Duration(days: 29)));
    final provider = historyListProvider(q);
    final sub = c.listen(provider, (_, _) {}); // giữ provider autoDispose sống

    var page = await c.read(provider.future);
    expect(page.items.length, HistoryListController.pageSize);
    while (page.hasMore) {
      await c.read(provider.notifier).loadMore();
      page = c.read(provider).value!;
    }
    expect(page.items.length, page.total);
    expect(page.items.map((e) => e.id).toSet().length, page.total);

    await c.read(provider.notifier).loadMore(); // hết dữ liệu: không đổi
    expect(c.read(provider).value!.items.length, page.total);
    sub.close();
  });

  test('đổi bộ lọc khi đang tải thêm: bỏ kết quả cũ, không lỗi', () async {
    final c = ProviderContainer(overrides: [repositoryProvider.overrideWithValue(repo)]);
    addTearDown(c.dispose);
    const q = SessionQuery();
    final sub = c.listen(historyListProvider(q), (_, _) {});
    await c.read(historyListProvider(q).future);

    final pending = c.read(historyListProvider(q).notifier).loadMore();
    sub.close(); // rời bộ lọc cũ -> provider autoDispose bị huỷ
    await Future<void>.delayed(Duration.zero);
    await expectLater(pending, completes);
  });
}
