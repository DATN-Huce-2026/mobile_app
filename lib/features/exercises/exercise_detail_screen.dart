import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/config/app_config.dart';
import '../../core/providers.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/care.dart';
import '../../data/models/exercise.dart';
import '../../shared/widgets.dart';
import '../training/camera_setup_sheet.dart';
import 'video_player_view.dart';

class ExerciseDetailScreen extends ConsumerWidget {
  const ExerciseDetailScreen({super.key, required this.exerciseId, this.prescriptionId});
  final int exerciseId;
  final int? prescriptionId; // mở từ kế hoạch hôm nay

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: Text(prescriptionId != null ? 'Bài tập được giao' : 'Chi tiết bài tập'),
      ),
      body: AsyncView<Exercise>(
        value: ref.watch(exerciseDetailProvider(exerciseId)),
        onRetry: () => ref.invalidate(exerciseDetailProvider(exerciseId)),
        data: (ex) => _Body(exercise: ex, prescriptionId: prescriptionId),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.exercise, this.prescriptionId});
  final Exercise exercise;
  final int? prescriptionId;

  /// Đường dẫn màn tập, giữ id phác đồ để buổi tập được tính vào kế hoạch.
  String get _trainingPath =>
      '/training/${exercise.id}${prescriptionId != null ? '?rx=$prescriptionId' : ''}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ex = exercise;
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final api = ref.read(apiProvider);
    final guide = ex.guideUrl;
    // Video admin upload ưu tiên hơn link ngoài
    final guideVideo = ex.guideVideoUrl != null
        ? api.resolveUrl(ex.guideVideoUrl!)
        : (ex.hasPlayableGuideUrl ? guide : null);

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            children: [
              if (guideVideo != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: VideoPlayerView(url: guideVideo),
                )
              else if (ex.guideImageUrl != null)
                _GuideImage(url: api.resolveUrl(ex.guideImageUrl!)),
              const SizedBox(height: 16),
              Text(ex.name, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  StatusBadge(
                    label: 'Mã AI: ${ex.code}',
                    color: scheme.primary,
                    icon: Icons.smart_toy_outlined,
                  ),
                  if (prescriptionId != null)
                    StatusBadge(
                      label: 'Bác sĩ giao',
                      color: scheme.secondary,
                      icon: Icons.assignment_turned_in_outlined,
                    ),
                ],
              ),
              if (prescriptionId != null) _PrescriptionCard(prescriptionId: prescriptionId!),
              if (ex.description?.isNotEmpty ?? false) ...[
                const SectionTitle('Mô tả'),
                Text(ex.description!, style: t.bodyMedium?.copyWith(height: 1.45)),
              ],
              if (guideVideo != null && ex.guideImageUrl != null) ...[
                const SectionTitle('Ảnh hướng dẫn'),
                _GuideImage(url: api.resolveUrl(ex.guideImageUrl!)),
              ],
              if (ex.commonErrors.isNotEmpty) ...[
                const SectionTitle('Lỗi hay gặp cần tránh'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Column(
                      children: [
                        for (final (i, e) in ex.commonErrors.entries.indexed) ...[
                          if (i > 0) const Divider(height: 1),
                          InfoRow(label: errorTypeLabel(e.key), value: e.value),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
              if (guide != null && guide != guideVideo) ...[
                const SectionTitle('Hướng dẫn'),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: const Icon(Icons.link),
                    title: Text(guide, maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: const Text('Nhấn để sao chép đường dẫn'),
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: guide));
                      showSnack(context, 'Đã sao chép đường dẫn hướng dẫn');
                    },
                  ),
                ),
              ],
              const SectionTitle('Cách AI chấm điểm'),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded, size: 20, color: scheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Mỗi lần tập dài ${AppConfig.minAttemptSeconds.toStringAsFixed(0)}–'
                        '${AppConfig.maxAttemptSeconds.toStringAsFixed(0)} giây: đứng yên khoảng 1 giây, '
                        'thực hiện động tác rồi trở về tư thế ban đầu. Camera cần thấy rõ từ đầu tới mũi chân.',
                        style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            border: Border(top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.45))),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilledButton.icon(
                    icon: const Icon(Icons.videocam_rounded),
                    label: const Text('Tập với camera AI'),
                    onPressed: () async {
                      final ok = await showCameraSetupSheet(context);
                      if (ok == true && context.mounted) context.push(_trainingPath);
                    },
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.video_file_outlined),
                    label: const Text('Quay video gửi chấm'),
                    onPressed: () => _recordAndUpload(context, ref),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Luồng B: quay / chọn video một lần tập → upload → màn kết quả tự chờ chấm.
  Future<void> _recordAndUpload(BuildContext context, WidgetRef ref) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Một video có thể gồm nhiều lần tập (tối đa ${AppConfig.maxVideoSeconds ~/ 60} phút, '
                '${AppConfig.maxVideoMb} MB). Đứng yên ở tư thế ban đầu khoảng 1 giây trước lần đầu, '
                'sau mỗi lần tập trở về tư thế đó và giữ 1 giây rồi mới làm lần tiếp. '
                'Luôn thấy rõ từ đầu tới mũi chân. Video được lưu trên máy chủ để AI chấm.',
                style: Theme.of(c).textTheme.bodyMedium,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined),
              title: const Text('Quay video mới'),
              onTap: () => Navigator.pop(c, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.video_library_outlined),
              title: const Text('Chọn video có sẵn'),
              onTap: () => Navigator.pop(c, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null || !context.mounted) return;

    if (source == ImageSource.camera && !(await Permission.camera.request()).isGranted) {
      if (context.mounted) showSnack(context, 'Cần cấp quyền camera để quay video');
      return;
    }
    final file = await ImagePicker().pickVideo(
      source: source,
      preferredCameraDevice: CameraDevice.front,
      maxDuration: const Duration(seconds: AppConfig.maxVideoSeconds),
    );
    if (file == null || !context.mounted) return;

    // Chặn sớm file quá lớn để khỏi tốn dung lượng mạng
    final sizeMb = await File(file.path).length() / (1024 * 1024);
    if (sizeMb > AppConfig.maxVideoMb) {
      if (context.mounted) {
        showSnack(
          context,
          'Video ${sizeMb.toStringAsFixed(0)} MB, vượt quá ${AppConfig.maxVideoMb} MB',
        );
      }
      return;
    }
    if (!context.mounted) return;

    final progress = ValueNotifier<double>(0);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('Đang gửi video'),
          content: ValueListenableBuilder<double>(
            valueListenable: progress,
            builder: (_, v, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LinearProgressIndicator(value: v > 0 ? v : null),
                const SizedBox(height: 8),
                Text('${(v * 100).toStringAsFixed(0)}%'),
              ],
            ),
          ),
        ),
      ),
    );
    try {
      final session = await ref
          .read(apiProvider)
          .uploadVideo(
            file.path,
            exerciseCode: exercise.code,
            prescriptionId: prescriptionId,
            onProgress: (v) => progress.value = v,
          );
      invalidateSessions(ref);
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // đóng hộp thoại tiến độ
      context.push('/session/${session.id}', extra: session);
    } catch (e) {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      showSnack(context, 'Không gửi được video: $e');
    } finally {
      progress.dispose();
    }
  }
}

/// Ảnh hướng dẫn do admin upload (xem không cần đăng nhập).
class _GuideImage extends StatelessWidget {
  const _GuideImage({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Image.network(
        url,
        fit: BoxFit.cover,
        loadingBuilder: (_, child, p) => p == null
            ? child
            : const AspectRatio(
                aspectRatio: 16 / 9,
                child: Center(child: CircularProgressIndicator()),
              ),
        errorBuilder: (_, _, _) => const AspectRatio(
          aspectRatio: 16 / 9,
          child: Center(child: Text('Không tải được ảnh hướng dẫn')),
        ),
      ),
    );
  }
}

/// Chỉ tiêu bác sĩ giao cho bài này kèm tiến độ hôm nay.
class _PrescriptionCard extends ConsumerWidget {
  const _PrescriptionCard({required this.prescriptionId});
  final int prescriptionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rxAsync = ref.watch(prescriptionProvider(prescriptionId));
    final planAsync = ref.watch(todayPlanProvider);
    final plan = planAsync.value?.where((i) => i.prescription.id == prescriptionId).firstOrNull;
    final p = plan?.prescription ?? rxAsync.value;
    final scheme = Theme.of(context).colorScheme;
    if (p == null) {
      // Giữ chỗ trong lúc tải để nội dung bên dưới không bị đẩy xuống đột ngột
      final loading = rxAsync.isLoading || planAsync.isLoading;
      return Card(
        color: scheme.secondaryContainer.withValues(alpha: 0.7),
        margin: const EdgeInsets.only(top: 14),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: loading
              ? const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
              : Row(
                  children: [
                    Expanded(
                      child: Text(
                        rxAsync.hasError
                            ? 'Không tải được chỉ tiêu: ${rxAsync.error}'
                            : 'Không tìm thấy bài được giao này.',
                        style: TextStyle(color: scheme.onSecondaryContainer),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        ref.invalidate(prescriptionsProvider);
                        ref.invalidate(todayPlanProvider);
                      },
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.secondary.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Chỉ tiêu bác sĩ giao',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
              ),
              if (plan != null)
                StatusBadge(
                  label: '${plan.validReps}/${plan.targetTotalReps} lần',
                  color: scheme.primary,
                  compact: true,
                ),
            ],
          ),
          if (plan != null) ...[
            const SizedBox(height: 10),
            AnimatedProgressBar(value: plan.progress, height: 8),
          ],
          const SizedBox(height: 10),
          InfoRow(
            label: 'Khối lượng',
            value:
                p.volumeLabel +
                (p.restSeconds > 0 && !p.inCourse
                    ? ', nghỉ ${p.restSeconds} giây giữa các hiệp'
                    : ''),
          ),
          InfoRow(
            label: 'Điểm đạt',
            value: p.passScore != null
                ? 'Từ ${p.passScore!.toStringAsFixed(0)} điểm trở lên'
                : 'Theo ngưỡng mặc định của hệ thống',
          ),
          InfoRow(
            label: 'Lịch tập',
            value: p.inCourse
                ? 'Ngày ${p.dayIndex} của khoá · ${fmtDate(p.startDate)}'
                : '${weekdaysLabel(p.weekdays)} · ${fmtDate(p.startDate)} – ${fmtDate(p.endDate)}',
          ),
          if (p.notes != null) InfoRow(label: 'Bác sĩ dặn', value: p.notes!),
          const SizedBox(height: 4),
          Text(
            'Chỉ lần tập AI chấm được mới được tính vào chỉ tiêu.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: scheme.onSecondaryContainer.withValues(alpha: 0.8)),
          ),
        ],
      ),
    );
  }
}
