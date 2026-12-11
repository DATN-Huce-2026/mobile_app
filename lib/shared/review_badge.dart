import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../data/models/session.dart';
import 'widgets.dart';

/// Nhãn, màu, icon cho trạng thái bác sĩ đánh giá (null: buổi tập không cần đánh giá).
(String, Color, IconData)? reviewInfo(ReviewStatus? status, ReviewResult? result) {
  if (status == ReviewStatus.pending) {
    return ('Chờ bác sĩ đánh giá', AppColors.warning, Icons.hourglass_top_rounded);
  }
  if (status == ReviewStatus.reviewed && result != null) {
    return result == ReviewResult.passed
        ? ('Bác sĩ: Đạt', AppColors.success, Icons.verified_rounded)
        : ('Bác sĩ: Cần tập lại', AppColors.danger, Icons.replay_rounded);
  }
  return null;
}

/// Pill trạng thái đánh giá của bác sĩ; trống nếu không có.
class ReviewBadge extends StatelessWidget {
  const ReviewBadge({super.key, this.status, this.result, this.compact = true});
  final ReviewStatus? status;
  final ReviewResult? result;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final info = reviewInfo(status, result);
    if (info == null) return const SizedBox.shrink();
    final (label, color, icon) = info;
    return StatusBadge(label: label, color: color, icon: icon, compact: compact);
  }
}
