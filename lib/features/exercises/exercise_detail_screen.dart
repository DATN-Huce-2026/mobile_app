import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/config/app_config.dart';
import '../../core/providers.dart';
import '../../data/models/exercise.dart';
import '../../shared/widgets.dart';
import '../training/camera_setup_sheet.dart';
import 'video_player_view.dart';

class ExerciseDetailScreen extends ConsumerWidget {
  const ExerciseDetailScreen({super.key, required this.exerciseId});
  final int exerciseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chi tiết bài tập')),
      body: AsyncView<Exercise>(
        value: ref.watch(exerciseDetailProvider(exerciseId)),
        onRetry: () => ref.invalidate(exerciseDetailProvider(exerciseId)),
        data: (ex) => _Body(exercise: ex),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.exercise});
  final Exercise exercise;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ex = exercise;
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final guide = ex.guideUrl;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              if (ex.hasPlayableVideo)
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: VideoPlayerView(url: guide!),
                ),
              const SizedBox(height: 16),
              Text(ex.name, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Chip(
                  avatar: const Icon(Icons.smart_toy_outlined, size: 18),
                  label: Text('Mã AI: ${ex.code}'),
                ),
              ),
              if (ex.description?.isNotEmpty ?? false) ...[
                const SectionTitle('Mô tả'),
                Text(ex.description!),
              ],
              if (guide != null && guide.isNotEmpty && !ex.hasPlayableVideo) ...[
                const SectionTitle('Hướng dẫn'),
                Card(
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
              Text(
                'Mỗi lần tập dài ${AppConfig.minAttemptSeconds.toStringAsFixed(0)}–'
                '${AppConfig.maxAttemptSeconds.toStringAsFixed(0)} giây: đứng yên khoảng 1 giây, '
                'thực hiện động tác rồi trở về tư thế ban đầu. Camera cần thấy rõ từ đầu tới mũi chân.',
                style: t.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.videocam),
                  label: const Text('Tập với camera AI'),
                  onPressed: () async {
                    final ok = await showCameraSetupSheet(context);
                    if (ok == true && context.mounted) context.push('/training/${ex.id}');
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
                'Video ${AppConfig.minAttemptSeconds.toStringAsFixed(0)}–'
                '${AppConfig.maxAttemptSeconds.toStringAsFixed(0)} giây, tối đa ${AppConfig.maxVideoMb} MB, '
                'thấy rõ từ đầu tới mũi chân. Video sẽ được gửi và lưu trên máy chủ để AI chấm.',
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
      maxDuration: Duration(seconds: AppConfig.maxAttemptSeconds.toInt()),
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
