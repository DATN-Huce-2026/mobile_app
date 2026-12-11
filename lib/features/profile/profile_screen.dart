import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/care.dart';
import '../../shared/widgets.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Đăng xuất?'),
        content: const Text('Bạn sẽ cần đăng nhập lại để tiếp tục tập luyện và xem phác đồ.'),
        actions: [
          DialogActions(
            cancelText: 'Huỷ',
            confirmText: 'Đăng xuất',
            confirmColor: Theme.of(context).colorScheme.error,
            onCancel: () => Navigator.pop(c, false),
            onConfirm: () => Navigator.pop(c, true),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(authProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).value;
    final settings = ref.watch(settingsProvider).value;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Hồ sơ')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(profileProvider);
          ref.invalidate(prescriptionsProvider);
          await ref
              .read(profileProvider.future)
              .catchError((_) => const PatientProfile(patientId: 0));
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            if (user != null)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [scheme.primaryContainer, scheme.primary.withValues(alpha: 0.16)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: scheme.primary.withValues(alpha: 0.18)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: scheme.primary.withValues(alpha: 0.35), width: 2),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        user.fullName
                                .trim()
                                .split(' ')
                                .last
                                .characters
                                .firstOrNull
                                ?.toUpperCase() ??
                            '?',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.fullName,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Tài khoản: ${user.username}',
                            style: TextStyle(
                              color: scheme.onPrimaryContainer.withValues(alpha: 0.85),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (user.createdAt != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Tham gia từ ${fmtDate(user.createdAt!)}',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: scheme.onPrimaryContainer.withValues(alpha: 0.75),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SectionTitle('Hồ sơ bệnh án'),
            const _MedicalCard(),
            const SectionTitle('Điều trị'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.event_note_outlined, color: scheme.primary),
                ),
                title: const Text('Khoá tập của tôi', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Lịch tập theo ngày và kết quả từng bài'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/courses'),
              ),
            ),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.assignment_outlined, color: scheme.primary),
                ),
                title: const Text('Phác đồ của tôi', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const _PrescriptionCount(),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/prescriptions'),
              ),
            ),
            const SectionTitle('Cài đặt'),
            if (settings != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.palette_outlined, color: scheme.primary),
                          const SizedBox(width: 12),
                          const Text(
                            'Giao diện hiển thị',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<ThemeMode>(
                          segments: const [
                            ButtonSegment(
                              value: ThemeMode.system,
                              icon: Icon(Icons.brightness_auto_outlined),
                              label: Text('Hệ thống'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              icon: Icon(Icons.light_mode_outlined),
                              label: Text('Sáng'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              icon: Icon(Icons.dark_mode_outlined),
                              label: Text('Tối'),
                            ),
                          ],
                          selected: {settings.themeMode},
                          onSelectionChanged: (s) => ref
                              .read(settingsProvider.notifier)
                              .save(settings.copyWith(themeMode: s.first)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: scheme.error,
                side: BorderSide(color: scheme.error.withValues(alpha: 0.45)),
              ),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Đăng xuất'),
              onPressed: () => _confirmLogout(context, ref),
            ),
          ],
        ),
      ),
    );
  }
}

/// Chẩn đoán, tiền sử, mục tiêu điều trị và lưu ý an toàn do bác sĩ ghi.
class _MedicalCard extends ConsumerWidget {
  const _MedicalCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return ref
        .watch(profileProvider)
        .when(
          loading: () => const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
          error: (e, _) => Card(
            child: ErrorView(message: '$e', onRetry: () => ref.invalidate(profileProvider)),
          ),
          data: (p) => Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.medical_services_outlined, color: scheme.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Bác sĩ phụ trách',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                            Text(
                              p.doctorName ?? 'Chưa được phân công',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Divider(height: 1),
                  const SizedBox(height: 6),
                  if (p.isEmpty)
                    const InfoRow(label: 'Hồ sơ', value: 'Bác sĩ chưa cập nhật hồ sơ bệnh án.')
                  else ...[
                    if (p.diagnosis != null) InfoRow(label: 'Chẩn đoán', value: p.diagnosis!),
                    if (p.injuryHistory != null)
                      InfoRow(label: 'Tiền sử chấn thương', value: p.injuryHistory!),
                    if (p.treatmentGoals != null)
                      InfoRow(label: 'Mục tiêu điều trị', value: p.treatmentGoals!),
                    if (p.safetyNotes != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.health_and_safety_outlined,
                              color: AppColors.warning,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Lưu ý an toàn',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                      color: AppColors.warning,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    p.safetyNotes!,
                                    style: Theme.of(context).textTheme.bodyMedium
                                        ?.copyWith(height: 1.35),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        );
  }
}

class _PrescriptionCount extends ConsumerWidget {
  const _PrescriptionCount();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(prescriptionsProvider).value?.where((p) => !p.inCourse).toList();
    if (list == null) return const Text('Bài tập bác sĩ giao lẻ');
    if (list.isEmpty) return const Text('Không có phác đồ lẻ');
    final current = list.where((p) => p.isCurrent(DateTime.now())).length;
    return Text('$current bài đang áp dụng · ${list.length} bài tất cả');
  }
}
