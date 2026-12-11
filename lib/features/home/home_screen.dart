import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/care.dart';
import '../../data/models/course.dart';
import '../../data/models/exercise.dart';
import '../../data/models/session.dart';
import '../../shared/mascot.dart';
import '../../shared/widgets.dart';
import '../history/session_tile.dart';
import '../notifications/notifications_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(todayPlanProvider);
    ref.invalidate(exercisesProvider);
    ref.invalidate(recentSessionsProvider);
    ref.invalidate(currentCourseProvider);
    ref.invalidate(unreadCountProvider);
    await ref.read(todayPlanProvider.future).catchError((_) => <PlanItem>[]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).value;
    final plan = ref.watch(todayPlanProvider);
    final exercises = ref.watch(exercisesProvider);
    final recent = ref.watch(recentSessionsProvider);
    final course = ref.watch(currentCourseProvider).value;
    final names = ref.watch(exerciseNamesProvider);
    final api = ref.read(apiProvider);
    final scheme = Theme.of(context).colorScheme;

    final imageUrls = <int, String>{
      for (final e in exercises.value ?? const <Exercise>[])
        if (e.guideImageUrl != null) e.id: api.resolveUrl(e.guideImageUrl!),
    };

    final lastName = user?.fullName.trim().split(' ').last ?? '';
    final initial = lastName.characters.firstOrNull?.toUpperCase() ?? '?';

    const loading = Padding(
      padding: EdgeInsets.all(24),
      child: Center(child: CircularProgressIndicator()),
    );

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              lastName.isEmpty ? 'Xin chào!' : 'Xin chào, $lastName',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 21),
            ),
            const SizedBox(height: 2),
            Text(
              _capitalizeFirst(DateFormat('EEEE, dd/MM/yyyy', 'vi').format(DateTime.now())),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          const NotificationBell(),
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 16),
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => context.go('/profile'),
              child: CircleAvatar(
                radius: 20,
                backgroundColor: scheme.primaryContainer,
                child: Text(
                  initial,
                  style: TextStyle(fontWeight: FontWeight.w800, color: scheme.onPrimaryContainer),
                ),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _refresh(ref),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            if (plan.hasValue) _MascotCoach(items: plan.value!, sessions: recent.value ?? const []),
            plan.when(
              loading: () => loading,
              error: (e, _) =>
                  ErrorView(message: '$e', onRetry: () => ref.invalidate(todayPlanProvider)),
              data: (items) => items.isEmpty
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _EmptyPlanBanner(),
                        if (course != null) _CourseLink(course: course),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _PlanHeroCard(items: items),
                        if (course != null) _CourseLink(course: course),
                        SectionTitle(
                          'Kế hoạch hôm nay',
                          subtitle: '${items.length} bài tập được giao',
                        ),
                        for (final i in items)
                          _PlanCard(item: i, imageUrl: imageUrls[i.prescription.exerciseId]),
                      ],
                    ),
            ),
            const SectionTitle(
              'Luyện tập tự do',
              subtitle: 'Chọn bài tập bất kỳ để tập thêm cùng AI',
            ),
            exercises.when(
              loading: () => loading,
              error: (e, _) =>
                  ErrorView(message: '$e', onRetry: () => ref.invalidate(exercisesProvider)),
              data: (list) => list.isEmpty
                  ? const EmptyView(
                      icon: Icons.assignment_outlined,
                      message: 'Chưa có bài tập nào.',
                    )
                  : Column(
                      children: [
                        for (final e in list) _ExerciseCard(exercise: e, imageUrl: imageUrls[e.id]),
                      ],
                    ),
            ),
            SectionTitle(
              'Buổi tập gần đây',
              trailing: TextButton.icon(
                onPressed: () => context.go('/history'),
                icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                iconAlignment: IconAlignment.end,
                label: const Text('Xem tất cả'),
              ),
            ),
            recent.when(
              loading: () => loading,
              error: (e, _) =>
                  ErrorView(message: '$e', onRetry: () => ref.invalidate(recentSessionsProvider)),
              data: (list) => list.isEmpty
                  ? Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Row(
                          children: [
                            Icon(Icons.fitness_center_outlined, color: scheme.primary),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Text('Chưa có buổi tập nào. Chọn một bài tập để bắt đầu.'),
                            ),
                          ],
                        ),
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

  static String _capitalizeFirst(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
}

/// Linh vật Bin nhắc tập theo tiến độ hôm nay.
class _MascotCoach extends StatelessWidget {
  const _MascotCoach({required this.items, required this.sessions});
  final List<PlanItem> items;
  final List<WorkoutSession> sessions;

  /// Số ngày từ buổi tập gần nhất tới hôm nay (null: chưa tập lần nào).
  int? _daysSinceLast() {
    if (sessions.isEmpty) return null;
    final last = sessions.first.createdAt;
    final now = DateTime.now();
    return DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(last.year, last.month, last.day)).inDays;
  }

  (MascotMood, String) _say() {
    if (items.isEmpty) {
      return (
        MascotMood.waiting,
        'Hôm nay bác sĩ không giao bài. Tập tự do vài phút cho cơ thể dẻo dai nhé!',
      );
    }
    final todo = items.where((i) => i.status != PlanStatus.completed).toList();
    if (todo.isEmpty) {
      return (MascotMood.happy, 'Tuyệt vời! Bạn đã hoàn thành hết bài hôm nay.');
    }
    final next = todo.first;
    final code = next.prescription.exerciseCode;
    if (items.any((i) => i.validReps > 0)) {
      final left = (next.targetTotalReps - next.validReps).clamp(0, next.targetTotalReps);
      return (MascotMood.cheering, 'Cố lên! Còn $left lần nữa là xong bài $code.');
    }
    final days = _daysSinceLast();
    if (days == null) {
      return (
        MascotMood.waiting,
        'Chào bạn! Mình cùng bắt đầu buổi tập đầu tiên với bài $code nhé.',
      );
    }
    if (days >= 3) {
      return (MascotMood.sad, '$days ngày rồi mình chưa tập cùng nhau. Hôm nay tập bài $code nhé?');
    }
    return (
      MascotMood.waiting,
      todo.length == 1
          ? 'Hôm nay còn bài $code đang chờ bạn đó!'
          : 'Hôm nay còn ${todo.length} bài đang chờ. Bắt đầu với $code nhé!',
    );
  }

  @override
  Widget build(BuildContext context) {
    final (mood, text) = _say();
    final next = items.where((i) => i.status != PlanStatus.completed).firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: MascotSays(
        mood: mood,
        text: text,
        onTap: next == null
            ? null
            : () => context.push(
                '/exercise/${next.prescription.exerciseId}?rx=${next.prescription.id}',
              ),
      ),
    );
  }
}

/// Dòng ngắn dẫn tới khoá tập đang chạy.
class _CourseLink extends StatelessWidget {
  const _CourseLink({required this.course});
  final Course course;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = course;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: Icon(Icons.event_note_rounded, color: scheme.primary),
        title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
          '${c.currentDay != null ? 'Ngày ${c.currentDay}/${c.totalDays}' : '${c.totalDays} ngày'}'
          ' · Xong ${c.completedItems}/${c.totalItems} bài'
          '${c.missedItems > 0 ? ' · Lỡ ${c.missedItems}' : ''}',
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => context.push('/course/${c.id}'),
      ),
    );
  }
}

/// Banner khi hôm nay không có bài trong phác đồ.
class _EmptyPlanBanner extends StatelessWidget {
  const _EmptyPlanBanner();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primaryContainer.withValues(alpha: 0.75),
            scheme.secondaryContainer.withValues(alpha: 0.55),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.16)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.event_available_rounded, color: scheme.primary, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hôm nay không có lịch bắt buộc',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Bác sĩ chưa giao bài tập cho hôm nay. Bạn vẫn có thể luyện tập tự do bên dưới.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onPrimaryContainer.withValues(alpha: 0.85),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Hero card tổng hợp tiến độ kế hoạch trong ngày.
class _PlanHeroCard extends StatelessWidget {
  const _PlanHeroCard({required this.items});
  final List<PlanItem> items;

  @override
  Widget build(BuildContext context) {
    final doneCount = items.where((i) => i.status == PlanStatus.completed).length;
    final totalValid = items.fold<int>(0, (s, i) => s + i.validReps.clamp(0, i.targetTotalReps));
    final totalTarget = items.fold<int>(0, (s, i) => s + i.targetTotalReps);
    final ratio = totalTarget <= 0
        ? (items.isEmpty ? 0.0 : doneCount / items.length)
        : (totalValid / totalTarget).clamp(0.0, 1.0);
    final allDone = doneCount == items.length;

    final startColor = allDone ? const Color(0xFF15803D) : AppColors.primaryDeep;
    final endColor = allDone ? const Color(0xFF16A34A) : AppColors.primaryLight;

    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [startColor, endColor],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: startColor.withValues(alpha: 0.24),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    allDone ? 'Hoàn thành mục tiêu' : 'Tiến độ hôm nay',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  allDone
                      ? 'Tuyệt vời! Bạn đã xong hết bài hôm nay'
                      : 'Đã xong $doneCount/${items.length} bài tập',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '$totalValid/$totalTarget lần tập hợp lệ',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 12),
                AnimatedProgressBar(
                  value: ratio,
                  height: 8,
                  color: Colors.white,
                  backgroundColor: Colors.white.withValues(alpha: 0.25),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: ratio),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOutCubic,
            builder: (context, val, _) => SizedBox(
              width: 74,
              height: 74,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: val,
                    strokeWidth: 7,
                    strokeCap: StrokeCap.round,
                    color: Colors.white,
                    backgroundColor: Colors.white.withValues(alpha: 0.22),
                  ),
                  Center(
                    child: Text(
                      '${(val * 100).round()}%',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Color planStatusColor(BuildContext context, PlanStatus s) => switch (s) {
  PlanStatus.completed => AppColors.success,
  PlanStatus.inProgress => AppColors.warning,
  PlanStatus.notStarted => Theme.of(context).colorScheme.outline,
};

IconData _planStatusIcon(PlanStatus s) => switch (s) {
  PlanStatus.completed => Icons.check_circle_rounded,
  PlanStatus.inProgress => Icons.timelapse_rounded,
  PlanStatus.notStarted => Icons.radio_button_unchecked_rounded,
};

/// Một bài trong kế hoạch: số lần hợp lệ / chỉ tiêu.
class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.item, this.imageUrl});
  final PlanItem item;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rx = item.prescription;
    final color = planStatusColor(context, item.status);
    final isDone = item.status == PlanStatus.completed;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/exercise/${rx.exerciseId}?rx=${rx.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExerciseThumb(code: rx.exerciseCode, imageUrl: imageUrl),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                rx.exerciseName,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusBadge(
                              label: item.status.label,
                              color: color,
                              icon: _planStatusIcon(item.status),
                              compact: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            _MetaItem(icon: Icons.repeat_rounded, text: rx.volumeLabel),
                            if (rx.dayIndex != null)
                              _MetaItem(
                                icon: Icons.event_note_outlined,
                                text: 'Ngày ${rx.dayIndex} của khoá',
                              ),
                            if (rx.restSeconds > 0)
                              _MetaItem(
                                icon: Icons.timer_outlined,
                                text: 'Nghỉ ${rx.restSeconds}s',
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AnimatedProgressBar(
                      value: item.progress,
                      color: isDone ? AppColors.success : scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${item.validReps}/${item.targetTotalReps} lần',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: isDone ? AppColors.success : scheme.onSurface,
                    ),
                  ),
                ],
              ),
              if (rx.notes != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.medical_information_outlined, size: 16, color: scheme.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Bác sĩ dặn: ${rx.notes}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.35),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaItem extends StatelessWidget {
  const _MetaItem({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color)),
      ],
    );
  }
}

class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({required this.exercise, this.imageUrl});
  final Exercise exercise;
  final String? imageUrl;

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
              ExerciseThumb(code: ex.code, imageUrl: imageUrl),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ex.name,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    if (ex.description?.isNotEmpty ?? false) ...[
                      const SizedBox(height: 4),
                      Text(
                        ex.description!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant, height: 1.35),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.play_arrow_rounded, color: scheme.primary, size: 22),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
