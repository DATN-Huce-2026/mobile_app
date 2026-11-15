import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/providers.dart';
import '../../core/utils/formatters.dart';
import '../../services/notification_service.dart';
import '../../shared/widgets.dart';
import 'user_avatar.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final patient = ref.watch(authProvider).value;
    final health = ref.watch(healthProfileProvider).value;
    final settings = ref.watch(settingsProvider).value;
    final unread = (ref.watch(feedbackProvider).value ?? []).where((f) => !f.read).length;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Hồ sơ')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          if (patient != null)
            // Bấm thẻ để xem tổng quan, bấm ảnh để đổi ảnh đại diện
            Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => context.push('/profile/overview'),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    UserAvatar(
                      patient: patient,
                      radius: 30,
                      onTap: () => showChangeAvatarSheet(context, ref),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(patient.fullName,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                        Text(patient.phone),
                        if (patient.dateOfBirth != null)
                          Text('${patient.gender ?? ''} · ${fmtDate(patient.dateOfBirth!)}',
                              style: Theme.of(context).textTheme.bodySmall),
                        const SizedBox(height: 4),
                        Text('Xem thông tin tổng quan',
                            style: TextStyle(color: scheme.primary, fontSize: 13)),
                      ]),
                    ),
                    Icon(Icons.chevron_right, color: scheme.outline),
                  ]),
                ),
              ),
            ),
          // Chi tiết điều trị & sức khỏe xem ở Thông tin tổng quan, ở đây chỉ để thao tác
          const SectionTitle('Hồ sơ của tôi'),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.edit_note),
                title: const Text('Cập nhật hồ sơ sức khỏe'),
                subtitle: Text(health?.updatedAt == null
                    ? 'Khai báo tình trạng, tiền sử chấn thương'
                    : 'Cập nhật lần cuối ${fmtDateTime(health!.updatedAt!)}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/health-profile'),
              ),
              const Divider(height: 1, indent: 56),
              ListTile(
                leading: Badge(
                  isLabelVisible: unread > 0,
                  label: Text('$unread'),
                  child: const Icon(Icons.medical_services_outlined),
                ),
                title: const Text('Nhận xét của bác sĩ'),
                subtitle: Text(unread > 0 ? '$unread nhận xét chưa đọc' : 'Nhận xét, kết luận, điều chỉnh đơn'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/feedback'),
              ),
            ]),
          ),
          const SectionTitle('Cài đặt'),
          if (settings != null)
            Card(
              child: Column(children: [
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_active_outlined),
                  title: const Text('Nhắc lịch tập hằng ngày'),
                  subtitle: Text(
                      'Lúc ${settings.reminderHour.toString().padLeft(2, '0')}:${settings.reminderMinute.toString().padLeft(2, '0')}'),
                  value: settings.reminderEnabled,
                  onChanged: (v) async {
                    if (v) await NotificationService.instance.requestPermission();
                    await ref
                        .read(settingsProvider.notifier)
                        .save(settings.copyWith(reminderEnabled: v));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.schedule),
                  title: const Text('Giờ nhắc'),
                  enabled: settings.reminderEnabled,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final t = await showTimePicker(
                      context: context,
                      initialTime:
                          TimeOfDay(hour: settings.reminderHour, minute: settings.reminderMinute),
                    );
                    if (t == null) return;
                    await ref
                        .read(settingsProvider.notifier)
                        .save(settings.copyWith(reminderHour: t.hour, reminderMinute: t.minute));
                    if (context.mounted) showSnack(context, 'Đã đặt nhắc lúc ${t.format(context)}');
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.record_voice_over_outlined),
                  title: const Text('Hướng dẫn bằng giọng nói'),
                  value: settings.voiceFeedback,
                  onChanged: (v) =>
                      ref.read(settingsProvider.notifier).save(settings.copyWith(voiceFeedback: v)),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.architecture),
                  title: const Text('Hiển thị số đo góc khớp'),
                  value: settings.showAngle,
                  onChanged: (v) =>
                      ref.read(settingsProvider.notifier).save(settings.copyWith(showAngle: v)),
                ),
                // Chọn giao diện sáng / tối / theo hệ thống
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Row(children: [
                      Icon(Icons.palette_outlined),
                      SizedBox(width: 16),
                      Text('Giao diện', style: TextStyle(fontSize: 16)),
                    ]),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment(
                              value: ThemeMode.system,
                              icon: Icon(Icons.brightness_auto),
                              label: Text('Hệ thống')),
                          ButtonSegment(
                              value: ThemeMode.light,
                              icon: Icon(Icons.light_mode),
                              label: Text('Sáng')),
                          ButtonSegment(
                              value: ThemeMode.dark,
                              icon: Icon(Icons.dark_mode),
                              label: Text('Tối')),
                        ],
                        selected: {settings.themeMode},
                        onSelectionChanged: (s) => ref
                            .read(settingsProvider.notifier)
                            .save(settings.copyWith(themeMode: s.first)),
                      ),
                    ),
                  ]),
                ),
              ]),
            ),
          const SectionTitle('Quyền riêng tư'),
          Card(
            child: SwitchListTile(
              secondary: const Icon(Icons.privacy_tip_outlined),
              title: const Text('Cho phép lưu video buổi tập'),
              subtitle: const Text(
                  'Video được làm mờ khuôn mặt trước khi lưu lên máy chủ. Tắt: chỉ gửi toạ độ khung xương.'),
              isThreeLine: true,
              value: health?.consentVideoStorage ?? false,
              onChanged: health == null
                  ? null
                  : (v) async {
                      if (v && !await _confirmConsent(context)) return;
                      await ref
                          .read(repositoryProvider)
                          .updateHealthProfile(health.copyWith(consentVideoStorage: v));
                      ref.invalidate(healthProfileProvider);
                    },
            ),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
            icon: const Icon(Icons.logout),
            label: const Text('Đăng xuất'),
            onPressed: () => ref.read(authProvider.notifier).logout(),
          ),
          if (AppConfig.useMock) ...[
            const SizedBox(height: 8),
            Text('Đang chạy dữ liệu mẫu (USE_MOCK=true)',
                textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
    );
  }

  Future<bool> _confirmConsent(BuildContext context) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Đồng ý lưu video'),
        content: const Text(
          'Bạn đồng ý cho phép lưu video buổi tập (đã làm mờ khuôn mặt) trên máy chủ của phòng khám '
          'để bác sĩ xem lại các rep bị lỗi. Video chỉ bác sĩ phụ trách được xem và bạn có thể '
          'rút lại sự đồng ý bất kỳ lúc nào.',
        ),
        actions: [
          DialogActions(
            cancelText: 'Không đồng ý',
            confirmText: 'Đồng ý',
            onCancel: () => Navigator.pop(c, false),
            onConfirm: () => Navigator.pop(c, true),
          ),
        ],
      ),
    );
    return r ?? false;
  }
}
