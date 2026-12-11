import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/course.dart';
import '../../data/models/session.dart';
import '../../shared/review_badge.dart';
import '../../shared/widgets.dart';

Color courseItemColor(BuildContext context, CourseItemStatus s) => switch (s) {
  CourseItemStatus.completed => AppColors.success,
  CourseItemStatus.inProgress => AppColors.warning,
  CourseItemStatus.notStarted => Theme.of(context).colorScheme.primary,
  CourseItemStatus.missed => AppColors.danger,
  CourseItemStatus.upcoming || CourseItemStatus.cancelled => Theme.of(context).colorScheme.outline,
};

IconData courseItemIcon(CourseItemStatus s) => switch (s) {
  CourseItemStatus.completed => Icons.check_circle_rounded,
  CourseItemStatus.inProgress => Icons.timelapse_rounded,
  CourseItemStatus.notStarted => Icons.play_circle_outline_rounded,
  CourseItemStatus.missed => Icons.event_busy_rounded,
  CourseItemStatus.upcoming => Icons.schedule_rounded,
  CourseItemStatus.cancelled => Icons.block_rounded,
};

Color courseStatusColor(BuildContext context, CourseStatus s) => switch (s) {
  CourseStatus.active => Theme.of(context).colorScheme.primary,
  CourseStatus.completed => AppColors.success,
  CourseStatus.cancelled => Theme.of(context).colorScheme.outline,
};

/// Danh sách khoá tập của tôi (đang tập, đã kết thúc, đã huỷ).
class CoursesScreen extends ConsumerWidget {
  const CoursesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Khoá tập của tôi')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(coursesProvider);
          await ref.read(coursesProvider.future).catchError((_) => <Course>[]);
        },
        child: AsyncView<List<Course>>(
          value: ref.watch(coursesProvider),
          onRetry: () => ref.invalidate(coursesProvider),
          data: (list) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: list.isEmpty
                ? const [
                    EmptyView(
                      icon: Icons.event_note_outlined,
                      title: 'Chưa có khoá tập',
                      message: 'Bác sĩ chưa giao khoá tập nào cho bạn.',
                    ),
                  ]
                : [for (final c in list) CourseSummaryCard(course: c)],
          ),
        ),
      ),
    );
  }
}

/// Thẻ tóm tắt khoá: tên, ngày, tiến độ. Bấm để xem chi tiết.
class CourseSummaryCard extends StatelessWidget {
  const CourseSummaryCard({super.key, required this.course, this.margin});
  final Course course;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final c = course;
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final color = courseStatusColor(context, c.status);
    return Card(
      margin: margin ?? const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/course/${c.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.event_note_rounded, color: scheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      c.name,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                  ),
                  StatusBadge(label: c.status.label, color: color, compact: true),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                [
                  if (c.currentDay != null) 'Ngày ${c.currentDay}/${c.totalDays}',
                  if (c.currentDay == null) '${c.totalDays} ngày',
                  '${fmtDate(c.startDate)} – ${fmtDate(c.endDate)}',
                  if (c.doctorName != null) 'BS ${c.doctorName}',
                ].join(' · '),
                style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AnimatedProgressBar(
                      value: c.progress,
                      color: c.status == CourseStatus.completed ? AppColors.success : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${c.completedItems}/${c.totalItems} bài',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ],
              ),
              if (c.missedItems > 0) ...[
                const SizedBox(height: 6),
                Text(
                  'Đã lỡ ${c.missedItems} bài',
                  style: t.bodySmall?.copyWith(color: AppColors.danger),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Chi tiết khoá tập theo từng ngày.
class CourseDetailScreen extends ConsumerWidget {
  const CourseDetailScreen({super.key, required this.courseId});
  final int courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(apiProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Khoá tập')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(courseProvider(courseId));
          try {
            await ref.read(courseProvider(courseId).future);
          } catch (_) {
            // lỗi hiện qua AsyncView
          }
        },
        child: AsyncView<Course>(
          value: ref.watch(courseProvider(courseId)),
          onRetry: () => ref.invalidate(courseProvider(courseId)),
          data: (c) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              CourseSummaryCard(course: c, margin: EdgeInsets.zero),
              if (c.notes != null) ...[
                const SizedBox(height: 10),
                _NoteBox(text: 'Bác sĩ dặn: ${c.notes}'),
              ],
              const SectionTitle('Lịch tập theo ngày'),
              for (final d in c.days)
                _DayCard(
                  day: d,
                  isToday: d.day == c.currentDay,
                  imageUrl: (String? url) => url == null ? null : api.resolveUrl(url),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoteBox extends StatelessWidget {
  const _NoteBox({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.medical_information_outlined, size: 18, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.4)),
          ),
        ],
      ),
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({required this.day, required this.isToday, required this.imageUrl});
  final CourseDay day;
  final bool isToday;
  final String? Function(String?) imageUrl;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = courseItemColor(context, day.status);
    final weekday = DateFormat('EEEE', 'vi').format(day.date);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      shape: isToday
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: scheme.primary, width: 1.5),
            )
          : null,
      child: ExpansionTile(
        initiallyExpanded: isToday,
        shape: const Border(),
        leading: Icon(courseItemIcon(day.status), color: color),
        title: Text(
          isToday ? 'Ngày ${day.day} · Hôm nay' : 'Ngày ${day.day}',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text('$weekday, ${fmtDate(day.date)} · ${day.items.length} bài'),
        trailing: StatusBadge(label: day.status.label, color: color, compact: true),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        children: [
          for (final i in day.items) _ItemTile(item: i, imageUrl: imageUrl(i.guideImageUrl)),
        ],
      ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, this.imageUrl});
  final CourseItem item;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final i = item;
    final color = courseItemColor(context, i.status);
    final done = i.status == CourseItemStatus.completed;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            // Bài hôm nay: tập theo khoá; ngày khác: chỉ mở xem hướng dẫn
            onTap: () => context.push(
              '/exercise/${i.exerciseId}${i.isTrainable ? '?rx=${i.prescriptionId}' : ''}',
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ExerciseThumb(code: i.exerciseCode, imageUrl: imageUrl, size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              i.exerciseName,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            StatusBadge(
                              label: i.status.label,
                              color: color,
                              icon: courseItemIcon(i.status),
                              compact: true,
                            ),
                          ],
                        ),
                      ),
                      if (i.isTrainable)
                        Icon(Icons.play_circle_fill_rounded, color: scheme.primary, size: 30),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: AnimatedProgressBar(
                          value: i.progress,
                          height: 6,
                          color: done ? AppColors.success : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${i.validReps}/${i.targetReps} lần',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                      ),
                    ],
                  ),
                  if (i.notes != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Bác sĩ dặn: ${i.notes}',
                      style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
          ),
          for (final s in i.sessions) _SessionRow(session: s),
        ],
      ),
    );
  }
}

/// Một video đã nộp: giờ nộp, điểm AI, kết luận bác sĩ.
class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.session});
  final CourseSessionBrief session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final t = Theme.of(context).textTheme;
    return InkWell(
      onTap: () => context.push('/session/${s.id}'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
        child: Row(
          children: [
            const Icon(Icons.videocam_outlined, size: 16),
            const SizedBox(width: 6),
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${DateFormat('HH:mm dd/MM').format(s.createdAt)} · '
                    '${s.score != null ? '${s.score!.toStringAsFixed(0)} điểm' : s.status.label}',
                    style: t.bodySmall,
                  ),
                  if (reviewInfo(s.reviewStatus, s.reviewResult) != null)
                    ReviewBadge(status: s.reviewStatus, result: s.reviewResult),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, size: 18),
          ],
        ),
      ),
    );
  }
}
