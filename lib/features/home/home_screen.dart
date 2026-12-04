import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../data/models/care.dart';
import '../../data/models/exercise.dart';
import '../../shared/widgets.dart';
import '../history/session_tile.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(todayPlanProvider);
    ref.invalidate(exercisesProvider);
    ref.invalidate(recentSessionsProvider);
    await ref.read(todayPlanProvider.future).catchError((_) => <PlanItem>[]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).value;
    final plan = ref.watch(todayPlanProvider);
    final exercises = ref.watch(exercisesProvider);
    final recent = ref.watch(recentSessionsProvider);
    final names = ref.watch(exerciseNamesProvider);
    const loading = Padding(
      padding: EdgeInsets.all(24),
      child: Center(child: CircularProgressIndicator()),
    );

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Xin chào, ${user?.fullName.trim().split(' ').last ?? ''}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              DateFormat('EEEE, dd/MM/yyyy', 'vi').format(DateTime.now()),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => _refresh(ref),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            const SectionTitle('Kế hoạch hôm nay'),
            plan.when(
              loading: () => loading,
              error: (e, _) =>
                  ErrorView(message: '$e', onRetry: () => ref.invalidate(todayPlanProvider)),
              data: (items) => items.isEmpty
                  ? const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'Hôm nay bác sĩ chưa giao bài tập nào. '
                          'Bạn vẫn có thể luyện tập tự do bên dưới.',
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        _PlanSummary(items: items),
                        for (final i in items) _PlanCard(item: i),
                      ],
                    ),
            ),
            const SectionTitle('Luyện tập tự do'),
            exercises.when(
              loading: () => loading,
              error: (e, _) =>
                  ErrorView(message: '$e', onRetry: () => ref.invalidate(exercisesProvider)),
              data: (list) => list.isEmpty
                  ? const EmptyView(
                      icon: Icons.assignment_outlined,
                      message: 'Chưa có bài tập nào.',
                    )
                  : Column(children: [for (final e in list) _ExerciseCard(exercise: e)]),
            ),
            SectionTitle(
              'Buổi tập gần đây',
              trailing: TextButton(
                onPressed: () => context.go('/history'),
                child: const Text('Xem tất cả'),
              ),
            ),
            recent.when(
              loading: () => loading,
              error: (e, _) =>
                  ErrorView(message: '$e', onRetry: () => ref.invalidate(recentSessionsProvider)),
              data: (list) => list.isEmpty
                  ? const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('Chưa có buổi tập nào. Chọn một bài tập để bắt đầu.'),
                      ),
                    )
                  : Column(
                      children: [
                        for (final s in list) SessionTile(session: s, exerciseNames: names),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Số bài đã hoàn thành trong ngày.
class _PlanSummary extends StatelessWidget {
  const _PlanSummary({required this.items});
  final List<PlanItem> items;

  @override
  Widget build(BuildContext context) {
    final done = items.where((i) => i.status == PlanStatus.completed).length;
    final all = done == items.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              all
                  ? 'Bạn đã hoàn thành tất cả bài tập hôm nay!'
                  : 'Đã hoàn thành $done/${items.length} bài',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

Color planStatusColor(BuildContext context, PlanStatus s) => switch (s) {
  PlanStatus.completed => const Color(0xFF16A34A),
  PlanStatus.inProgress => const Color(0xFFF59E0B),
  PlanStatus.notStarted => Theme.of(context).colorScheme.outline,
};

/// Một bài trong kế hoạch: số lần hợp lệ / chỉ tiêu.
class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.item});
  final PlanItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rx = item.prescription;
    final color = planStatusColor(context, item.status);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/exercise/${rx.exerciseId}?rx=${rx.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CodeBadge(code: rx.exerciseCode),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rx.exerciseName,
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${rx.sets} hiệp × ${rx.targetReps} lần'
                          '${rx.restSeconds > 0 ? ' · nghỉ ${rx.restSeconds} giây' : ''}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    item.status.label,
                    style: TextStyle(color: color, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: item.progress,
                        minHeight: 8,
                        color: color,
                        backgroundColor: scheme.surfaceContainerHighest,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${item.validReps}/${item.targetTotalReps} lần',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              if (rx.notes != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Bác sĩ dặn: ${rx.notes}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({required this.exercise});
  final Exercise exercise;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ex = exercise;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/exercise/${ex.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CodeBadge(code: ex.code),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ex.name,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                    if (ex.description?.isNotEmpty ?? false) ...[
                      const SizedBox(height: 4),
                      Text(
                        ex.description!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.play_circle_fill, color: scheme.primary, size: 32),
            ],
          ),
        ),
      ),
    );
  }
}
