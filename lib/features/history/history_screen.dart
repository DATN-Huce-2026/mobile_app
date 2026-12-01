import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/session.dart';
import '../../shared/widgets.dart';
import 'session_tile.dart';

/// Lịch sử buổi tập (GET /api/sessions/me), tải dần khi cuộn, lọc theo bài / hình thức / trạng thái.
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  HistoryFilter _filter = noHistoryFilter;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      // Còn cách đáy 400px thì tải trang tiếp (controller tự chặn gọi chồng)
      if (_scroll.position.extentAfter < 400) {
        ref.read(historyListProvider(_filter).notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _setFilter(HistoryFilter f) {
    setState(() => _filter = f);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(historyListProvider(_filter));
    final names = ref.watch(exerciseNamesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Lịch sử tập luyện')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(historyListProvider(_filter));
          await ref.read(historyListProvider(_filter).future);
        },
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              sliver: SliverToBoxAdapter(
                child: Column(
                  children: [
                    DropdownButtonFormField<String?>(
                      key: ValueKey(names.length), // cập nhật khi tải xong danh sách bài
                      initialValue: names.containsKey(_filter.exerciseCode)
                          ? _filter.exerciseCode
                          : null,
                      decoration: const InputDecoration(
                        labelText: 'Bài tập',
                        contentPadding: EdgeInsets.symmetric(horizontal: 12),
                      ),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('Tất cả bài tập')),
                        for (final e in names.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: (v) =>
                          _setFilter((exerciseCode: v, mode: _filter.mode, status: _filter.status)),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<SessionMode?>(
                            initialValue: _filter.mode,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Hình thức',
                              contentPadding: EdgeInsets.symmetric(horizontal: 12),
                            ),
                            items: [
                              const DropdownMenuItem(value: null, child: Text('Tất cả')),
                              for (final m in SessionMode.values)
                                DropdownMenuItem(value: m, child: Text(m.label)),
                            ],
                            onChanged: (v) => _setFilter((
                              exerciseCode: _filter.exerciseCode,
                              mode: v,
                              status: _filter.status,
                            )),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<SessionStatus?>(
                            initialValue: _filter.status,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Trạng thái',
                              contentPadding: EdgeInsets.symmetric(horizontal: 12),
                            ),
                            items: [
                              const DropdownMenuItem(value: null, child: Text('Tất cả')),
                              for (final st in SessionStatus.values)
                                DropdownMenuItem(value: st, child: Text(st.label)),
                            ],
                            onChanged: (v) => _setFilter((
                              exerciseCode: _filter.exerciseCode,
                              mode: _filter.mode,
                              status: v,
                            )),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            ...history.when(
              loading: () => const [
                SliverFillRemaining(child: Center(child: CircularProgressIndicator())),
              ],
              error: (e, _) => [
                SliverToBoxAdapter(
                  child: ErrorView(
                    message: '$e',
                    onRetry: () => ref.invalidate(historyListProvider(_filter)),
                  ),
                ),
              ],
              data: (page) => page.items.isEmpty
                  ? const [
                      SliverToBoxAdapter(
                        child: EmptyView(
                          icon: Icons.history,
                          message: 'Không có buổi tập nào phù hợp.',
                        ),
                      ),
                    ]
                  : [
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverList.builder(
                          itemCount: page.items.length,
                          itemBuilder: (_, i) {
                            final s = page.items[i];
                            // Tiêu đề ngày ở buổi đầu tiên của mỗi ngày
                            final newDay =
                                i == 0 || !sameDay(page.items[i - 1].createdAt, s.createdAt);
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (newDay) _DayHeader(date: s.createdAt),
                                SessionTile(session: s, exerciseNames: names, showDate: false),
                              ],
                            );
                          },
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        sliver: SliverToBoxAdapter(
                          child: _Footer(page: page, filter: _filter),
                        ),
                      ),
                    ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.date});
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final d = dateOnly(date);
    final label = d == today
        ? 'Hôm nay'
        : d == today.subtract(const Duration(days: 1))
        ? 'Hôm qua'
        : DateFormat('EEEE, dd/MM/yyyy', 'vi').format(d);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class _Footer extends ConsumerWidget {
  const _Footer({required this.page, required this.filter});
  final HistoryPage page;
  final HistoryFilter filter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (page.loadingMore) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }
    if (page.loadMoreError != null || page.hasMore) {
      return Center(
        child: TextButton.icon(
          onPressed: () => ref.read(historyListProvider(filter).notifier).loadMore(),
          icon: const Icon(Icons.refresh),
          label: Text(page.loadMoreError != null ? 'Không tải được, thử lại' : 'Xem thêm'),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Text(
        'Đã hiển thị tất cả ${page.items.length} buổi tập',
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
      ),
    );
  }
}
