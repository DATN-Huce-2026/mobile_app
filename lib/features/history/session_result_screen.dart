import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/care.dart';
import '../../data/models/session.dart';
import '../../shared/mascot.dart';
import '../../shared/review_badge.dart';
import '../../shared/widgets.dart';
import '../exercises/video_player_view.dart';

/// Kết quả một buổi tập (GET /api/sessions/{id}). Buổi tập video đang chấm thì
/// tự hỏi lại server mỗi 2 giây cho tới khi xong.
class SessionResultScreen extends ConsumerStatefulWidget {
  const SessionResultScreen({super.key, required this.sessionId, this.initial});
  final int sessionId;
  final WorkoutSession? initial;

  @override
  ConsumerState<SessionResultScreen> createState() => _SessionResultScreenState();
}

class _SessionResultScreenState extends ConsumerState<SessionResultScreen> {
  Timer? _poll;
  DateTime? _pollStarted;
  static const _pollEvery = Duration(seconds: 2);
  static const _pollTimeout = Duration(seconds: 90);

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  void _schedulePoll(WorkoutSession s) {
    if (s.isFinal || _poll != null) return;
    _pollStarted ??= DateTime.now();
    if (DateTime.now().difference(_pollStarted!) > _pollTimeout) return;
    _poll = Timer(_pollEvery, () {
      _poll = null;
      if (!mounted) return;
      ref.invalidate(sessionDetailProvider(widget.sessionId));
    });
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(sessionDetailProvider(widget.sessionId));
    // Hiện ngay dữ liệu vừa có (từ màn tập / upload) trong lúc tải bản đầy đủ
    final session = detail.value ?? widget.initial;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kết quả buổi tập'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
        ),
      ),
      body: session == null
          ? AsyncView<WorkoutSession>(
              value: detail,
              onRetry: () => ref.invalidate(sessionDetailProvider(widget.sessionId)),
              data: (s) => const SizedBox.shrink(),
            )
          : Builder(
              builder: (context) {
                if (detail.hasValue) _schedulePoll(session);
                final timedOut =
                    !session.isFinal &&
                    _pollStarted != null &&
                    DateTime.now().difference(_pollStarted!) > _pollTimeout;
                return RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(sessionDetailProvider(widget.sessionId));
                    await ref.read(sessionDetailProvider(widget.sessionId).future);
                  },
                  child: _Body(s: session, timedOut: timedOut),
                );
              },
            ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.s, required this.timedOut});
  final WorkoutSession s;
  final bool timedOut;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final score = s.score;
    final color = score != null ? scoreColor(score) : scheme.outline;
    final code = s.exerciseCode;
    final name = code == null
        ? 'Chưa nhận ra bài'
        : (ref.watch(exerciseNamesProvider)[code] ?? code);
    // Mô tả lỗi hay gặp của bài (Error1..3) để bù khi AI không trả mô tả
    final commonErrors =
        ref
            .watch(exercisesProvider)
            .value
            ?.where((e) => e.code == code)
            .firstOrNull
            ?.commonErrors ??
        const <String, String>{};

    // Lỗi gặp nhiều nhất theo mô tả lỗi của AI
    final errors = <String, int>{};
    for (final a in s.attempts) {
      if (a.passed == false && !a.wrongExercise && !a.skipped) {
        final key = a.description ?? commonErrors[a.errorType] ?? a.message ?? 'Sai động tác';
        errors[key] = (errors[key] ?? 0) + 1;
      }
    }
    final errorList = errors.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    final statusColor = switch (s.status) {
      SessionStatus.completed => AppColors.success,
      SessionStatus.failed => AppColors.danger,
      SessionStatus.processing => AppColors.warning,
      SessionStatus.inProgress => scheme.primary,
    };
    final statusIcon = switch (s.status) {
      SessionStatus.completed => Icons.check_circle_rounded,
      SessionStatus.failed => Icons.error_rounded,
      SessionStatus.processing => Icons.hourglass_top_rounded,
      SessionStatus.inProgress => Icons.pending_rounded,
    };

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              children: [
                Text(
                  name,
                  textAlign: TextAlign.center,
                  style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  '${fmtDateTime(s.createdAt)} · ${s.mode.label}',
                  style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
                if (s.prescriptionId != null) ...[
                  const SizedBox(height: 10),
                  StatusBadge(
                    label: s.passScore != null
                        ? 'Bài bác sĩ giao · đạt từ ${s.passScore!.toStringAsFixed(0)} điểm'
                        : 'Bài bác sĩ giao',
                    color: scheme.primary,
                    icon: Icons.assignment_turned_in_outlined,
                  ),
                ],
                const SizedBox(height: 20),
                if (s.status == SessionStatus.processing)
                  Column(
                    children: [
                      const SizedBox(
                        width: 68,
                        height: 68,
                        child: CircularProgressIndicator(strokeWidth: 6),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        timedOut
                            ? 'Máy chủ chấm lâu hơn dự kiến. Kéo xuống để tải lại.'
                            : 'AI đang chấm video...',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  )
                else
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: (score ?? 0) / 100),
                    duration: const Duration(milliseconds: 650),
                    curve: Curves.easeOutCubic,
                    builder: (context, animVal, _) => SizedBox(
                      width: 144,
                      height: 144,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CircularProgressIndicator(
                            value: animVal,
                            strokeWidth: 13,
                            strokeCap: StrokeCap.round,
                            color: color,
                            backgroundColor: color.withValues(alpha: 0.14),
                          ),
                          Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  score != null ? (animVal * 100).round().toString() : '–',
                                  style: t.displaySmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: color,
                                  ),
                                ),
                                Text(
                                  score != null ? gradeOf(score) : 'Chưa có điểm',
                                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                StatusBadge(label: s.status.label, color: statusColor, icon: statusIcon),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _MascotVerdict(s: s, topError: errorList.firstOrNull?.key),
        if (s.status == SessionStatus.failed && s.errorMessage != null) ...[
          const SizedBox(height: 12),
          Card(
            color: scheme.errorContainer,
            child: ListTile(
              leading: Icon(Icons.error_outline, color: scheme.error),
              title: const Text('Không chấm được', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(s.errorMessage!),
            ),
          ),
        ],
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.55,
          children: [
            StatTile(label: 'Lần tập đã gửi', value: '${s.totalReps}', icon: Icons.fitness_center),
            StatTile(
              label: 'AI chấm được',
              value: '${s.validReps}',
              icon: Icons.smart_toy_outlined,
            ),
            StatTile(
              label: 'Lần đạt',
              value: '${s.correctReps}',
              icon: Icons.verified_outlined,
              color: AppColors.success,
            ),
            StatTile(
              label: 'Thời lượng tập',
              value: fmtDuration(s.durationSeconds.round()),
              icon: Icons.timer_outlined,
            ),
          ],
        ),
        if (reviewInfo(s.reviewStatus, s.reviewResult) case (final label, final c, final icon)) ...[
          const SizedBox(height: 10),
          _InfoBanner(
            color: c,
            icon: icon,
            title: label,
            text: s.reviewStatus == ReviewStatus.pending
                ? 'Video đã gửi cho bác sĩ. Điểm AI ở trên chỉ để tham khảo, kết luận cuối là của bác sĩ.'
                : 'Kết luận của bác sĩ${s.reviewedAt != null ? ' lúc ${fmtDateTime(s.reviewedAt!)}' : ''}'
                      '. Đây là kết quả cuối, có thể khác điểm AI.',
          ),
        ],
        if (s.wrongExerciseReps > 0) ...[
          const SizedBox(height: 10),
          _InfoBanner(
            color: _wrongColor,
            icon: Icons.swap_horiz_rounded,
            title: 'Số lần nhầm động tác: ${s.wrongExerciseReps}',
            text: 'Các lần này không được tính điểm. Xem lại hướng dẫn để tập đúng bài được giao.',
          ),
        ],
        if (s.needsAttention) ...[
          const SizedBox(height: 10),
          const _InfoBanner(
            color: AppColors.danger,
            icon: Icons.medical_services_outlined,
            title: 'Buổi tập cần bác sĩ xem lại',
            text: 'Có nhiều lỗi nặng hoặc điểm thấp. Bạn nên liên hệ bác sĩ trước khi tập tiếp.',
          ),
        ],
        if (s.hasVideo) ...[const SectionTitle('Video đã gửi'), _SessionVideoCard(sessionId: s.id)],
        if (s.notes != null) ...[
          const SectionTitle('Nhận xét của bác sĩ'),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: scheme.primary.withValues(alpha: 0.2)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.medical_services_outlined, color: scheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    s.notes!,
                    style: TextStyle(
                      color: scheme.onPrimaryContainer,
                      height: 1.4,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (errorList.isNotEmpty) ...[
          const SectionTitle('Lỗi sai thường gặp'),
          Card(
            child: Column(
              children: [
                for (final (i, e) in errorList.indexed) ...[
                  if (i > 0) const Divider(height: 1, indent: 56),
                  ListTile(
                    leading: const Icon(Icons.warning_amber_rounded, color: AppColors.danger),
                    title: Text(e.key),
                    trailing: StatusBadge(
                      label: '${e.value} lần',
                      color: AppColors.danger,
                      compact: true,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (s.attempts.isNotEmpty) ...[
          const SectionTitle('AI chấm từng lần tập'),
          Card(
            child: Column(
              children: [
                for (final (i, a) in s.attempts.indexed) ...[
                  if (i > 0) const Divider(height: 1, indent: 64),
                  _AttemptTile(a: a, commonErrors: commonErrors, exerciseId: s.exerciseId),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () => context.go('/home'),
          icon: const Icon(Icons.home_outlined),
          label: const Text('Về trang chủ'),
        ),
      ],
    );
  }
}

/// Bin nhận xét kết quả buổi tập.
class _MascotVerdict extends StatelessWidget {
  const _MascotVerdict({required this.s, this.topError});
  final WorkoutSession s;
  final String? topError;

  (MascotMood, String) _say() {
    final score = s.score;
    if (s.status == SessionStatus.processing) {
      return (MascotMood.waiting, 'Bin đang chờ AI chấm video cùng bạn...');
    }
    if (s.status == SessionStatus.failed) {
      return (MascotMood.sad, 'Lần này chưa chấm được. Mình quay lại rõ hơn rồi thử lại nhé!');
    }
    if (score == null && s.wrongExerciseReps > 0) {
      return (MascotMood.sad, 'Hình như bạn tập nhầm bài rồi. Xem lại hướng dẫn rồi thử lại nhé!');
    }
    if (score == null) {
      return (
        MascotMood.waiting,
        'AI chưa chấm được lần tập nào. Lần sau đứng trọn trong khung hình nhé!',
      );
    }
    final hint = topError == null ? '' : ' Lưu ý: $topError.';
    if (score >= 80) {
      return (MascotMood.happy, 'Xuất sắc! ${score.round()} điểm, Bin tự hào về bạn lắm!');
    }
    if (score >= (s.passScore ?? 50)) {
      return (MascotMood.cheering, 'Đạt rồi! Tập đều thêm chút nữa là lên điểm Tốt.$hint');
    }
    return (MascotMood.cheering, 'Gần được rồi, đừng nản nhé!$hint');
  }

  @override
  Widget build(BuildContext context) {
    final (mood, text) = _say();
    return MascotSays(mood: mood, text: text);
  }
}

/// Kết quả AI cho một lần tập, xét theo thứ tự: chưa tính (vàng) → đúng (xanh) →
/// sai bài (cam) → chưa đạt (đỏ).
class _AttemptTile extends StatelessWidget {
  const _AttemptTile({required this.a, this.commonErrors = const {}, this.exerciseId});
  final AttemptAssessment a;
  final Map<String, String> commonErrors;
  final int? exerciseId; // bài được giao, để mở video hướng dẫn khi tập sai bài

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final uncounted = a.skipped || a.passed == null;
    final (color, icon, label) = uncounted
        ? (AppColors.warning, Icons.help_outline_rounded, 'Chưa tính')
        : a.passed == true
        ? (AppColors.success, Icons.check_circle_rounded, 'Đúng')
        : a.wrongExercise
        ? (_wrongColor, Icons.swap_horiz_rounded, 'Sai bài')
        : (AppColors.danger, Icons.cancel_rounded, 'Chưa đạt');

    final lines = <String>[
      if (uncounted) a.skippedReason ?? a.warnings.firstOrNull ?? 'Mời bạn tập lại lần này',
      if (a.passed == true) ?a.gentleReminder,
      if (a.wrongExercise) a.description ?? a.message ?? 'Bạn đang tập sai bài được giao',
      if (!uncounted && a.passed == false && !a.wrongExercise) ...[
        a.description ?? commonErrors[a.errorType] ?? a.message ?? 'Sai động tác',
        if (a.bodyPart != null || a.severity != null)
          [
            if (a.bodyPart != null) bodyPartLabel(a.bodyPart!),
            if (a.severity != null) severityLabel(a.severity!),
          ].join(' · '),
      ],
    ];
    // Sai bài luôn 0 điểm, chưa tính thì không có điểm
    final showScore = a.score != null && !uncounted && !a.wrongExercise;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.14),
            child: Icon(icon, color: color),
          ),
          title: Text(
            'Lần ${a.index}: $label',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: lines.isEmpty ? null : Text(lines.join('\n')),
          isThreeLine: lines.length > 1,
          trailing: !showScore
              ? null
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      a.score!.toStringAsFixed(0),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: scoreColor(a.score!),
                      ),
                    ),
                    if (a.grade != null)
                      Text(a.grade!, style: TextStyle(fontSize: 11, color: muted)),
                  ],
                ),
        ),
        if (a.wrongExercise && exerciseId != null)
          Padding(
            padding: const EdgeInsets.only(left: 72, bottom: 10),
            child: TextButton(
              onPressed: () => context.push('/exercise/$exerciseId'),
              child: const Text('Xem hướng dẫn bài được giao'),
            ),
          ),
      ],
    );
  }
}

/// Thẻ thông báo có viền màu.
class _InfoBanner extends StatelessWidget {
  const _InfoBanner({
    required this.color,
    required this.icon,
    required this.title,
    required this.text,
  });
  final Color color;
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: color.withValues(alpha: 0.35)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(fontWeight: FontWeight.w700, color: color),
              ),
              const SizedBox(height: 2),
              Text(text, style: const TextStyle(height: 1.35)),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Màu cam cho lần tập sai bài.
const _wrongColor = Color(0xFFF97316);

/// Xem lại video đã upload (GET /api/sessions/{id}/video-url). Chỉ lấy link khi bấm
/// xem vì link MinIO hết hạn sau vài phút.
class _SessionVideoCard extends ConsumerStatefulWidget {
  const _SessionVideoCard({required this.sessionId});
  final int sessionId;

  @override
  ConsumerState<_SessionVideoCard> createState() => _SessionVideoCardState();
}

class _SessionVideoCardState extends ConsumerState<_SessionVideoCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (!_open) {
      return Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.play_circle_outline_rounded, color: scheme.primary),
          ),
          title: const Text('Xem lại video', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('Video bạn đã gửi cho AI chấm'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => setState(() => _open = true),
        ),
      );
    }
    final provider = sessionVideoProvider(widget.sessionId);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ref
          .watch(provider)
          .when(
            loading: () =>
                const SizedBox(height: 200, child: Center(child: CircularProgressIndicator())),
            error: (e, _) => ErrorView(message: '$e', onRetry: () => ref.invalidate(provider)),
            data: (v) => VideoPlayerView(url: v.url, headers: v.headers, loop: false),
          ),
    );
  }
}
