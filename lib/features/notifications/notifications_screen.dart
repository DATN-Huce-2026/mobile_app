import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/app_notification.dart';
import '../../shared/widgets.dart';

/// Các tab gốc của thanh điều hướng: phải dùng go (đổi tab), không push chồng.
const _shellRoutes = {'/home', '/schedule', '/history', '/profile'};

/// Trung tâm thông báo: gom mọi nguồn (bác sĩ, kết quả tập, nhắc nhở, hệ thống).
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool _unreadOnly = false;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 400) {
        ref.read(notificationListProvider(_unreadOnly).notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _open(AppNotification n) async {
    // Lỗi đánh dấu đã đọc không chặn việc mở màn hình
    ref.read(notificationListProvider(_unreadOnly).notifier).markRead(n.id).ignore();
    final route = n.safeRoute;
    if (route == null || !mounted) return;
    _shellRoutes.contains(route) ? context.go(route) : context.push(route);
  }

  Future<void> _markAll() async {
    try {
      await ref.read(notificationListProvider(_unreadOnly).notifier).markAllRead();
      // Tab còn lại cũng cần cập nhật
      ref.invalidate(notificationListProvider(!_unreadOnly));
    } catch (e) {
      if (mounted) showSnack(context, 'Không đánh dấu được: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(notificationListProvider(_unreadOnly));
    final unread = ref.watch(unreadNotificationCountProvider).value ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Thông báo'),
        actions: [
          TextButton.icon(
            onPressed: unread == 0 ? null : _markAll,
            icon: const Icon(Icons.done_all, size: 20),
            label: const Text('Đọc tất cả'),
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                const ButtonSegment(value: false, label: Text('Tất cả')),
                ButtonSegment(value: true, label: Text('Chưa đọc${unread > 0 ? ' ($unread)' : ''}')),
              ],
              selected: {_unreadOnly},
              onSelectionChanged: (s) {
                setState(() => _unreadOnly = s.first);
                if (_scroll.hasClients) _scroll.jumpTo(0);
              },
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              refreshNotifications(ref);
              await ref.read(notificationListProvider(_unreadOnly).future);
            },
            child: list.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ListView(children: [
                ErrorView(
                    message: '$e',
                    onRetry: () => ref.invalidate(notificationListProvider(_unreadOnly))),
              ]),
              data: (page) {
                if (page.items.isEmpty) {
                  return ListView(children: [
                    const SizedBox(height: 80),
                    EmptyView(
                      icon: Icons.notifications_none,
                      message: _unreadOnly
                          ? 'Bạn đã đọc hết thông báo.'
                          : 'Chưa có thông báo nào.',
                    ),
                  ]);
                }
                return ListView.builder(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: page.items.length + 1,
                  itemBuilder: (context, i) {
                    if (i == page.items.length) return _Footer(page: page, unreadOnly: _unreadOnly);
                    final n = page.items[i];
                    final newDay =
                        i == 0 || !sameDay(page.items[i - 1].createdAt, n.createdAt);
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (newDay) _DayHeader(date: n.createdAt),
                      _NotificationTile(n: n, onTap: () => _open(n)),
                    ]);
                  },
                );
              },
            ),
          ),
        ),
      ]),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.n, required this.onTap});
  final AppNotification n;
  final VoidCallback onTap;

  (IconData, Color) _style(ColorScheme s) => switch (n.type) {
        NotificationType.doctorComment => (Icons.chat_outlined, s.primary),
        NotificationType.conclusion => (Icons.assignment_turned_in_outlined, Colors.indigo),
        NotificationType.planUpdate => (Icons.edit_calendar, Colors.orange),
        NotificationType.aiResult => (Icons.insights, AppColors.success),
        NotificationType.painReport => (Icons.pan_tool_outlined, AppColors.danger),
        NotificationType.reminder => (Icons.alarm, AppColors.warning),
        NotificationType.system => (Icons.info_outline, s.outline),
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, color) = _style(scheme);
    return Material(
      // Chưa đọc: nền nhấn nhẹ để dễ nhận ra
      color: n.read ? Colors.transparent : scheme.primaryContainer.withValues(alpha: 0.35),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: color.withValues(alpha: 0.15),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: n.read ? FontWeight.w500 : FontWeight.w700)),
                const SizedBox(height: 2),
                Text(n.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 4),
                Text(fmtRelative(n.createdAt),
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
              ]),
            ),
            if (!n.read)
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 6),
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.date});
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final d = dateOnly(date);
    final label = d == today
        ? 'Hôm nay'
        : d == today.subtract(const Duration(days: 1))
            ? 'Hôm qua'
            : DateFormat('EEEE, dd/MM/yyyy', 'vi').format(d);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(label,
          style: Theme.of(context)
              .textTheme
              .labelLarge
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
    );
  }
}

class _Footer extends ConsumerWidget {
  const _Footer({required this.page, required this.unreadOnly});
  final NotificationPage page;
  final bool unreadOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (page.loadingMore) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
            child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))),
      );
    }
    if (page.loadMoreError != null || page.hasMore) {
      return Center(
        child: TextButton.icon(
          onPressed: () => ref.read(notificationListProvider(unreadOnly).notifier).loadMore(),
          icon: const Icon(Icons.refresh),
          label: Text(page.loadMoreError != null ? 'Không tải được, thử lại' : 'Xem thêm'),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Text('Không còn thông báo cũ hơn',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
    );
  }
}
