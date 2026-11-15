import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/patient.dart';
import '../../data/models/paging.dart';
import '../../shared/widgets.dart';
import 'user_avatar.dart';

/// Thông tin tổng quan: cá nhân, điều trị, sức khỏe và thống kê tập luyện.
class ProfileOverviewScreen extends ConsumerWidget {
  const ProfileOverviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final patient = ref.watch(authProvider).value;
    final health = ref.watch(healthProfileProvider).value;
    final plan = ref.watch(planProvider).value;
    // Thống kê toàn bộ lịch sử do server tính, không tải từng buổi
    final summary = ref.watch(progressSummaryProvider(const SessionQuery())).value;
    final t = Theme.of(context).textTheme;

    if (patient == null) return const Scaffold(body: SizedBox.shrink());

    return Scaffold(
      appBar: AppBar(title: const Text('Thông tin tổng quan')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(healthProfileProvider);
          ref.invalidate(planProvider);
          ref.invalidate(progressSummaryProvider);
          await ref.read(progressSummaryProvider(const SessionQuery()).future);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            // Ảnh đại diện + tên
            Center(
              child: UserAvatar(
                patient: patient,
                radius: 52,
                onTap: () => showChangeAvatarSheet(context, ref),
              ),
            ),
            const SizedBox(height: 12),
            Text(patient.fullName,
                textAlign: TextAlign.center,
                style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            Text('Mã bệnh nhân: ${patient.id.toUpperCase()}',
                textAlign: TextAlign.center, style: t.bodySmall),
            Center(
              child: TextButton.icon(
                onPressed: () => showChangeAvatarSheet(context, ref),
                icon: const Icon(Icons.edit, size: 18),
                label: const Text('Đổi ảnh đại diện'),
              ),
            ),

            const SectionTitle('Tập luyện'),
            if (summary == null)
              const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
            else
              _StatsGrid(summary: summary),

            const SectionTitle('Thông tin cá nhân'),
            _InfoCard(rows: [
              _Row(Icons.phone_outlined, 'Số điện thoại', patient.phone),
              _Row(Icons.cake_outlined, 'Ngày sinh',
                  patient.dateOfBirth == null
                      ? '—'
                      : '${fmtDate(patient.dateOfBirth!)} (${patient.age} tuổi)'),
              _Row(Icons.wc, 'Giới tính', patient.gender ?? '—'),
            ]),

            const SectionTitle('Điều trị'),
            _InfoCard(rows: [
              _Row(Icons.person_outline, 'Bác sĩ phụ trách', patient.doctorName ?? '—'),
              _Row(Icons.medical_information_outlined, 'Chẩn đoán', patient.diagnosis ?? '—'),
              if (plan != null) ...[
                _Row(Icons.flag_outlined, 'Giai đoạn', plan.phase),
                _Row(Icons.date_range, 'Thời gian lộ trình',
                    '${fmtDate(plan.startDate)} – ${fmtDate(plan.endDate)}'),
                _Row(Icons.fitness_center, 'Số bài tập', '${plan.items.length} bài'),
              ],
            ]),

            SectionTitle('Sức khỏe',
                trailing: TextButton(
                  onPressed: () => context.push('/health-profile'),
                  child: const Text('Cập nhật'),
                )),
            if (health == null)
              const Center(child: CircularProgressIndicator())
            else
              _HealthCard(health: health),
          ],
        ),
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.summary});
  final ProgressSummary summary;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 1.7,
      children: [
        StatTile(label: 'Buổi đã tập', value: '${s.totalSessions}', icon: Icons.event_available),
        StatTile(
            label: 'Điểm trung bình',
            value: s.avgScore.toStringAsFixed(0),
            icon: Icons.star_outline,
            color: scoreColor(s.avgScore)),
        StatTile(
            label: 'Chuỗi ngày tập',
            value: '${s.streakDays} ngày',
            icon: Icons.local_fire_department_outlined,
            color: AppColors.warning),
        StatTile(label: 'Tổng rep đạt', value: '${s.totalReps}', icon: Icons.fitness_center),
        if (s.painStops > 0)
          StatTile(
              label: 'Lần dừng do đau',
              value: '${s.painStops}',
              icon: Icons.pan_tool_outlined,
              color: AppColors.danger),
        if (s.lastSessionAt != null)
          StatTile(
              label: 'Buổi gần nhất',
              value: fmtShortDate(s.lastSessionAt!),
              icon: Icons.history),
      ],
    );
  }
}

class _HealthCard extends StatelessWidget {
  const _HealthCard({required this.health});
  final HealthProfile health;

  @override
  Widget build(BuildContext context) {
    final h = health.heightCm, w = health.weightKg;
    final bmi = (h != null && w != null && h > 0) ? w / ((h / 100) * (h / 100)) : null;
    String bmiLabel(double v) => v < 18.5
        ? 'Thiếu cân'
        : v < 23
            ? 'Bình thường'
            : v < 25
                ? 'Thừa cân'
                : 'Béo phì'; // ngưỡng BMI cho người châu Á (WHO)
    String or(String s) => s.trim().isEmpty ? '—' : s;

    return _InfoCard(rows: [
      _Row(Icons.height, 'Chiều cao', h == null ? '—' : '${h.toStringAsFixed(0)} cm'),
      _Row(Icons.monitor_weight_outlined, 'Cân nặng', w == null ? '—' : '${w.toStringAsFixed(0)} kg'),
      _Row(Icons.speed, 'BMI',
          bmi == null ? '—' : '${bmi.toStringAsFixed(1)} · ${bmiLabel(bmi)}'),
      _Row(Icons.sentiment_dissatisfied_outlined, 'Mức đau',
          '${health.painLevel}/10${health.painAreas.isEmpty ? '' : ' · ${health.painAreas.join(', ')}'}'),
      _Row(Icons.healing_outlined, 'Tình trạng hiện tại', or(health.conditions)),
      _Row(Icons.history, 'Tiền sử chấn thương', or(health.injuryHistory)),
      _Row(Icons.local_hospital_outlined, 'Phẫu thuật', or(health.surgeries)),
      _Row(Icons.medication_outlined, 'Thuốc đang dùng', or(health.medications)),
      if (health.updatedAt != null)
        _Row(Icons.update, 'Cập nhật lần cuối', fmtDateTime(health.updatedAt!)),
    ]);
  }
}

class _Row {
  const _Row(this.icon, this.label, this.value);
  final IconData icon;
  final String label;
  final String value;
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.rows});
  final List<_Row> rows;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(children: [
          for (final (i, r) in rows.indexed) ...[
            if (i > 0) const Divider(height: 1, indent: 56),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(r.icon, size: 22, color: muted),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.label, style: TextStyle(fontSize: 12, color: muted)),
                    const SizedBox(height: 2),
                    Text(r.value, style: const TextStyle(fontSize: 15)),
                  ]),
                ),
              ]),
            ),
          ],
        ]),
      ),
    );
  }
}
