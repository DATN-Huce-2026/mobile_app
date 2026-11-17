import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/providers.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/paging.dart';
import '../../data/models/plan.dart';
import '../../data/models/session.dart';
import '../../shared/widgets.dart';
import '../exercises/exercise_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(planProvider);
    ref.invalidate(sessionsInRangeProvider);
    ref.invalidate(feedbackProvider);
    ref.invalidate(unreadNotificationCountProvider);
    await ref.read(planProvider.future);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final patient = ref.watch(authProvider).value;
    final plan = ref.watch(planProvider);
    final today = DateTime.now();
    // Chỉ cần buổi tập hôm nay để biết bài nào đã xong
    final sessions = ref
            .watch(sessionsInRangeProvider(SessionQuery(from: dateOnly(today), to: dateOnly(today))))
            .value ??
        const <SessionResult>[];
    final unread = (ref.watch(feedbackProvider).value ?? []).where((f) => !f.read).length;
    // Chuông: tổng thông báo chưa đọc từ mọi nguồn
    final unreadNotif = ref.watch(unreadNotificationCountProvider).value ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Xin chào, ${patient?.fullName.split(' ').last ?? ''}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(DateFormat('EEEE, dd/MM/yyyy', 'vi').format(today),
              style: Theme.of(context).textTheme.bodySmall),
        ]),
        actions: [
          IconButton(
            tooltip: 'Thông báo',
            onPressed: () => context.push('/notifications'),
            icon: Badge(
              isLabelVisible: unreadNotif > 0,
              label: Text(unreadNotif > 99 ? '99+' : '$unreadNotif'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _refresh(ref),
        child: AsyncView<TreatmentPlan?>(
          value: plan,
          onRetry: () => ref.invalidate(planProvider),
          data: (plan) {
            if (plan == null) {
              return ListView(children: const [
                SizedBox(height: 120),
                EmptyView(
                  icon: Icons.assignment_outlined,
                  message: 'Bác sĩ chưa giao bài tập.\nVui lòng chờ bác sĩ kê đơn tập.',
                ),
              ]);
            }
            final items = plan.itemsOn(today);
            final todaySessions = sessions.where((s) => sameDay(s.startedAt, today)).toList();
            final doneIds = todaySessions
                .where((s) => s.status == SessionStatus.completed)
                .map((s) => s.assignmentId)
                .toSet();
            final done = items.where((i) => doneIds.contains(i.id)).length;

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (unread > 0)
                  Card(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    child: ListTile(
                      leading: const Icon(Icons.medical_services_outlined),
                      title: Text('Bạn có $unread nhận xét mới từ bác sĩ'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/feedback'),
                    ),
                  ),
                if (unread > 0) const SizedBox(height: 12),
                _TodayProgress(done: done, total: items.length),
                SectionTitle('Bài tập hôm nay (${items.length})'),
                if (items.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('Hôm nay là ngày nghỉ theo lộ trình. Hãy vận động nhẹ nhàng nhé!'),
                    ),
                  ),
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ExerciseCard(
                      item: item,
                      done: doneIds.contains(item.id),
                      onTap: () => context.push('/exercise/${item.id}'),
                    ),
                  ),
                const SectionTitle('Lộ trình hiện tại'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(plan.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(plan.phase),
                      const SizedBox(height: 8),
                      Text('${fmtDate(plan.startDate)} – ${fmtDate(plan.endDate)} · ${plan.doctorName}',
                          style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: _planProgress(plan),
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ]),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  double _planProgress(TreatmentPlan p) {
    final total = p.endDate.difference(p.startDate).inDays;
    if (total <= 0) return 1;
    return (DateTime.now().difference(p.startDate).inDays / total).clamp(0.0, 1.0);
  }
}

class _TodayProgress extends StatelessWidget {
  const _TodayProgress({required this.done, required this.total});
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ratio = total == 0 ? 1.0 : done / total;
    return Card(
      color: scheme.primary,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(children: [
          SizedBox(
            width: 64,
            height: 64,
            child: Stack(fit: StackFit.expand, children: [
              CircularProgressIndicator(
                value: ratio,
                strokeWidth: 7,
                backgroundColor: scheme.onPrimary.withValues(alpha: 0.25),
                color: scheme.onPrimary,
              ),
              Center(
                child: Text('${(ratio * 100).round()}%',
                    style: TextStyle(color: scheme.onPrimary, fontWeight: FontWeight.bold)),
              ),
            ]),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Tiến độ hôm nay',
                  style: TextStyle(color: scheme.onPrimary.withValues(alpha: 0.8))),
              const SizedBox(height: 4),
              Text(total == 0 ? 'Ngày nghỉ' : 'Đã tập $done/$total bài',
                  style: TextStyle(
                      color: scheme.onPrimary, fontSize: 20, fontWeight: FontWeight.w700)),
            ]),
          ),
        ]),
      ),
    );
  }
}
