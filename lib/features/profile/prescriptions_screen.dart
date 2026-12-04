import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/care.dart';
import '../../shared/widgets.dart';

/// Các phác đồ bác sĩ giao: đang áp dụng và đã kết thúc.
class PrescriptionsScreen extends ConsumerWidget {
  const PrescriptionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Phác đồ của tôi')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(prescriptionsProvider);
          await ref.read(prescriptionsProvider.future).catchError((_) => <Prescription>[]);
        },
        child: AsyncView<List<Prescription>>(
          value: ref.watch(prescriptionsProvider),
          onRetry: () => ref.invalidate(prescriptionsProvider),
          data: (list) {
            if (list.isEmpty) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  EmptyView(
                    icon: Icons.assignment_outlined,
                    message: 'Bác sĩ chưa giao phác đồ nào.',
                  ),
                ],
              );
            }
            final now = DateTime.now();
            final current = list.where((p) => p.isCurrent(now)).toList();
            final other = list.where((p) => !p.isCurrent(now)).toList();
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                if (current.isNotEmpty) ...[
                  const SectionTitle('Đang áp dụng'),
                  for (final p in current) _PrescriptionTile(prescription: p, today: now),
                ],
                if (other.isNotEmpty) ...[
                  const SectionTitle('Đã kết thúc / chưa bắt đầu'),
                  for (final p in other) _PrescriptionTile(prescription: p, today: now),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PrescriptionTile extends StatelessWidget {
  const _PrescriptionTile({required this.prescription, required this.today});
  final Prescription prescription;
  final DateTime today;

  /// Trạng thái hiển thị của phác đồ.
  (String, Color) _state(BuildContext context) {
    final p = prescription;
    final d = dateOnly(today);
    if (!p.isActive) return ('Đã dừng', Theme.of(context).colorScheme.outline);
    if (d.isBefore(p.startDate)) return ('Sắp bắt đầu', const Color(0xFF0D9488));
    if (d.isAfter(p.endDate)) return ('Đã kết thúc', Theme.of(context).colorScheme.outline);
    if (p.scheduledOn(today)) return ('Có lịch hôm nay', const Color(0xFF16A34A));
    return ('Đang áp dụng', Theme.of(context).colorScheme.primary);
  }

  @override
  Widget build(BuildContext context) {
    final p = prescription;
    final (label, color) = _state(context);
    final t = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        // Chỉ bài có lịch hôm nay mới gắn phác đồ được; còn lại mở để luyện tập tự do
        onTap: () =>
            context.push('/exercise/${p.exerciseId}${p.scheduledOn(today) ? '?rx=${p.id}' : ''}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CodeBadge(code: p.exerciseCode, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      p.exerciseName,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(color: color, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              InfoRow(
                label: 'Khối lượng',
                value:
                    '${p.sets} hiệp × ${p.targetReps} lần'
                    '${p.restSeconds > 0 ? ', nghỉ ${p.restSeconds} giây' : ''}'
                    '${p.passScore != null ? ' · đạt từ ${p.passScore!.toStringAsFixed(0)} điểm' : ''}',
              ),
              InfoRow(
                label: 'Lịch tập',
                value:
                    '${weekdaysLabel(p.weekdays)} · ${fmtDate(p.startDate)} – ${fmtDate(p.endDate)}',
              ),
              if (p.notes != null) InfoRow(label: 'Bác sĩ dặn', value: p.notes!),
              if (p.isCurrent(today) && !p.scheduledOn(today))
                Text('Hôm nay không có lịch, bạn vẫn có thể luyện tập tự do.', style: t.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
