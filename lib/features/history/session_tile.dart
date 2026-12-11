import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/session.dart';
import '../../shared/review_badge.dart';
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
    final scheme = Theme.of(context).colorScheme;
    final score = s.score;
    final color = switch (s.status) {
      SessionStatus.failed => AppColors.danger,
      SessionStatus.processing => AppColors.warning,
      _ when score != null => scoreColor(score),
      _ => scheme.outline,
    };
    final code = s.exerciseCode;
    final name = code == null ? 'Chưa nhận ra bài' : (exerciseNames[code] ?? code);
    final time = DateFormat(showDate ? 'HH:mm dd/MM/yyyy' : 'HH:mm').format(s.createdAt);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/session/${s.id}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: color.withValues(alpha: 0.25)),
                ),
                alignment: Alignment.center,
                child: s.status == SessionStatus.processing
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.2, color: color),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            score?.toStringAsFixed(0) ?? '–',
                            style: TextStyle(
                              color: color,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                              height: 1.05,
                            ),
                          ),
                          if (score != null)
                            Text(
                              'điểm',
                              style: TextStyle(
                                color: color.withValues(alpha: 0.85),
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                          ),
                        ),
                        if (s.notes != null)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Tooltip(
                              message: 'Có nhận xét của bác sĩ',
                              child: Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 16,
                                color: scheme.primary,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '$time · ${s.mode.label} · ${s.correctReps}/${s.validReps} đạt',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                        if (s.status != SessionStatus.completed)
                          StatusBadge(label: s.status.label, color: color, compact: true),
                        if (reviewInfo(s.reviewStatus, s.reviewResult) != null)
                          ReviewBadge(status: s.reviewStatus, result: s.reviewResult),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
