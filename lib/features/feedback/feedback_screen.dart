import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/feedback.dart';
import '../../shared/widgets.dart';

/// Nhận xét, điều chỉnh đơn và kết luận của bác sĩ.
class FeedbackScreen extends ConsumerWidget {
  const FeedbackScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nhận xét của bác sĩ')),
      body: AsyncView<List<DoctorFeedback>>(
        value: ref.watch(feedbackProvider),
        onRetry: () => ref.invalidate(feedbackProvider),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyView(
                icon: Icons.chat_bubble_outline, message: 'Bác sĩ chưa gửi nhận xét nào.');
          }
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(feedbackProvider);
              await ref.read(feedbackProvider.future);
            },
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) => _FeedbackCard(
                f: list[i],
                onOpen: () async {
                  if (!list[i].read) {
                    await ref.read(repositoryProvider).markFeedbackRead(list[i].id);
                    ref.invalidate(feedbackProvider);
                  }
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _FeedbackCard extends StatefulWidget {
  const _FeedbackCard({required this.f, required this.onOpen});
  final DoctorFeedback f;
  final VoidCallback onOpen;

  @override
  State<_FeedbackCard> createState() => _FeedbackCardState();
}

class _FeedbackCardState extends State<_FeedbackCard> {
  late bool _expanded = !widget.f.read;

  @override
  void initState() {
    super.initState();
    if (!widget.f.read) WidgetsBinding.instance.addPostFrameCallback((_) => widget.onOpen());
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.f;
    final scheme = Theme.of(context).colorScheme;
    final (icon, color) = switch (f.type) {
      FeedbackType.comment => (Icons.chat_outlined, scheme.primary),
      FeedbackType.planUpdate => (Icons.edit_calendar, Colors.orange),
      FeedbackType.conclusion => (Icons.assignment_turned_in_outlined, Colors.indigo),
    };
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _expanded = !_expanded),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(
                backgroundColor: color.withValues(alpha: 0.12),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(f.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text('${f.type.label} · ${fmtDateTime(f.createdAt)}',
                      style: Theme.of(context).textTheme.bodySmall),
                ]),
              ),
              if (!f.read)
                Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: scheme.error, shape: BoxShape.circle)),
            ]),
            const SizedBox(height: 10),
            Text(f.content,
                maxLines: _expanded ? null : 2,
                overflow: _expanded ? null : TextOverflow.ellipsis),
            if (_expanded) ...[
              const SizedBox(height: 8),
              Text(f.doctorName, style: Theme.of(context).textTheme.labelMedium),
              if (f.type == FeedbackType.planUpdate || f.sessionId != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => f.sessionId != null
                        ? context.push('/session/${f.sessionId}')
                        : context.go('/schedule'),
                    child: Text(f.sessionId != null ? 'Xem buổi tập' : 'Xem lộ trình mới'),
                  ),
                ),
            ],
          ]),
        ),
      ),
    );
  }
}
