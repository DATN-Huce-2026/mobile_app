import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../data/models/exercise.dart';
import '../../shared/widgets.dart';
import '../history/session_tile.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(exercisesProvider);
    ref.invalidate(recentSessionsProvider);
    await ref.read(exercisesProvider.future);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).value;
    final exercises = ref.watch(exercisesProvider);
    final recent = ref.watch(recentSessionsProvider);
    final names = ref.watch(exerciseNamesProvider);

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
            const SectionTitle('Bài tập'),
            exercises.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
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
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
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
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Text(
                  ex.code,
                  style: TextStyle(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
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
