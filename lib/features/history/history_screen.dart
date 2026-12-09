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

  int get _extraFilterCount =>
      (_filter.exerciseCode != null ? 1 : 0) + (_filter.status != null ? 1 : 0);

  Future<void> _openFilterSheet(Map<String, String> names) async {
    final result = await showModalBottomSheet<HistoryFilter>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FilterSheet(initial: _filter, names: names),
    );
    if (result != null && mounted) {
      _setFilter(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(historyListProvider(_filter));
    final names = ref.watch(exerciseNamesProvider);
    final scheme = Theme.of(context).colorScheme;
    final hasAnyFilter =
        _filter.exerciseCode != null || _filter.mode != null || _filter.status != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lịch sử tập luyện'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Badge(
              isLabelVisible: _extraFilterCount > 0,
              label: Text('$_extraFilterCount'),
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => _openFilterSheet(names),
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: const Text('Lọc'),
              ),
            ),
          ),
        ],
      ),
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
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          // Chọn một trong các hình thức: màu nền đã thể hiện lựa chọn
                          FilterChip(
                            showCheckmark: false,
                            label: const Text('Tất cả hình thức'),
                            selected: _filter.mode == null,
                            onSelected: (_) => _setFilter((
                              exerciseCode: _filter.exerciseCode,
                              mode: null,
                              status: _filter.status,
                            )),
                          ),
                          const SizedBox(width: 8),
                          for (final m in SessionMode.values) ...[
                            FilterChip(
                              showCheckmark: false,
                              label: Text(m.label),
                              selected: _filter.mode == m,
                              onSelected: (selected) => _setFilter((
                                exerciseCode: _filter.exerciseCode,
                                mode: selected ? m : null,
                                status: _filter.status,
                              )),
                            ),
                            const SizedBox(width: 8),
                          ],
                          if (_filter.exerciseCode != null) ...[
                            InputChip(
                              label: Text(names[_filter.exerciseCode] ?? _filter.exerciseCode!),
                              onDeleted: () => _setFilter((
                                exerciseCode: null,
                                mode: _filter.mode,
                                status: _filter.status,
                              )),
                            ),
                            const SizedBox(width: 8),
                          ],
                          if (_filter.status != null)
                            InputChip(
                              label: Text(_filter.status!.label),
                              onDeleted: () => _setFilter((
                                exerciseCode: _filter.exerciseCode,
                                mode: _filter.mode,
                                status: null,
                              )),
                            ),
                        ],
                      ),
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
                  ? [
                      SliverToBoxAdapter(
                        child: EmptyView(
                          icon: Icons.history_rounded,
                          title: 'Chưa có buổi tập phù hợp',
                          message: hasAnyFilter
                              ? 'Thử bỏ bớt điều kiện lọc để xem thêm kết quả.'
                              : 'Các buổi tập sau khi hoàn thành sẽ hiển thị tại đây.',
                          action: hasAnyFilter
                              ? FilledButton.tonalIcon(
                                  onPressed: () => _setFilter(noHistoryFilter),
                                  icon: const Icon(Icons.filter_alt_off_outlined),
                                  label: const Text('Xoá bộ lọc'),
                                )
                              : null,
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
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                        sliver: SliverToBoxAdapter(
                          child: _Footer(
                            page: page,
                            filter: _filter,
                            mutedColor: scheme.onSurfaceVariant,
                          ),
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

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial, required this.names});
  final HistoryFilter initial;
  final Map<String, String> names;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late String? _exerciseCode = widget.names.containsKey(widget.initial.exerciseCode)
      ? widget.initial.exerciseCode
      : null;
  late SessionMode? _mode = widget.initial.mode;
  late SessionStatus? _status = widget.initial.status;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Lọc lịch sử tập luyện',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _exerciseCode = null;
                    _mode = null;
                    _status = null;
                  }),
                  child: const Text('Đặt lại'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _exerciseCode,
              decoration: const InputDecoration(labelText: 'Bài tập'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Tất cả bài tập')),
                for (final e in widget.names.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) => setState(() => _exerciseCode = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<SessionMode?>(
              initialValue: _mode,
              decoration: const InputDecoration(labelText: 'Hình thức'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Tất cả hình thức')),
                for (final m in SessionMode.values)
                  DropdownMenuItem(value: m, child: Text(m.label)),
              ],
              onChanged: (v) => setState(() => _mode = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<SessionStatus?>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Trạng thái'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Tất cả trạng thái')),
                for (final st in SessionStatus.values)
                  DropdownMenuItem(value: st, child: Text(st.label)),
              ],
              onChanged: (v) => setState(() => _status = v),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.pop<HistoryFilter>(context, (
                exerciseCode: _exerciseCode,
                mode: _mode,
                status: _status,
              )),
              child: const Text('Áp dụng bộ lọc'),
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
        : _capitalize(DateFormat('EEEE, dd/MM/yyyy', 'vi').format(d));
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  static String _capitalize(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
}

class _Footer extends ConsumerWidget {
  const _Footer({required this.page, required this.filter, required this.mutedColor});
  final HistoryPage page;
  final HistoryFilter filter;
  final Color mutedColor;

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
        style: TextStyle(color: mutedColor, fontSize: 12),
      ),
    );
  }
}
