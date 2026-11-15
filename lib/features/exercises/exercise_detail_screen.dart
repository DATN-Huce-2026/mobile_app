import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../data/models/exercise.dart';
import '../../data/models/plan.dart';
import '../../shared/widgets.dart';
import '../training/camera_setup_sheet.dart';
import 'video_player_view.dart';

class ExerciseDetailScreen extends ConsumerWidget {
  const ExerciseDetailScreen({super.key, required this.assignmentId});
  final String assignmentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(planProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Chi tiết bài tập')),
      body: AsyncView<TreatmentPlan?>(
        value: plan,
        onRetry: () => ref.invalidate(planProvider),
        data: (plan) {
          final item = plan?.items.where((i) => i.id == assignmentId).firstOrNull;
          if (item == null) {
            return const EmptyView(
                icon: Icons.search_off, message: 'Bài tập không còn trong lộ trình.');
          }
          return _Body(item: item);
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.item});
  final AssignedExercise item;

  @override
  Widget build(BuildContext context) {
    final ex = item.exercise;
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return Column(children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: ex.videoUrl == null
                  ? Container(
                      height: 200,
                      color: scheme.surfaceContainerHighest,
                      child: const Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.videocam_off_outlined, size: 40),
                          SizedBox(height: 8),
                          Text('Bác sĩ chưa tải video mẫu'),
                        ]),
                      ),
                    )
                  : VideoPlayerView(url: ex.videoUrl!),
            ),
            const SizedBox(height: 16),
            Text(ex.name, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(ex.bodyRegion, style: t.bodyMedium?.copyWith(color: scheme.outline)),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: StatTile(label: 'Số set', value: '${item.sets}', icon: Icons.repeat)),
              const SizedBox(width: 8),
              Expanded(child: StatTile(label: 'Rep / set', value: '${item.reps}', icon: Icons.fitness_center)),
              const SizedBox(width: 8),
              Expanded(
                child: StatTile(
                  label: item.holdSeconds > 0 ? 'Giữ (giây)' : 'Nghỉ (giây)',
                  value: '${item.holdSeconds > 0 ? item.holdSeconds : item.restSeconds}',
                  icon: Icons.timer_outlined,
                ),
              ),
            ]),
            if (item.doctorNote != null) ...[
              const SizedBox(height: 16),
              Card(
                color: scheme.tertiaryContainer,
                child: ListTile(
                  leading: const Icon(Icons.medical_services_outlined),
                  title: const Text('Lưu ý của bác sĩ'),
                  subtitle: Text(item.doctorNote!),
                ),
              ),
            ],
            const SectionTitle('Mô tả'),
            Text(ex.description),
            const SectionTitle('Các bước thực hiện'),
            for (final (i, step) in ex.steps.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CircleAvatar(radius: 12, child: Text('${i + 1}', style: const TextStyle(fontSize: 12))),
                  const SizedBox(width: 10),
                  Expanded(child: Text(step)),
                ]),
              ),
            if (ex.cautions.isNotEmpty) ...[
              const SectionTitle('Thận trọng'),
              for (final c in ex.cautions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.warning_amber, size: 18, color: scheme.error),
                    const SizedBox(width: 8),
                    Expanded(child: Text(c)),
                  ]),
                ),
            ],
            const SectionTitle('AI theo dõi'),
            Text(
              'Camera ${ex.motion.cameraView == CameraView.front ? 'đặt trước mặt' : 'đặt ngang người'}. '
              'Rep được đếm khi góc khớp đạt ${ex.motion.targetAngle.round()}° '
              '(từ tư thế nghỉ ${ex.motion.startAngle.round()}°).',
            ),
            const SizedBox(height: 6),
            for (final r in ex.motion.formRules)
              Text('• ${r.message}', style: t.bodyMedium),
          ],
        ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            icon: const Icon(Icons.videocam),
            label: const Text('Bắt đầu tập với camera AI'),
            onPressed: () async {
              final ok = await showCameraSetupSheet(context, ex.motion.cameraView);
              if (ok == true && context.mounted) context.push('/training/${item.id}');
            },
          ),
        ),
      ),
    ]);
  }
}
