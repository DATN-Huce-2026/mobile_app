import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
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
    return Scaffold(
      appBar: AppBar(title: const Text('Tiến độ')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(reportProvider(range));
          await ref.read(reportProvider(range).future).catchError((_) => _emptyReport(range));
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: [for (final d in _ranges) ButtonSegment(value: d, label: Text('$d ngày'))],
              selected: {_days},
              onSelectionChanged: (s) => setState(() => _days = s.first),
            ),
            const SizedBox(height: 4),
            Text(
              '${fmtDate(range.from)} – ${fmtDate(range.to)}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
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
    String pct(double? v) => v == null ? '–' : '${v.toStringAsFixed(0)}%';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Tuân thủ phác đồ'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      pct(r.adherencePercent),
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w800, color: scheme.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        r.scheduledExercises == 0
                            ? 'Không có bài nào được giao trong khoảng này.'
                            : 'Hoàn thành ${r.completedExercises}/${r.scheduledExercises} '
                                  'lượt bài theo lịch',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (r.adherencePercent ?? 0) / 100,
                    minHeight: 8,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Một lượt bài được tính khi đủ số lần hợp lệ bác sĩ giao trong ngày.',
                  style: Theme.of(context).textTheme.bodySmall,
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
          childAspectRatio: 2.3,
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
              color: const Color(0xFF16A34A),
            ),
          ],
        ),
        const SectionTitle('Điểm theo ngày'),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
            child: _DailyChart(daily: r.daily),
          ),
        ),
        if (r.errorTypes.isNotEmpty || r.bodyParts.isNotEmpty || r.severities.isNotEmpty) ...[
          const SectionTitle('Lỗi AI phát hiện'),
          if (r.bodyParts.isNotEmpty)
            _CountCard(title: 'Theo bộ phận', counts: r.bodyParts, label: bodyPartLabel),
          if (r.severities.isNotEmpty)
            _CountCard(title: 'Theo mức độ', counts: r.severities, label: severityLabel),
          if (r.errorTypes.isNotEmpty)
            _CountCard(
              title: 'Theo loại lỗi',
              subtitle: 'Mỗi bài có danh sách lỗi riêng, xem chi tiết trong từng buổi tập.',
              counts: r.errorTypes,
              label: errorTypeLabel,
            ),
        ],
      ],
    );
  }
}

/// Cột điểm trung bình mỗi ngày, kèm số lần hợp lệ. Ngày không tập để trống.
class _DailyChart extends StatelessWidget {
  const _DailyChart({required this.daily});
  final List<DailyProgress> daily;

  @override
  Widget build(BuildContext context) {
    final active = daily.where((d) => d.sessions > 0).toList();
    if (active.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Chưa có buổi tập hoàn thành trong khoảng này.', textAlign: TextAlign.center),
      );
    }
    // Nhiều ngày thì chỉ vẽ các ngày có tập để cột không quá mảnh
    final days = daily.length <= 14 ? daily : active;
    final scheme = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.labelSmall;
    return SizedBox(
      height: 180,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        reverse: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final d in days)
              SizedBox(
                width: 40,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(d.averageScore?.toStringAsFixed(0) ?? '', style: small),
                    const SizedBox(height: 2),
                    Container(
                      width: 18,
                      height: 110 * ((d.averageScore ?? 0) / 100).clamp(0.02, 1),
                      decoration: BoxDecoration(
                        color: d.averageScore == null
                            ? scheme.surfaceContainerHighest
                            : scoreColor(d.averageScore!),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(fmtShortDate(d.date), style: small),
                    Text(d.sessions > 0 ? '${d.validReps} lần' : '', style: small),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CountCard extends StatelessWidget {
  const _CountCard({required this.title, required this.counts, required this.label, this.subtitle});
  final String title;
  final String? subtitle;
  final Map<String, int> counts;
  final String Function(String) label;

  @override
  Widget build(BuildContext context) {
    final entries = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final max = entries.first.value;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (subtitle != null) Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            for (final e in entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(width: 120, child: Text(label(e.key))),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: e.value / max,
                          minHeight: 8,
                          color: const Color(0xFFDC2626),
                        ),
                      ),
                    ),
                    SizedBox(width: 40, child: Text('${e.value}', textAlign: TextAlign.end)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
