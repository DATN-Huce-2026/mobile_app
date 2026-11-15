import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/paging.dart';
import '../../data/models/session.dart';
import '../../shared/widgets.dart';

/// Tiến độ: thống kê + biểu đồ (dữ liệu tổng hợp) và lịch sử (phân trang).
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  static const _all = 0; // giá trị segment "Tất cả"
  int? _days = 30; // null khi đang xem theo tháng
  DateTime? _month; // tháng đang xem (ngày 1), ưu tiên hơn _days
  String? _exerciseId; // null = tất cả bài
  final _scroll = ScrollController();
  bool _showToTop = false;

  /// Bộ lọc ứng với lựa chọn hiện tại; mỗi bộ lọc là một danh sách riêng.
  SessionQuery get _query {
    final m = _month;
    if (m != null) {
      return SessionQuery(
          from: m, to: DateTime(m.year, m.month + 1, 0), exerciseId: _exerciseId);
    }
    if (_days == _all) return SessionQuery(exerciseId: _exerciseId);
    return SessionQuery(
      from: dateOnly(DateTime.now()).subtract(Duration(days: _days! - 1)),
      exerciseId: _exerciseId,
    );
  }

  /// Chọn tháng từ danh mục (server đếm sẵn), danh sách bắt đầu ngay tại tháng đó.
  Future<void> _pickMonth() async {
    final m = await showMonthPicker(context, exerciseId: _exerciseId, selected: _month);
    if (m == null || !mounted) return;
    setState(() {
      _month = m;
      _days = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    // Còn cách đáy 400px thì tải trang tiếp (controller tự chặn gọi chồng)
    if (_scroll.position.extentAfter < 400) {
      ref.read(historyListProvider(_query).notifier).loadMore();
    }
    // Cuộn xa thì hiện nút về đầu; chỉ setState khi trạng thái đổi
    final show = _scroll.offset > 1500;
    if (show != _showToTop) setState(() => _showToTop = show);
  }

  Future<void> _refresh() async {
    final q = _query;
    ref.invalidate(progressSummaryProvider(q));
    ref.invalidate(historyListProvider(q));
    await ref.read(historyListProvider(q).future);
  }

  @override
  Widget build(BuildContext context) {
    final q = _query;
    final summary = ref.watch(progressSummaryProvider(q));
    final history = ref.watch(historyListProvider(q));

    return Scaffold(
      appBar: AppBar(title: const Text('Tiến độ & lịch sử')),
      floatingActionButton: _showToTop
          ? FloatingActionButton.small(
              tooltip: 'Về đầu trang',
              onPressed: () => _scroll.animateTo(0,
                  duration: const Duration(milliseconds: 400), curve: Curves.easeOut),
              child: const Icon(Icons.arrow_upward),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              sliver: SliverList.list(children: [
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  emptySelectionAllowed: true, // không chọn khi đang xem theo tháng
                  segments: const [
                    ButtonSegment(value: 7, label: Text('7 ngày')),
                    ButtonSegment(value: 30, label: Text('30 ngày')),
                    ButtonSegment(value: 90, label: Text('90 ngày')),
                    ButtonSegment(value: _all, label: Text('Tất cả')),
                  ],
                  selected: {?_days},
                  onSelectionChanged: (s) {
                    if (s.isEmpty) return;
                    setState(() {
                      _days = s.first;
                      _month = null;
                    });
                  },
                ),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: _month == null
                        ? OutlinedButton.icon(
                            onPressed: _pickMonth,
                            icon: const Icon(Icons.calendar_month),
                            label: const Text('Xem theo tháng'),
                          )
                        : FilledButton.tonalIcon(
                            onPressed: _pickMonth,
                            icon: const Icon(Icons.calendar_month),
                            label: Text('Tháng ${DateFormat('MM/yyyy').format(_month!)}'),
                          ),
                  ),
                  if (_month != null)
                    IconButton(
                      tooltip: 'Bỏ chọn tháng',
                      onPressed: () => setState(() {
                        _month = null;
                        _days = 30;
                      }),
                      icon: const Icon(Icons.close),
                    ),
                ]),
                const SizedBox(height: 8),
                _ExerciseFilter(
                  value: _exerciseId,
                  exercises: summary.value?.exercises ?? const {},
                  onChanged: (v) => setState(() => _exerciseId = v),
                ),
                const SizedBox(height: 12),
                _SummarySection(summary: summary, query: q),
                SectionTitle(
                  'Lịch sử${history.value == null ? '' : ' (${history.value!.total})'}',
                ),
              ]),
            ),
            ..._historySlivers(history),
          ],
        ),
      ),
    );
  }

  List<Widget> _historySlivers(AsyncValue<HistoryPage> history) {
    const pad = EdgeInsets.fromLTRB(16, 0, 16, 24);
    return history.when(
      loading: () => const [
        SliverToBoxAdapter(
          child: Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
        ),
      ],
      error: (e, _) => [
        SliverToBoxAdapter(
          child: ErrorView(
              message: '$e', onRetry: () => ref.invalidate(historyListProvider(_query))),
        ),
      ],
      data: (page) {
        if (page.items.isEmpty) {
          return const [
            SliverToBoxAdapter(
              child: EmptyView(
                  icon: Icons.history, message: 'Không có buổi tập trong khoảng thời gian này.'),
            ),
          ];
        }
        return [
          SliverPadding(
            padding: pad.copyWith(bottom: 0),
            sliver: SliverList.builder(
              itemCount: page.items.length,
              itemBuilder: (_, i) {
                final s = page.items[i];
                // Tiêu đề ngày ở buổi đầu tiên của mỗi ngày
                final newDay = i == 0 || !sameDay(page.items[i - 1].startedAt, s.startedAt);
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (newDay) _DayHeader(date: s.startedAt),
                  _SessionTile(session: s),
                ]);
              },
            ),
          ),
          SliverPadding(
            padding: pad,
            sliver: SliverToBoxAdapter(child: _ListFooter(page: page, query: _query, onPickMonth: _pickMonth)),
          ),
        ];
      },
    );
  }
}

/// Cuối danh sách: đang tải / lỗi + thử lại / đã hết.
class _ListFooter extends ConsumerWidget {
  const _ListFooter({required this.page, required this.query, required this.onPickMonth});
  final HistoryPage page;
  final SessionQuery query;
  final VoidCallback onPickMonth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    if (page.loadingMore) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))),
      );
    }
    if (page.loadMoreError != null) {
      return Center(
        child: TextButton.icon(
          onPressed: () => ref.read(historyListProvider(query).notifier).loadMore(),
          icon: const Icon(Icons.refresh),
          label: const Text('Không tải được, thử lại'),
        ),
      );
    }
    if (page.reachedCap) {
      // Đủ giới hạn bộ nhớ: không tải tiếp, chuyển sang xem theo tháng
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            Text(
              'Đang hiển thị ${page.items.length} buổi gần nhất trên tổng ${page.total} buổi.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: onPickMonth,
              icon: const Icon(Icons.calendar_month),
              label: const Text('Chọn tháng để xem buổi cũ hơn'),
            ),
          ]),
        ),
      );
    }
    if (page.hasMore) {
      // Màn hình cao, danh sách chưa đủ dài để cuộn thì cho bấm tải thêm
      return Center(
        child: TextButton(
          onPressed: () => ref.read(historyListProvider(query).notifier).loadMore(),
          child: Text('Xem thêm (${page.items.length}/${page.total})'),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Text('Đã hiển thị tất cả ${page.total} buổi tập',
          textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12)),
    );
  }
}

class _ExerciseFilter extends StatelessWidget {
  const _ExerciseFilter({required this.value, required this.exercises, required this.onChanged});
  final String? value;
  final Map<String, String> exercises;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String?>(
      // key theo danh sách bài để cập nhật khi summary tải xong
      key: ValueKey(exercises.length),
      initialValue: exercises.containsKey(value) ? value : null,
      decoration: const InputDecoration(
          labelText: 'Bài tập', contentPadding: EdgeInsets.symmetric(horizontal: 12)),
      items: [
        const DropdownMenuItem(value: null, child: Text('Tất cả bài tập')),
        for (final e in exercises.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
      ],
      onChanged: onChanged,
    );
  }
}

class _SummarySection extends StatelessWidget {
  const _SummarySection({required this.summary, required this.query});
  final AsyncValue<ProgressSummary> summary;
  final SessionQuery query;

  @override
  Widget build(BuildContext context) {
    final s = summary.value;
    if (s == null) {
      return summary.hasError
          ? ErrorView(message: '${summary.error}')
          : const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()));
    }
    // "Tất cả" không có from: trục X bắt đầu từ khoảng đầu tiên có dữ liệu
    final today = dateOnly(DateTime.now());
    final from = query.from ?? (s.daily.isEmpty ? today : s.daily.first.date);
    final to = query.to ?? today;
    final axis = _Axis(s.bucket, from, to);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: StatTile(
                label: 'Buổi tập', value: '${s.totalSessions}', icon: Icons.event_available)),
        const SizedBox(width: 8),
        Expanded(
          child: StatTile(
            label: 'Điểm TB',
            value: s.avgScore.toStringAsFixed(0),
            icon: Icons.star_outline,
            color: scoreColor(s.avgScore),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: StatTile(label: 'Rep đạt', value: '${s.totalReps}', icon: Icons.fitness_center)),
      ]),
      if (s.painStops > 0) ...[
        const SizedBox(height: 8),
        Card(
          color: Theme.of(context).colorScheme.errorContainer,
          child: ListTile(
            leading: const Icon(Icons.pan_tool, color: AppColors.danger),
            title: Text('${s.painStops} buổi dừng do đau'),
            subtitle: const Text('Bác sĩ đã được thông báo'),
          ),
        ),
      ],
      SectionTitle('Điểm trung bình theo ${s.bucket.label}'),
      Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 20, 20, 8),
          child: SizedBox(height: 200, child: _ScoreChart(daily: s.daily, axis: axis)),
        ),
      ),
      SectionTitle('Rep đúng chuẩn / tổng rep theo ${s.bucket.label}'),
      Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 20, 20, 8),
          child: SizedBox(height: 180, child: _RepChart(daily: s.daily, axis: axis)),
        ),
      ),
    ]);
  }
}

/// Trục X theo mức gộp: vị trí mỗi khoảng và nhãn ngày/tháng.
class _Axis {
  _Axis(this.bucket, this.from, this.to);
  final StatBucket bucket;
  final DateTime from;
  final DateTime to;

  int get count => bucket.offset(from, to) + 1; // số khoảng trên trục
  double x(DateTime d) => bucket.offset(from, d).toDouble();

  DateTime dateAt(int i) => switch (bucket) {
        StatBucket.day => bucket.startOf(from).add(Duration(days: i)),
        StatBucket.week => bucket.startOf(from).add(Duration(days: 7 * i)),
        StatBucket.month => DateTime(from.year, from.month + i),
      };

  // Khoảng 5-6 nhãn dù trục dài bao nhiêu
  Widget title(double v, TitleMeta meta) {
    final i = v.toInt();
    final step = (count / 5).ceil().clamp(1, 1 << 20);
    if (v != i || i % step != 0 || i < 0 || i >= count) return const SizedBox.shrink();
    final d = dateAt(i);
    final text = bucket == StatBucket.month ? DateFormat('MM/yy').format(d) : fmtShortDate(d);
    return SideTitleWidget(meta: meta, child: Text(text, style: const TextStyle(fontSize: 10)));
  }

  FlTitlesData titles({double? leftInterval}) => FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        leftTitles: AxisTitles(
            sideTitles: SideTitles(showTitles: true, interval: leftInterval, reservedSize: 40)),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
              showTitles: true, interval: 1, reservedSize: 24, getTitlesWidget: title),
        ),
      );
}

class _ScoreChart extends StatelessWidget {
  const _ScoreChart({required this.daily, required this.axis});
  final List<DailyStat> daily;
  final _Axis axis;

  @override
  Widget build(BuildContext context) {
    final spots = [for (final d in daily) FlSpot(axis.x(d.date), d.avgScore)];
    if (spots.isEmpty) return const Center(child: Text('Không có dữ liệu'));
    final color = Theme.of(context).colorScheme.primary;
    return LineChart(LineChartData(
      minX: 0,
      maxX: (axis.count - 1).clamp(1, 1 << 20).toDouble(),
      minY: 0,
      maxY: 100,
      gridData: const FlGridData(drawVerticalLine: false, horizontalInterval: 25),
      borderData: FlBorderData(show: false),
      titlesData: axis.titles(leftInterval: 25),
      lineBarsData: [
        LineChartBarData(
          spots: spots,
          isCurved: true,
          preventCurveOverShooting: true,
          color: color,
          barWidth: 3,
          dotData: FlDotData(show: spots.length <= 40),
          belowBarData: BarAreaData(show: true, color: color.withValues(alpha: 0.12)),
        ),
      ],
    ));
  }
}

class _RepChart extends StatelessWidget {
  const _RepChart({required this.daily, required this.axis});
  final List<DailyStat> daily;
  final _Axis axis;

  @override
  Widget build(BuildContext context) {
    final byIndex = {for (final d in daily) axis.x(d.date).toInt(): d};
    final n = axis.count;
    final width = n > 60 ? 2.5 : (n > 20 ? 6.0 : 12.0);
    return BarChart(BarChartData(
      gridData: const FlGridData(drawVerticalLine: false),
      borderData: FlBorderData(show: false),
      titlesData: axis.titles(),
      barGroups: [
        for (var i = 0; i < n; i++)
          BarChartGroupData(x: i, barRods: [
            BarChartRodData(
              toY: (byIndex[i]?.completedReps ?? 0).toDouble(),
              width: width,
              borderRadius: BorderRadius.circular(2),
              rodStackItems: [
                BarChartRodStackItem(
                    0, (byIndex[i]?.correctReps ?? 0).toDouble(), AppColors.success),
                BarChartRodStackItem((byIndex[i]?.correctReps ?? 0).toDouble(),
                    (byIndex[i]?.completedReps ?? 0).toDouble(), AppColors.warning),
              ],
            ),
          ]),
      ],
    ));
  }
}

/// Bảng chọn tháng: danh mục tháng + số buổi do server đếm sẵn, nhóm theo năm.
Future<DateTime?> showMonthPicker(
  BuildContext context, {
  String? exerciseId,
  DateTime? selected,
}) {
  return showModalBottomSheet<DateTime>(
    context: context,
    useRootNavigator: true, // phủ lên cả thanh điều hướng dưới
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (context, scroll) => Consumer(builder: (context, ref, _) {
        final months = ref.watch(sessionMonthsProvider(exerciseId));
        return months.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorView(message: '$e'),
          data: (list) {
            if (list.isEmpty) {
              return const EmptyView(icon: Icons.event_busy, message: 'Chưa có buổi tập nào.');
            }
            return ListView.builder(
              controller: scroll,
              itemCount: list.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) {
                  return const Padding(
                    padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Text('Chọn tháng',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  );
                }
                final m = list[i - 1];
                final newYear = i == 1 || list[i - 2].month.year != m.month.year;
                final isSel = selected != null &&
                    selected.year == m.month.year &&
                    selected.month == m.month.month;
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (newYear)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                      child: Text('Năm ${m.month.year}',
                          style: Theme.of(context).textTheme.labelLarge),
                    ),
                  ListTile(
                    selected: isSel,
                    leading: const Icon(Icons.calendar_month_outlined),
                    title: Text('Tháng ${m.month.month}/${m.month.year}'),
                    trailing: Text('${m.count} buổi'),
                    onTap: () => Navigator.pop(context, m.month),
                  ),
                ]);
              },
            );
          },
        );
      }),
    ),
  );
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
      child: Text(label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant)),
    );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({required this.session});
  final SessionResult session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final pain = s.status == SessionStatus.painStopped;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        // Không truyền dữ liệu rút gọn: màn chi tiết tự tải bản đầy đủ theo id
        onTap: () => context.push('/session/${s.id}'),
        leading: CircleAvatar(
          backgroundColor: (pain ? AppColors.danger : scoreColor(s.score)).withValues(alpha: 0.15),
          child: pain
              ? const Icon(Icons.pan_tool, color: AppColors.danger, size: 20)
              : Text(s.score.toStringAsFixed(0),
                  style: TextStyle(color: scoreColor(s.score), fontWeight: FontWeight.w700)),
        ),
        title: Text(s.exerciseName, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
            '${DateFormat.Hm().format(s.startedAt)} · ${s.completedReps}/${s.targetReps} rep · ${s.status.label}'),
        trailing: s.doctorComment != null
            ? const Icon(Icons.chat_bubble_outline, size: 18)
            : const Icon(Icons.chevron_right),
      ),
    );
  }
}
