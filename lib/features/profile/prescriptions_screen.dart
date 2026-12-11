import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/care.dart';
import '../../data/models/exercise.dart';
import '../../shared/widgets.dart';

/// Các phác đồ bác sĩ giao: đang áp dụng và đã kết thúc.
class PrescriptionsScreen extends ConsumerWidget {
  const PrescriptionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(apiProvider);
    final exercises = ref.watch(exercisesProvider).value ?? const <Exercise>[];
    final imageUrls = <int, String>{
      for (final e in exercises)
        if (e.guideImageUrl != null) e.id: api.resolveUrl(e.guideImageUrl!),
    };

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
          data: (all) {
            // Bài thuộc khoá tập xem ở màn Khoá tập; ở đây chỉ còn phác đồ lẻ
            final list = all.where((p) => !p.inCourse).toList();
            if (list.isEmpty) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  EmptyView(
                    icon: Icons.assignment_outlined,
                    title: 'Chưa có phác đồ lẻ',
                    message: 'Bài bác sĩ giao theo khoá tập nằm ở mục Khoá tập của tôi.',
                    action: FilledButton.tonal(
                      onPressed: () => context.pushReplacement('/courses'),
                      child: const Text('Xem khoá tập'),
                    ),
                  ),
                ],
              );
            }
            final now = DateTime.now();
            final current = list.where((p) => p.isCurrent(now)).toList();
            final other = list.where((p) => !p.isCurrent(now)).toList();
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
              children: [
                if (current.isNotEmpty) ...[
                  SectionTitle('Đang áp dụng', subtitle: '${current.length} phác đồ'),
                  for (final p in current)
                    _PrescriptionTile(
                      prescription: p,
                      today: now,
                      imageUrl: imageUrls[p.exerciseId],
                    ),
                ],
                if (other.isNotEmpty) ...[
                  SectionTitle('Đã kết thúc / chưa bắt đầu', subtitle: '${other.length} phác đồ'),
                  for (final p in other)
                    _PrescriptionTile(
                      prescription: p,
                      today: now,
                      imageUrl: imageUrls[p.exerciseId],
                    ),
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
  const _PrescriptionTile({required this.prescription, required this.today, this.imageUrl});
  final Prescription prescription;
  final DateTime today;
  final String? imageUrl;

  /// Trạng thái hiển thị của phác đồ.
  (String, Color) _state(BuildContext context) {
    final p = prescription;
    final d = dateOnly(today);
    if (!p.isActive) return ('Đã dừng', Theme.of(context).colorScheme.outline);
    if (d.isBefore(p.startDate)) return ('Sắp bắt đầu', const Color(0xFF0D9488));
    if (d.isAfter(p.endDate)) return ('Đã kết thúc', Theme.of(context).colorScheme.outline);
    if (p.scheduledOn(today)) return ('Có lịch hôm nay', AppColors.success);
    return ('Đang áp dụng', Theme.of(context).colorScheme.primary);
  }

  @override
  Widget build(BuildContext context) {
    final p = prescription;
    final (label, color) = _state(context);
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExerciseThumb(code: p.exerciseCode, imageUrl: imageUrl, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.exerciseName,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                        ),
                        const SizedBox(height: 6),
                        StatusBadge(label: label, color: color, compact: true),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 6),
              InfoRow(
                label: 'Khối lượng',
                value:
                    '${p.volumeLabel}'
                    '${p.restSeconds > 0 ? ', nghỉ ${p.restSeconds} giây' : ''}'
                    '${p.passScore != null ? ' · đạt từ ${p.passScore!.toStringAsFixed(0)} điểm' : ''}',
              ),
              InfoRow(
                label: 'Lịch tập',
                value:
                    '${weekdaysLabel(p.weekdays)} · ${fmtDate(p.startDate)} – ${fmtDate(p.endDate)}',
              ),
              if (p.notes != null) InfoRow(label: 'Bác sĩ dặn', value: p.notes!),
              if (p.isCurrent(today) && !p.scheduledOn(today)) ...[
                const SizedBox(height: 4),
                Text(
                  'Hôm nay không có lịch, bạn vẫn có thể luyện tập tự do.',
                  style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
