import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/session.dart';
import '../../shared/widgets.dart';

final _sessionProvider = FutureProvider.family<SessionResult, String>(
  (ref, id) => ref.watch(repositoryProvider).getSession(id),
);

/// Kết quả chi tiết một buổi tập.
class SessionResultScreen extends ConsumerWidget {
  const SessionResultScreen({super.key, required this.sessionId, this.initial});
  final String sessionId;
  final SessionResult? initial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kết quả buổi tập'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
        ),
      ),
      body: initial != null
          ? _Body(s: initial!)
          : AsyncView<SessionResult>(
              value: ref.watch(_sessionProvider(sessionId)),
              onRetry: () => ref.invalidate(_sessionProvider(sessionId)),
              data: (s) => _Body(s: s),
            ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.s});
  final SessionResult s;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final color = scoreColor(s.score);
    final errors = s.errorCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              Text(s.exerciseName,
                  textAlign: TextAlign.center,
                  style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              Text(fmtDateTime(s.startedAt), style: t.bodySmall),
              const SizedBox(height: 16),
              SizedBox(
                width: 130,
                height: 130,
                child: Stack(fit: StackFit.expand, children: [
                  CircularProgressIndicator(
                    value: s.score / 100,
                    strokeWidth: 12,
                    color: color,
                    backgroundColor: color.withValues(alpha: 0.15),
                  ),
                  Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(s.score.toStringAsFixed(0),
                          style: t.displaySmall?.copyWith(fontWeight: FontWeight.w800, color: color)),
                      Text(gradeOf(s.score), style: TextStyle(color: color)),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              Chip(
                avatar: Icon(
                  switch (s.status) {
                    SessionStatus.completed => Icons.check_circle,
                    SessionStatus.stopped => Icons.stop_circle,
                    SessionStatus.painStopped => Icons.pan_tool,
                  },
                  color: s.status == SessionStatus.completed ? AppColors.success : AppColors.danger,
                  size: 18,
                ),
                label: Text(s.status.label),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.7,
          children: [
            StatTile(
                label: 'Rep hoàn thành',
                value: '${s.completedReps}/${s.targetReps}',
                icon: Icons.fitness_center),
            StatTile(
                label: 'Rep đúng chuẩn',
                value: '${s.correctReps}',
                icon: Icons.verified,
                color: AppColors.success),
            StatTile(
                label: 'Rep chưa đạt',
                value: '${s.incompleteReps}',
                icon: Icons.trending_down,
                color: AppColors.warning),
            StatTile(
                label: 'Thời gian tập',
                value: fmtDuration(s.durationSeconds),
                icon: Icons.timer_outlined),
          ],
        ),
        if (s.painEvent != null) ...[
          const SectionTitle('Ghi nhận dừng do đau'),
          _PainCard(p: s.painEvent!, messages: s.errorMessages),
        ],
        const SectionTitle('Lỗi sai thường gặp'),
        if (errors.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.thumb_up_alt_outlined, color: AppColors.success),
              title: Text('Không phát hiện lỗi tư thế. Tuyệt vời!'),
            ),
          )
        else
          Card(
            child: Column(children: [
              for (final e in errors)
                ListTile(
                  leading: const Icon(Icons.warning_amber, color: AppColors.danger),
                  title: Text(s.errorMessages[e.key] ?? e.key),
                  trailing: Text('${e.value} lần',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
            ]),
          ),
        if (s.reps.isNotEmpty) ...[
          const SectionTitle('Chi tiết từng rep'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final r in s.reps)
                  Tooltip(
                    message:
                        'Hiệp ${r.set} · góc ${r.peakAngle.round()}° · ${(r.durationMs / 1000).toStringAsFixed(1)}s'
                        '${r.errors.isEmpty ? '' : '\n${r.errors.map((e) => s.errorMessages[e] ?? e).join(', ')}'}',
                    child: CircleAvatar(
                      radius: 18,
                      backgroundColor: r.correct ? AppColors.success : AppColors.warning,
                      child: Text('${r.index}',
                          style: const TextStyle(color: Colors.white, fontSize: 12)),
                    ),
                  ),
              ]),
            ),
          ),
          const SizedBox(height: 4),
          Text('Xanh: đúng chuẩn · Vàng: có lỗi tư thế. Nhấn giữ để xem chi tiết.',
              style: t.bodySmall),
        ],
        if (s.doctorComment != null) ...[
          const SectionTitle('Nhận xét của bác sĩ'),
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Padding(padding: const EdgeInsets.all(16), child: Text(s.doctorComment!)),
          ),
        ],
        if (s.avgFps != null) ...[
          const SizedBox(height: 16),
          Text('Tốc độ xử lý AI trung bình: ${s.avgFps!.toStringAsFixed(0)} FPS',
              textAlign: TextAlign.center, style: t.bodySmall),
        ],
        const SizedBox(height: 16),
        FilledButton(onPressed: () => context.go('/home'), child: const Text('Về trang chủ')),
      ],
    );
  }
}

class _PainCard extends StatelessWidget {
  const _PainCard({required this.p, required this.messages});
  final PainEvent p;
  final Map<String, String> messages;

  @override
  Widget build(BuildContext context) {
    final onCard = Theme.of(context).colorScheme.onErrorContainer;
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            SizedBox(
                width: 130,
                child: Text(k, style: TextStyle(color: onCard.withValues(alpha: 0.7)))),
            Expanded(child: Text(v, style: TextStyle(color: onCard))),
          ]),
        );
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          row('Thời điểm', '${fmtDateTime(p.at)} (giây thứ ${p.elapsedSeconds})'),
          row('Vị trí trong bài', 'Hiệp ${p.set}, rep ${p.rep}'),
          row('Mức độ đau', '${p.painLevel}/10'),
          if (p.bodyArea != null) row('Vị trí đau', p.bodyArea!),
          if (p.currentAngle != null) row('Góc khớp lúc dừng', '${p.currentAngle!.round()}°'),
          if (p.activeErrors.isNotEmpty)
            row('Lỗi đang mắc', p.activeErrors.map((e) => messages[e] ?? e).join(', ')),
          if (p.note != null) row('Ghi chú', p.note!),
          const SizedBox(height: 8),
          const Text('Thông tin này đã được gửi cho bác sĩ điều trị.',
              style: TextStyle(fontStyle: FontStyle.italic)),
        ]),
      ),
    );
  }
}
