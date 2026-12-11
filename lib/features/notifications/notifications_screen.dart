import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/notification.dart';
import '../../shared/widgets.dart';

/// Danh sách thông báo; bấm để đánh dấu đã đọc và mở đúng màn hình.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(notificationsProvider);
    final hasUnread = list.value?.any((n) => !n.isRead) ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Thông báo'),
        actions: [
          if (hasUnread)
            TextButton(
              onPressed: () async {
                try {
                  await ref.read(notificationsProvider.notifier).markAllRead();
                } catch (e) {
                  if (context.mounted) _showError(context, e);
                }
              },
              child: const Text('Đọc tất cả'),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(notificationsProvider);
          ref.invalidate(unreadCountProvider);
          try {
            await ref.read(notificationsProvider.future);
          } catch (_) {
            // lỗi hiện qua AsyncView
          }
        },
        child: AsyncView<List<AppNotification>>(
          value: list,
          onRetry: () => ref.invalidate(notificationsProvider),
          data: (items) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: items.isEmpty
                ? const [
                    EmptyView(
                      icon: Icons.notifications_none_rounded,
                      title: 'Chưa có thông báo',
                      message:
                          'Khi bác sĩ giao khoá tập hoặc đánh giá video, thông báo sẽ hiện ở đây.',
                    ),
                  ]
                : [for (final n in items) _NotificationTile(n: n)],
          ),
        ),
      ),
    );
  }
}

void _showError(BuildContext context, Object e) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
}

(IconData, Color) _look(BuildContext context, AppNotification n) {
  final scheme = Theme.of(context).colorScheme;
  return switch (n.type) {
    'course_assigned' => (Icons.event_note_rounded, scheme.primary),
    'course_cancelled' => (Icons.event_busy_rounded, scheme.outline),
    'daily_reminder' => (Icons.alarm_rounded, AppColors.warning),
    'ai_result_ready' => (Icons.auto_awesome_rounded, scheme.primary),
    'ai_result_failed' => (Icons.error_outline_rounded, AppColors.danger),
    'session_reviewed' => (
      n.data['review_result'] == 'needs_retry' ? Icons.replay_rounded : Icons.verified_rounded,
      n.data['review_result'] == 'needs_retry' ? AppColors.danger : AppColors.success,
    ),
    'session_missed' => (Icons.event_busy_rounded, AppColors.danger),
    _ => (Icons.notifications_rounded, scheme.primary),
  };
}

class _NotificationTile extends ConsumerWidget {
  const _NotificationTile({required this.n});
  final AppNotification n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final (icon, color) = _look(context, n);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      color: n.isRead ? null : scheme.primaryContainer.withValues(alpha: 0.35),
      child: InkWell(
        onTap: () {
          ref.read(notificationsProvider.notifier).markRead(n).catchError((_) {});
          final route = n.route;
          if (route == '/home') {
            context.go('/home');
          } else if (route != null) {
            context.push(route);
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.13),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            n.title,
                            style: TextStyle(
                              fontWeight: n.isRead ? FontWeight.w600 : FontWeight.w800,
                            ),
                          ),
                        ),
                        if (!n.isRead)
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(n.body, style: t.bodyMedium?.copyWith(height: 1.35)),
                    const SizedBox(height: 6),
                    Text(
                      fmtRelative(n.createdAt),
                      style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nút chuông có badge số chưa đọc, dùng trên AppBar.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(unreadCountProvider).value ?? 0;
    return IconButton(
      tooltip: 'Thông báo',
      onPressed: () async {
        await context.push('/notifications');
        if (context.mounted) ref.invalidate(unreadCountProvider);
      },
      icon: Badge(
        isLabelVisible: count > 0,
        label: Text(count > 99 ? '99+' : '$count'),
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}
