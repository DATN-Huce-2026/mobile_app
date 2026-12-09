import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/care.dart';
import '../../shared/widgets.dart';

/// Báo cáo tiến độ của tôi (GET /api/patients/{id}/report).
class ProgressScreen extends ConsumerStatefulWidget {
  const ProgressScreen({super.key});

  @override
  ConsumerState<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends ConsumerState<ProgressScreen> {
  static const _ranges = [7, 30, 90]; // backend cho tối đa 93 ngày
  int _days = 7;

  ReportRange get _range {
    final to = dateOnly(DateTime.now());
    return (from: to.subtract(Duration(days: _days - 1)), to: to);
  }

  @override
  Widget build(BuildContext context) {
    final range = _range;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Tiến độ')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(reportProvider(range));
          await ref.read(reportProvider(range).future).catchError((_) => _emptyReport(range));
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            SegmentedButton<int>(
              segments: [for (final d in _ranges) ButtonSegment(value: d, label: Text('$d ngày'))],
              selected: {_days},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _days = s.first),
            ),
            const SizedBox(height: 8),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${fmtDate(range.from)} – ${fmtDate(range.to)}',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            ref
                .watch(reportProvider(range))
                .when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (e, _) => ErrorView(
                    message: '$e',
                    onRetry: () => ref.invalidate(reportProvider(range)),
                  ),
                  data: (r) => _ReportView(report: r),
                ),
          ],
        ),
      ),
    );
  }

  static PatientReport _emptyReport(ReportRange r) => PatientReport(
    from: r.from,
    to: r.to,
    totalSessions: 0,
    validReps: 0,
    correctReps: 0,
    scheduledExercises: 0,
    completedExercises: 0,
  );
}

class _ReportView extends StatelessWidget {
  const _ReportView({required this.report});
  final PatientReport report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    String pct(double? v) => v == null ? '–' : '${v.toStringAsFixed(0)}%';
    final adherenceRatio = ((r.adherencePercent ?? 0) / 100).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Tuân thủ phác đồ'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: adherenceRatio),
                  duration: const Duration(milliseconds: 550),
                  curve: Curves.easeOutCubic,
                  builder: (context, val, _) => SizedBox(
                    width: 76,
                    height: 76,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CircularProgressIndicator(
                          value: val,
                          strokeWidth: 8,
                          strokeCap: StrokeCap.round,
                          color: scheme.primary,
                          backgroundColor: scheme.surfaceContainerHighest,
                        ),
                        Center(
                          child: Text(
                            pct(r.adherencePercent),
                            style: t.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.scheduledExercises == 0
                            ? 'Chưa có lịch tập'
                            : 'Hoàn thành ${r.completedExercises}/${r.scheduledExercises} lượt bài',
                        style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        r.scheduledExercises == 0
                            ? 'Không có bài nào được giao trong khoảng thời gian này.'
                            : 'Một lượt bài được tính hoàn thành khi đạt đủ số lần hợp lệ bác sĩ giao trong ngày.',
                        style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.35),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SectionTitle('Tổng quan'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.0,
          children: [
            StatTile(label: 'Buổi tập hoàn thành', value: '${r.totalSessions}'),
            StatTile(
              label: 'Điểm trung bình',
              value: r.averageScore?.toStringAsFixed(0) ?? '–',
              color: r.averageScore == null ? null : scoreColor(r.averageScore!),
            ),
            StatTile(label: 'Lần tập hợp lệ', value: '${r.validReps}'),
            StatTile(
              label: 'Tỉ lệ đúng (${r.correctReps}/${r.validReps})',
              value: pct(r.correctRatePercent),
              color: AppColors.success,
            ),
            // Chỉ hiện khi có, tránh làm rối người tập đúng bài
            if (r.wrongExerciseReps > 0)
              StatTile(
                label: 'Số lần nhầm động tác',
                value: '${r.wrongExerciseReps}',
                color: const Color(0xFFF97316),
              ),
            if (r.attentionSessions > 0)
              StatTile(
                label: 'Buổi cần bác sĩ xem lại',
                value: '${r.attentionSessions}',
                color: AppColors.danger,
              ),
          ],
        ),
        const SectionTitle('Điểm theo ngày', subtitle: 'Chạm vào cột để xem chi tiết ngày tập'),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
            child: _DailyChart(daily: r.daily),
          ),
        ),
        if (r.errorTypes.isNotEmpty || r.bodyParts.isNotEmpty || r.severities.isNotEmpty) ...[
          const SectionTitle('Lỗi AI phát hiện'),
          if (r.bodyParts.isNotEmpty)
            _CountCard(
              title: 'Theo bộ phận',
              counts: r.bodyParts,
              label: bodyPartLabel,
              barColor: AppColors.warning,
            ),
          if (r.severities.isNotEmpty)
            _CountCard(
              title: 'Theo mức độ',
              counts: r.severities,
              label: severityLabel,
              barColor: AppColors.danger,
            ),
          if (r.errorTypes.isNotEmpty)
            _CountCard(
              title: 'Theo loại lỗi',
              subtitle: 'Mỗi bài có danh sách lỗi riêng, xem chi tiết trong từng buổi tập.',
              counts: r.errorTypes,
              label: errorTypeLabel,
              barColor: AppColors.danger,
            ),
        ],
      ],
    );
  }
}

/// Biểu đồ cột điểm trung bình mỗi ngày có đường tham chiếu và chọn cột xem chi tiết.
class _DailyChart extends StatefulWidget {
  const _DailyChart({required this.daily});
  final List<DailyProgress> daily;

  @override
  State<_DailyChart> createState() => _DailyChartState();
}

class _DailyChartState extends State<_DailyChart> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant _DailyChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.daily != widget.daily) {
      _selectedIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.daily.where((d) => d.sessions > 0).toList();
    if (active.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: Text('Chưa có buổi tập hoàn thành trong khoảng này.')),
      );
    }

    // Nhiều ngày thì chỉ vẽ các ngày có tập để cột không quá mảnh
    final days = widget.daily.length <= 14 ? widget.daily : active;
    final scheme = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant);

    final selected = (_selectedIndex != null && _selectedIndex! < days.length)
        ? days[_selectedIndex!]
        : null;

    const chartHeight = 132.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: chartHeight + 46,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Trục mốc điểm bên trái
              Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 26, right: 6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('100', style: small),
                    Text('80', style: small?.copyWith(color: AppColors.success)),
                    Text('50', style: small?.copyWith(color: AppColors.warning)),
                    Text('0', style: small),
                  ],
                ),
              ),
              Expanded(
                child: Stack(
                  children: [
                    // Đường kẻ tham chiếu ngang
                    Positioned.fill(
                      top: 20,
                      bottom: 28,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _GridLine(color: scheme.outlineVariant.withValues(alpha: 0.4)),
                          _GridLine(color: AppColors.success.withValues(alpha: 0.3)),
                          _GridLine(color: AppColors.warning.withValues(alpha: 0.3)),
                          _GridLine(color: scheme.outlineVariant.withValues(alpha: 0.5)),
                        ],
                      ),
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      reverse: true,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final (idx, d) in days.indexed)
                            _DayBar(
                              day: d,
                              maxBarHeight: chartHeight - 10,
                              selected: _selectedIndex == idx,
                              onTap: d.sessions > 0
                                  ? () => setState(
                                      () => _selectedIndex = _selectedIndex == idx ? null : idx,
                                    )
                                  : null,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (selected != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${fmtDate(selected.date)} · '
                    '${selected.sessions} buổi · '
                    '${selected.correctReps}/${selected.validReps} lần đạt'
                    '${selected.wrongExerciseReps > 0 ? ' · ${selected.wrongExerciseReps} lần nhầm bài' : ''}',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                if (selected.averageScore != null)
                  StatusBadge(
                    label: '${selected.averageScore!.toStringAsFixed(0)} đ',
                    color: scoreColor(selected.averageScore!),
                    compact: true,
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _GridLine extends StatelessWidget {
  const _GridLine({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => Container(height: 1, color: color);
}

class _DayBar extends StatelessWidget {
  const _DayBar({
    required this.day,
    required this.maxBarHeight,
    required this.selected,
    this.onTap,
  });

  final DailyProgress day;
  final double maxBarHeight;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final score = day.averageScore;
    final barColor = score == null ? scheme.surfaceContainerHighest : scoreColor(score);
    final h = maxBarHeight * ((score ?? 0) / 100).clamp(0.04, 1.0);
    final small = Theme.of(context).textTheme.labelSmall;

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        width: 44,
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: selected
            ? BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              )
            : null,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              score?.toStringAsFixed(0) ?? '',
              style: small?.copyWith(
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: score == null ? scheme.onSurfaceVariant : barColor,
              ),
            ),
            const SizedBox(height: 4),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 4, end: h),
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeOutCubic,
              builder: (_, val, _) => Container(
                width: selected ? 22 : 18,
                height: val,
                decoration: BoxDecoration(
                  color: barColor,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(6),
                    bottom: Radius.circular(4),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              fmtShortDate(day.date),
              style: small?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CountCard extends StatelessWidget {
  const _CountCard({
    required this.title,
    required this.counts,
    required this.label,
    required this.barColor,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final Map<String, int> counts;
  final String Function(String) label;
  final Color barColor;

  @override
  Widget build(BuildContext context) {
    final entries = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final max = entries.first.value;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 12),
            for (final e in entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            label(e.key),
                            style: const TextStyle(fontWeight: FontWeight.w500),
                          ),
                        ),
                        Text(
                          '${e.value} lần',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: barColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    AnimatedProgressBar(
                      value: e.value / max,
                      height: 7,
                      color: barColor,
                      backgroundColor: barColor.withValues(alpha: 0.12),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
