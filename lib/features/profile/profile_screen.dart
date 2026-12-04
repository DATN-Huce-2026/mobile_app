import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/care.dart';
import '../../shared/widgets.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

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
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            if (user != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: scheme.primaryContainer,
                        child: Text(
                          user.fullName.trim().split(' ').last.characters.firstOrNull ?? '?',
                          style: TextStyle(fontSize: 24, color: scheme.onPrimaryContainer),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user.fullName,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                            ),
                            Text('Tài khoản: ${user.username}'),
                            if (user.createdAt != null)
                              Text(
                                'Ngày tạo: ${fmtDate(user.createdAt!)}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SectionTitle('Hồ sơ bệnh án'),
            const _MedicalCard(),
            const SectionTitle('Điều trị'),
            Card(
              child: ListTile(
                title: const Text('Phác đồ của tôi'),
                subtitle: const _PrescriptionCount(),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/prescriptions'),
              ),
            ),
            const SectionTitle('Cài đặt'),
            if (settings != null)
              Card(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.palette_outlined),
                              SizedBox(width: 16),
                              Text('Giao diện', style: TextStyle(fontSize: 16)),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<ThemeMode>(
                              segments: const [
                                ButtonSegment(
                                  value: ThemeMode.system,
                                  icon: Icon(Icons.brightness_auto),
                                  label: Text('Hệ thống'),
                                ),
                                ButtonSegment(
                                  value: ThemeMode.light,
                                  icon: Icon(Icons.light_mode),
                                  label: Text('Sáng'),
                                ),
                                ButtonSegment(
                                  value: ThemeMode.dark,
                                  icon: Icon(Icons.dark_mode),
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
                  ],
                ),
              ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
              icon: const Icon(Icons.logout),
              label: const Text('Đăng xuất'),
              onPressed: () => ref.read(authProvider.notifier).logout(),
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
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Column(
                children: [
                  InfoRow(label: 'Bác sĩ phụ trách', value: p.doctorName ?? 'Chưa được phân công'),
                  if (p.isEmpty)
                    const InfoRow(label: 'Hồ sơ', value: 'Bác sĩ chưa cập nhật hồ sơ bệnh án.')
                  else ...[
                    if (p.diagnosis != null) InfoRow(label: 'Chẩn đoán', value: p.diagnosis!),
                    if (p.injuryHistory != null)
                      InfoRow(label: 'Tiền sử chấn thương', value: p.injuryHistory!),
                    if (p.treatmentGoals != null)
                      InfoRow(label: 'Mục tiêu điều trị', value: p.treatmentGoals!),
                    if (p.safetyNotes != null)
                      InfoRow(label: 'Lưu ý an toàn', value: p.safetyNotes!),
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
    final list = ref.watch(prescriptionsProvider).value;
    if (list == null) return const Text('Bài tập bác sĩ giao');
    final current = list.where((p) => p.isCurrent(DateTime.now())).length;
    return Text('$current bài đang áp dụng · ${list.length} bài tất cả');
  }
}
