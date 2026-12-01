import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/session.dart';
import '../../shared/widgets.dart';

/// Một dòng buổi tập trong danh sách (trang chủ, lịch sử).
class SessionTile extends StatelessWidget {
  const SessionTile({
    super.key,
    required this.session,
    required this.exerciseNames,
    this.showDate = true,
  });

  final WorkoutSession session;
  final Map<String, String> exerciseNames; // mã bài -> tên
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final outline = Theme.of(context).colorScheme.outline;
    final score = s.score;
    final color = switch (s.status) {
      SessionStatus.failed => AppColors.danger,
      _ when score != null => scoreColor(score),
      _ => outline,
    };
    final code = s.exerciseCode;
    final name = code == null ? 'Chưa nhận ra bài' : (exerciseNames[code] ?? code);
    final time = DateFormat(showDate ? 'HH:mm dd/MM/yyyy' : 'HH:mm').format(s.createdAt);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: () => context.push('/session/${s.id}'),
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: s.status == SessionStatus.processing
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: color),
                )
              : Text(
                  score?.toStringAsFixed(0) ?? '–',
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
        ),
        title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          '$time · ${s.mode.label} · ${s.correctReps}/${s.validReps} lần đạt · ${s.status.label}',
        ),
        trailing: s.notes != null
            ? const Tooltip(
                message: 'Có nhận xét của bác sĩ',
                child: Icon(Icons.chat_bubble_outline, size: 18),
              )
            : const Icon(Icons.chevron_right),
      ),
    );
  }
}
