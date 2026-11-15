import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/paging.dart';
import '../../data/models/plan.dart';
import '../../data/models/session.dart';
import '../../shared/widgets.dart';
import 'exercise_card.dart';

/// Lịch tập theo tuần + danh sách toàn bộ bài trong lộ trình.
class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  DateTime _selected = dateOnly(DateTime.now());
  late DateTime _weekStart = _mondayOf(_selected);

  static DateTime _mondayOf(DateTime d) => dateOnly(d).subtract(Duration(days: d.weekday - 1));

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(planProvider);
    // Chỉ tải buổi tập trong tuần đang xem
    final sessions = ref
            .watch(sessionsInRangeProvider(SessionQuery(
              from: _weekStart,
              to: _weekStart.add(const Duration(days: 6)),
            )))
            .value ??
        const <SessionResult>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Lộ trình tập luyện')),
      body: AsyncView<TreatmentPlan?>(
        value: plan,
        onRetry: () => ref.invalidate(planProvider),
        data: (plan) {
          if (plan == null) {
            return const EmptyView(
                icon: Icons.event_busy, message: 'Chưa có lộ trình tập luyện.');
          }
          final dayItems = plan.itemsOn(_selected);
          final doneIds = sessions
              .where((s) => sameDay(s.startedAt, _selected) && s.status == SessionStatus.completed)
              .map((s) => s.assignmentId)
              .toSet();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              _PlanHeader(plan: plan),
              const SizedBox(height: 16),
              _WeekStrip(
                weekStart: _weekStart,
                selected: _selected,
                plan: plan,
                sessions: sessions,
                onSelect: (d) => setState(() => _selected = d),
                onShift: (w) => setState(() => _weekStart = _weekStart.add(Duration(days: 7 * w))),
              ),
              SectionTitle(DateFormat('EEEE, dd/MM', 'vi').format(_selected)),
              if (dayItems.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('Không có bài tập trong ngày này.'),
                  ),
                ),
              for (final item in dayItems)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ExerciseCard(
                    item: item,
                    done: doneIds.contains(item.id),
                    onTap: () => context.push('/exercise/${item.id}'),
                  ),
                ),
              SectionTitle('Tất cả bài trong lộ trình (${plan.items.length})'),
              for (final item in plan.items)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(item.exercise.name),
                    subtitle: Text(
                        '${item.sets}×${item.reps} · ${item.weekdays.length == 7 ? 'Hằng ngày' : item.weekdays.map((d) => weekdayNames[d]).join(', ')}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/exercise/${item.id}'),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _PlanHeader extends StatelessWidget {
  const _PlanHeader({required this.plan});
  final TreatmentPlan plan;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(plan.title, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          _row(Icons.flag_outlined, plan.phase),
          _row(Icons.medical_information_outlined, plan.diagnosis),
          _row(Icons.date_range, '${fmtDate(plan.startDate)} – ${fmtDate(plan.endDate)}'),
          _row(Icons.person_outline, plan.doctorName),
          if (plan.goals.isNotEmpty) ...[
            const Divider(height: 20),
            Text('Mục tiêu', style: t.labelLarge),
            const SizedBox(height: 4),
            Text(plan.goals),
          ],
        ]),
      ),
    );
  }

  Widget _row(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(children: [
          Icon(icon, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ]),
      );
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.weekStart,
    required this.selected,
    required this.plan,
    required this.sessions,
    required this.onSelect,
    required this.onShift,
  });

  final DateTime weekStart;
  final DateTime selected;
  final TreatmentPlan plan;
  final List<SessionResult> sessions;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<int> onShift;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = dateOnly(DateTime.now());
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(children: [
          Row(children: [
            IconButton(onPressed: () => onShift(-1), icon: const Icon(Icons.chevron_left)),
            Expanded(
              child: Text(
                '${fmtShortDate(weekStart)} – ${fmtShortDate(weekStart.add(const Duration(days: 6)))}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(onPressed: () => onShift(1), icon: const Icon(Icons.chevron_right)),
          ]),
          Row(
            children: List.generate(7, (i) {
              final d = weekStart.add(Duration(days: i));
              final items = plan.itemsOn(d);
              final done = sessions
                  .where((s) => sameDay(s.startedAt, d) && s.status == SessionStatus.completed)
                  .map((s) => s.assignmentId)
                  .toSet();
              final allDone = items.isNotEmpty && items.every((it) => done.contains(it.id));
              final missed = items.isNotEmpty && d.isBefore(today) && !allDone;
              final isSel = sameDay(d, selected);
              return Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onSelect(d),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: isSel ? scheme.primary : null,
                      borderRadius: BorderRadius.circular(12),
                      border: sameDay(d, today) && !isSel ? Border.all(color: scheme.primary) : null,
                    ),
                    child: Column(children: [
                      Text(weekdayNames[d.weekday]!,
                          style: TextStyle(
                              fontSize: 12, color: isSel ? scheme.onPrimary : scheme.outline)),
                      const SizedBox(height: 4),
                      Text('${d.day}',
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: isSel ? scheme.onPrimary : null)),
                      const SizedBox(height: 4),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: items.isEmpty
                              ? Colors.transparent
                              : allDone
                                  ? AppColors.success
                                  : missed
                                      ? AppColors.danger
                                      : (isSel ? scheme.onPrimary : scheme.primary),
                        ),
                      ),
                    ]),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 8),
          const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _Legend(color: AppColors.success, text: 'Đã tập đủ'),
            SizedBox(width: 16),
            _Legend(color: AppColors.danger, text: 'Bỏ lỡ'),
            SizedBox(width: 16),
            _Legend(color: AppColors.primary, text: 'Có lịch'),
          ]),
        ]),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.text});
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
            width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 12)),
      ]);
}
