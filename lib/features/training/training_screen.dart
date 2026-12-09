import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/exercise.dart';
import '../../data/models/session.dart';
import '../../shared/widgets.dart';
import 'engine/training_session.dart';
import 'pose/pose_detector_service.dart';
import 'pose/pose_painter.dart';

class TrainingScreen extends ConsumerWidget {
  const TrainingScreen({super.key, required this.exerciseId, this.prescriptionId});
  final int exerciseId;
  final int? prescriptionId; // tập theo phác đồ: buổi tập được tính vào kế hoạch ngày

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(exerciseDetailProvider(exerciseId))
        .when(
          loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
          error: (e, _) => Scaffold(
            appBar: AppBar(),
            body: ErrorView(message: '$e'),
          ),
          data: (ex) => _TrainingView(exercise: ex, prescriptionId: prescriptionId),
        );
  }
}

class _TrainingView extends ConsumerStatefulWidget {
  const _TrainingView({required this.exercise, this.prescriptionId});
  final Exercise exercise;
  final int? prescriptionId;

  @override
  ConsumerState<_TrainingView> createState() => _TrainingViewState();
}

class _TrainingViewState extends ConsumerState<_TrainingView> with WidgetsBindingObserver {
  final _pose = PoseDetectorService();
  late final TrainingSession _session;
  CameraController? _camera;
  CameraDescription? _cameraDesc;
  String? _error;
  bool _busy = false;
  bool _submitting = false;

  /// Buổi tập trên server, chỉ mở khi bắt đầu tập thật (thoát lúc cân chỉnh
  /// thì không tạo buổi tập rỗng).
  Future<int>? _serverSession;

  Future<int> _ensureServerSession() => _serverSession ??= ref
      .read(apiProvider)
      .startSession(widget.exercise.code, prescriptionId: widget.prescriptionId)
      .then((s) => s.id);

  /// Mở buổi tập ngay khi bắt đầu tập; backend từ chối (sai bài, phác đồ không có lịch
  /// hôm nay...) thì báo lý do và thoát, không để người tập tập vô ích.
  Future<void> _openServerSession() async {
    try {
      await _ensureServerSession();
    } catch (e) {
      if (!mounted || _submitting) return;
      _submitting = true;
      await _stopCamera();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Không mở được buổi tập'),
          content: Text('$e'),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Đóng'))],
        ),
      );
      if (mounted) context.pop();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session = TrainingSession(widget.exercise, onAttempt: _sendAttempt)
      ..addListener(_onSessionChanged);
    WakelockPlus.enable();
    _init();
  }

  /// Gửi một lần tập cho AI chấm, không chặn việc tập tiếp.
  Future<void> _sendAttempt(int index, AttemptPayload payload) async {
    try {
      final id = await _ensureServerSession();
      final result = await ref.read(apiProvider).submitAttempt(id, payload);
      if (mounted) _session.applyAiResult(index, result);
    } catch (e) {
      if (mounted) _session.applyAiError(index, '$e');
    }
  }

  Future<void> _init() async {
    final status = await Permission.camera.request();
    if (!status.isGranted) {
      setState(() => _error = 'Cần quyền truy cập camera để AI theo dõi động tác.');
      return;
    }
    try {
      final cams = await availableCameras();
      _cameraDesc = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cams.first,
      );
      await _startCamera();
    } catch (e) {
      setState(() => _error = 'Không mở được camera: $e');
    }
  }

  Future<void> _startCamera() async {
    final c = CameraController(
      _cameraDesc!,
      ResolutionPreset.medium, // 480p: đủ cho nhận diện tư thế, giảm nóng máy
      enableAudio: false,
      imageFormatGroup: defaultTargetPlatform == TargetPlatform.android
          ? ImageFormatGroup.nv21
          : ImageFormatGroup.bgra8888,
    );
    await c.initialize();
    if (!mounted) return c.dispose();
    _camera = c;
    await c.startImageStream(_onImage);
    setState(() {});
  }

  Future<void> _stopCamera() async {
    final c = _camera;
    _camera = null;
    if (c == null) return;
    if (c.value.isStreamingImages) await c.stopImageStream();
    await c.dispose();
  }

  void _onImage(CameraImage image) async {
    if (_busy || _camera == null) return; // bỏ frame khi đang xử lý
    _busy = true;
    try {
      final frame = await _pose.process(image, _cameraDesc!, _camera!.value.deviceOrientation);
      if (frame != null && mounted) _session.onFrame(frame.landmarks, frame.uprightSize);
    } catch (_) {
      // bỏ qua frame lỗi
    } finally {
      _busy = false;
    }
  }

  void _onSessionChanged() {
    if (_session.phase == TrainingPhase.exercising) {
      _openServerSession(); // mở sẵn để lần tập đầu không phải chờ
    }
    if (_session.phase == TrainingPhase.finished && !_submitting) _submit();
  }

  Future<void> _submit() async {
    _submitting = true;
    await _stopCamera();
    if (_session.attempts.isEmpty && _serverSession == null) {
      if (mounted) {
        showSnack(context, 'Chưa có lần tập nào, buổi tập không được lưu.');
        context.pop();
      }
      return;
    }
    // Chờ AI chấm nốt các lần tập đang gửi (tối đa 30 giây)
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    while (_session.aiPending > 0 && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    try {
      final id = await _ensureServerSession();
      final done = await ref.read(apiProvider).completeSession(id);
      invalidateSessions(ref);
      if (mounted) context.pushReplacement('/session/${done.id}', extra: done);
    } catch (e) {
      if (!mounted) return;
      showSnack(context, 'Không lưu được buổi tập: $e');
      context.pop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_cameraDesc == null || _session.phase == TrainingPhase.finished) return;
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _session.pause();
      _stopCamera();
    } else if (state == AppLifecycleState.resumed && _camera == null) {
      _startCamera();
    }
  }

  /// Dừng khẩn cấp khi đau: dừng ngay và nhắc người tập nghỉ ngơi.
  Future<void> _emergencyStop() async {
    HapticFeedback.heavyImpact();
    _session.pause();
    final stop = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.pan_tool, color: AppColors.danger, size: 36),
        title: const Text('Đã tạm dừng bài tập'),
        content: const Text(
          'Nếu đau nhói: dừng tập, nghỉ ngơi và liên hệ bác sĩ điều trị. '
          'Gọi 115 nếu đau dữ dội, tê yếu chân tay hoặc khó thở.',
        ),
        actions: [
          DialogActions(
            cancelText: 'Hết đau, tập tiếp',
            confirmText: 'Kết thúc',
            confirmColor: AppColors.danger,
            onCancel: () => Navigator.pop(c, false),
            onConfirm: () => Navigator.pop(c, true),
          ),
        ],
      ),
    );
    if (!mounted) return;
    stop == true ? _session.finish(pain: true) : _session.resume();
  }

  Future<void> _confirmExit() async {
    _session.pause();
    final n = _session.attempts.length;
    final quit = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Kết thúc buổi tập?'),
        content: Text(
          n > 0
              ? 'Kết quả $n lần tập sẽ được lưu lại.'
              : 'Bạn chưa có lần tập nào, buổi tập sẽ không được lưu.',
        ),
        actions: [
          DialogActions(
            cancelText: 'Tập tiếp',
            confirmText: 'Kết thúc',
            onCancel: () => Navigator.pop(c, false),
            onConfirm: () => Navigator.pop(c, true),
          ),
        ],
      ),
    );
    if (!mounted) return;
    quit == true ? _session.finish() : _session.resume();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    WakelockPlus.disable();
    _session.removeListener(_onSessionChanged);
    _session.dispose();
    _stopCamera();
    _pose.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_submitting) _confirmExit();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: _error != null
            ? SafeArea(
                child: Column(
                  children: [
                    Align(
                      alignment: Alignment.topLeft,
                      child: IconButton(
                        color: Colors.white,
                        onPressed: () => context.pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white),
                              ),
                              const SizedBox(height: 12),
                              OutlinedButton(
                                onPressed: openAppSettings,
                                child: const Text('Mở cài đặt'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : ListenableBuilder(
                listenable: _session,
                builder: (context, _) => _buildTraining(context),
              ),
      ),
    );
  }

  Widget _buildTraining(BuildContext context) {
    final cam = _camera;
    final s = _session;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (cam != null && cam.value.isInitialized)
          _CameraLayer(
            controller: cam,
            painter: PosePainter(
              landmarks: s.landmarks,
              imageSize: s.imageSize,
              mirror: _cameraDesc?.lensDirection == CameraLensDirection.front,
            ),
          )
        else
          const Center(child: CircularProgressIndicator(color: Colors.white)),
        SafeArea(
          child: Column(
            children: [
              _TopBar(session: s, onClose: _confirmExit),
              const SizedBox(height: 8),
              if (s.phase == TrainingPhase.calibrating) _CalibrationPanel(session: s),
              if (s.phase == TrainingPhase.exercising) _FeedbackBanner(session: s),
              const Spacer(),
              if (s.phase == TrainingPhase.exercising) _AttemptButton(session: s),
              _BottomBar(session: s, onEmergency: _emergencyStop),
            ],
          ),
        ),
        if (s.phase == TrainingPhase.countdown) _BigOverlay(text: '${s.countdown}'),
        if (s.phase == TrainingPhase.finished)
          ColoredBox(
            color: Colors.black54,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: Colors.white),
                  const SizedBox(height: 12),
                  Text(
                    s.aiPending > 0
                        ? 'AI đang chấm ${s.aiPending} lần tập...'
                        : 'Đang lưu kết quả...',
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _CameraLayer extends StatelessWidget {
  const _CameraLayer({required this.controller, required this.painter});
  final CameraController controller;
  final PosePainter painter;

  @override
  Widget build(BuildContext context) {
    final preview = controller.value.previewSize;
    // previewSize là chiều ngang của sensor; app khoá dọc nên đảo lại
    final w = preview?.height ?? 480, h = preview?.width ?? 640;
    return Stack(
      fit: StackFit.expand,
      children: [
        ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(width: w, height: h, child: CameraPreview(controller)),
          ),
        ),
        CustomPaint(painter: painter),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.session, required this.onClose});
  final TrainingSession session;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final s = session;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          IconButton.filledTonal(onPressed: onClose, icon: const Icon(Icons.close)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              s.exercise.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 16,
                shadows: [Shadow(blurRadius: 6)],
              ),
            ),
          ),
          _Pill(text: '${s.fps.toStringAsFixed(0)} FPS', icon: Icons.speed),
          const SizedBox(width: 6),
          if (s.startedAt != null) _Pill(text: fmtDuration(s.elapsedSeconds), icon: Icons.timer),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, this.icon});
  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 14, color: Colors.white), const SizedBox(width: 4)],
        Text(text, style: const TextStyle(color: Colors.white, fontSize: 12)),
      ],
    ),
  );
}

class _CalibrationPanel extends StatelessWidget {
  const _CalibrationPanel({required this.session});
  final TrainingSession session;

  @override
  Widget build(BuildContext context) {
    final cal = session.calibration;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Cân chỉnh vị trí camera',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          if (cal == null || session.landmarks.isEmpty)
            const Text(
              'Đang tìm người trong khung hình...',
              style: TextStyle(color: Colors.white70),
            )
          else
            for (final c in cal.checks)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      c.ok ? Icons.check_circle : Icons.radio_button_unchecked,
                      size: 18,
                      color: c.ok ? AppColors.success : Colors.white54,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        c.ok ? c.label : (c.hint ?? c.label),
                        style: TextStyle(color: c.ok ? Colors.white : AppColors.warning),
                      ),
                    ),
                  ],
                ),
              ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: session.skipCalibration, child: const Text('Bỏ qua')),
          ),
        ],
      ),
    );
  }
}

/// Thông báo kết quả AI gần nhất / lần tập đang chờ chấm.
class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({required this.session});
  final TrainingSession session;

  @override
  Widget build(BuildContext context) {
    String? text;
    var color = Colors.black54;
    if (session.landmarks.isEmpty) {
      text = 'Không thấy người trong khung hình';
      color = AppColors.warning;
    } else if (session.lastMessage != null) {
      text = session.lastMessage;
      // Vàng: chưa tính · xanh: đúng · cam: sai bài · đỏ: chưa đạt
      final ai = session.lastAi;
      color = ai == null
          ? Colors.black54
          : ai.skipped || ai.passed == null
          ? AppColors.warning
          : ai.passed == true
          ? AppColors.success.withValues(alpha: 0.9)
          : ai.wrongExercise
          ? const Color(0xFFF97316)
          : AppColors.danger;
    }
    return Column(
      children: [
        if (text != null)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                const Icon(Icons.info_outline, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    text,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        if (session.aiPending > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'AI đang chấm ${session.aiPending} lần tập',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Bắt đầu / Xong cho từng lần tập.
class _AttemptButton extends StatelessWidget {
  const _AttemptButton({required this.session});
  final TrainingSession session;

  @override
  Widget build(BuildContext context) {
    final running = session.attemptRunning;
    final canFinish = session.canFinishAttempt;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: SizedBox(
        width: double.infinity,
        height: 56,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: running ? AppColors.success : AppColors.primary,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          onPressed: running ? (canFinish ? session.finishAttempt : null) : session.startAttempt,
          icon: Icon(running ? Icons.stop_circle_outlined : Icons.play_circle_outline),
          label: Text(
            running
                ? (canFinish
                      ? 'Xong lần tập (${session.attemptElapsed.toStringAsFixed(0)}s)'
                      : 'Đang ghi… ${session.attemptElapsed.toStringAsFixed(1)}s')
                : 'Bắt đầu lần tập ${session.attempts.length + 1}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.session, required this.onEmergency});
  final TrainingSession session;
  final VoidCallback onEmergency;

  @override
  Widget build(BuildContext context) {
    final s = session;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Số lần tập', style: TextStyle(color: Colors.white70)),
                Text(
                  '${s.attempts.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 44,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  'Đạt ${s.passedCount} · Chưa đúng ${s.failedCount}',
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 72,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger,
                minimumSize: const Size(110, 72),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: s.phase == TrainingPhase.finished ? null : onEmergency,
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.pan_tool, size: 26),
                  SizedBox(height: 2),
                  Text(
                    'DỪNG\nKHẨN CẤP',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BigOverlay extends StatelessWidget {
  const _BigOverlay({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Center(
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 120,
          fontWeight: FontWeight.w900,
          shadows: [Shadow(blurRadius: 20)],
        ),
      ),
    ),
  );
}
