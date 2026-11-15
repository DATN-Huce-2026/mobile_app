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
import '../../data/models/plan.dart';
import '../../data/models/session.dart';
import '../../services/tts_service.dart';
import '../../shared/widgets.dart';
import 'engine/training_session.dart';
import 'pain_stop_sheet.dart';
import 'pose/pose_detector_service.dart';
import 'pose/pose_painter.dart';

class TrainingScreen extends ConsumerWidget {
  const TrainingScreen({super.key, required this.assignmentId});
  final String assignmentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(planProvider);
    return plan.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(appBar: AppBar(), body: ErrorView(message: '$e')),
      data: (plan) {
        final item = plan?.items.where((i) => i.id == assignmentId).firstOrNull;
        if (item == null) {
          return Scaffold(
              appBar: AppBar(), body: const ErrorView(message: 'Không tìm thấy bài tập'));
        }
        return _TrainingView(item: item);
      },
    );
  }
}

class _TrainingView extends ConsumerStatefulWidget {
  const _TrainingView({required this.item});
  final AssignedExercise item;

  @override
  ConsumerState<_TrainingView> createState() => _TrainingViewState();
}

class _TrainingViewState extends ConsumerState<_TrainingView> with WidgetsBindingObserver {
  final _tts = TtsService();
  final _pose = PoseDetectorService();
  late final TrainingSession _session;
  CameraController? _camera;
  CameraDescription? _cameraDesc;
  String? _error;
  bool _busy = false;
  bool _submitting = false;
  DateTime _lastProcessed = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session = TrainingSession(widget.item, speak: _tts.speak)..addListener(_onSessionChanged);
    WakelockPlus.enable();
    _init();
  }

  Future<void> _init() async {
    final settings = await ref.read(settingsProvider.future);
    _tts.enabled = settings.voiceFeedback;
    await _tts.init();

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
      ResolutionPreset.medium, // 480p: đủ cho pose, giảm nóng máy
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
    final now = DateTime.now();
    // Khi nghỉ chỉ xử lý ~5 FPS để tiết kiệm pin
    if (_session.lowPowerMode && now.difference(_lastProcessed).inMilliseconds < 200) return;
    _busy = true;
    _lastProcessed = now;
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
    if (_session.phase == TrainingPhase.finished && !_submitting) _submit();
  }

  Future<void> _submit() async {
    _submitting = true;
    await _stopCamera();
    final result = _session.buildResult();
    try {
      final saved = await ref.read(repositoryProvider).submitSession(result, null);
      invalidateSessionData(ref);
      if (mounted) context.pushReplacement('/session/${saved.id}', extra: saved);
    } catch (e) {
      if (!mounted) return;
      showSnack(context, 'Không lưu được kết quả: $e');
      context.pushReplacement('/session/local', extra: result);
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

  Future<void> _emergencyStop() async {
    HapticFeedback.heavyImpact();
    _session.pause();
    _tts.stop();
    final r = await showPainStopSheet(context);
    if (!mounted) return;
    if (r == null) {
      _session.resume();
    } else {
      _session.recordPain(painLevel: r.painLevel, bodyArea: r.bodyArea, note: r.note);
    }
  }

  Future<void> _confirmExit() async {
    _session.pause();
    final quit = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Kết thúc buổi tập?'),
        content: Text(_session.completedReps > 0
            ? 'Kết quả ${_session.completedReps} rep đã tập sẽ được lưu lại.'
            : 'Bạn chưa hoàn thành rep nào.'),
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
    if (quit == true) {
      if (_session.startedAt == null) {
        context.pop();
      } else {
        _session.finish(SessionStatus.stopped);
      }
    } else {
      _session.resume();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    WakelockPlus.disable();
    _session.removeListener(_onSessionChanged);
    _session.dispose();
    _tts.stop();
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
                child: Column(children: [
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
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(_error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white)),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: openAppSettings,
                            child: const Text('Mở cài đặt'),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ]),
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
    final showAngle = ref.watch(settingsProvider).value?.showAngle ?? true;
    final motion = widget.item.exercise.motion;

    return Stack(fit: StackFit.expand, children: [
      if (cam != null && cam.value.isInitialized)
        _CameraLayer(
          controller: cam,
          painter: PosePainter(
            landmarks: s.landmarks,
            imageSize: s.imageSize,
            mirror: _cameraDesc?.lensDirection == CameraLensDirection.front,
            violated: s.analysis.violatedJoints,
            tracked: {for (final a in motion.primary) ...a.landmarks},
            angle: showAngle ? s.analysis.angle : null,
            angleAt: motion.primary.first.b,
          ),
        )
      else
        const Center(child: CircularProgressIndicator(color: Colors.white)),

      // Viền đỏ khi có lỗi tư thế
      if (s.phase == TrainingPhase.exercising && s.analysis.violations.isNotEmpty)
        IgnorePointer(
          child: Container(
            decoration: BoxDecoration(border: Border.all(color: AppColors.danger, width: 6)),
          ),
        ),

      SafeArea(
        child: Column(children: [
          _TopBar(session: s, onClose: _confirmExit),
          const SizedBox(height: 8),
          if (s.phase == TrainingPhase.calibrating) _CalibrationPanel(session: s),
          if (s.phase == TrainingPhase.exercising) _FeedbackBanner(session: s),
          const Spacer(),
          if (s.phase == TrainingPhase.exercising) _ProgressBar(session: s),
          _BottomBar(session: s, onEmergency: _emergencyStop),
        ]),
      ),

      if (s.phase == TrainingPhase.countdown) _BigOverlay(text: '${s.countdown}'),
      if (s.phase == TrainingPhase.resting) _RestOverlay(session: s),
      if (s.phase == TrainingPhase.finished)
        const ColoredBox(
          color: Colors.black54,
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              CircularProgressIndicator(color: Colors.white),
              SizedBox(height: 12),
              Text('Đang lưu kết quả...', style: TextStyle(color: Colors.white)),
            ]),
          ),
        ),
    ]);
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
    return Stack(fit: StackFit.expand, children: [
      ClipRect(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(width: w, height: h, child: CameraPreview(controller)),
        ),
      ),
      CustomPaint(painter: painter),
    ]);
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
      child: Row(children: [
        IconButton.filledTonal(onPressed: onClose, icon: const Icon(Icons.close)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            s.assignment.exercise.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16,
                shadows: [Shadow(blurRadius: 6)]),
          ),
        ),
        _Pill(text: '${s.fps.toStringAsFixed(0)} FPS', icon: Icons.speed),
        const SizedBox(width: 6),
        if (s.startedAt != null) _Pill(text: fmtDuration(s.elapsedSeconds), icon: Icons.timer),
      ]),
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
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 14, color: Colors.white), const SizedBox(width: 4)],
          Text(text, style: const TextStyle(color: Colors.white, fontSize: 12)),
        ]),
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
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Cân chỉnh vị trí camera',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        if (cal == null || session.landmarks.isEmpty)
          const Text('Đang tìm người trong khung hình...',
              style: TextStyle(color: Colors.white70))
        else
          for (final c in cal.checks)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(c.ok ? Icons.check_circle : Icons.radio_button_unchecked,
                    size: 18, color: c.ok ? AppColors.success : Colors.white54),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(c.ok ? c.label : (c.hint ?? c.label),
                      style: TextStyle(color: c.ok ? Colors.white : AppColors.warning)),
                ),
              ]),
            ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: session.skipCalibration,
            child: const Text('Bỏ qua'),
          ),
        ),
      ]),
    );
  }
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({required this.session});
  final TrainingSession session;

  @override
  Widget build(BuildContext context) {
    final v = session.analysis.violations;
    final hold = session.counter.holdRemaining(DateTime.now());
    String? text;
    Color color = Colors.black54;
    if (v.isNotEmpty) {
      text = v.map((e) => e.rule.message).join(' · ');
      color = AppColors.danger;
    } else if (hold != null) {
      text = 'Giữ nguyên… ${hold.ceil()}s';
      color = AppColors.primary;
    } else if (session.landmarks.isEmpty) {
      text = 'Không thấy người trong khung hình';
      color = AppColors.warning;
    } else if (session.lastMessage != null) {
      text = session.lastMessage;
      color = session.lastRepCorrect ? AppColors.success.withValues(alpha: 0.85) : Colors.black54;
    }
    if (text == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Icon(v.isNotEmpty ? Icons.warning_amber : Icons.info_outline, color: Colors.white),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.session});
  final TrainingSession session;

  @override
  Widget build(BuildContext context) {
    final p = session.analysis.progress.clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(children: [
        const Text('Biên độ', style: TextStyle(color: Colors.white, fontSize: 12)),
        const SizedBox(width: 8),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: p,
              minHeight: 10,
              backgroundColor: Colors.white24,
              color: p >= session.counter.reachThreshold ? AppColors.success : AppColors.warning,
            ),
          ),
        ),
      ]),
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
    final a = s.assignment;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(20)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Hiệp ${s.currentSet}/${a.sets}',
                style: const TextStyle(color: Colors.white70)),
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Text('${s.repsInSet}',
                  style: const TextStyle(
                      color: Colors.white, fontSize: 44, fontWeight: FontWeight.w800)),
              Text(' / ${a.reps} rep',
                  style: const TextStyle(color: Colors.white70, fontSize: 18)),
            ]),
            Text('Đúng chuẩn ${s.correctReps} · Chưa đạt ${s.incompleteReps}',
                style: const TextStyle(color: Colors.white54, fontSize: 12)),
          ]),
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
            child: const Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.pan_tool, size: 26),
              SizedBox(height: 2),
              Text('DỪNG\nKHẨN CẤP', textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _BigOverlay extends StatelessWidget {
  const _BigOverlay({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Center(
          child: Text(text,
              style: const TextStyle(
                  color: Colors.white, fontSize: 120, fontWeight: FontWeight.w900,
                  shadows: [Shadow(blurRadius: 20)])),
        ),
      );
}

class _RestOverlay extends StatelessWidget {
  const _RestOverlay({required this.session});
  final TrainingSession session;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.7),
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Nghỉ giữa hiệp', style: TextStyle(color: Colors.white70, fontSize: 18)),
          Text('${session.restRemaining}',
              style: const TextStyle(color: Colors.white, fontSize: 96, fontWeight: FontWeight.w900)),
          Text('Tiếp theo: hiệp ${session.currentSet + 1}/${session.assignment.sets}',
              style: const TextStyle(color: Colors.white)),
          const SizedBox(height: 20),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white, minimumSize: const Size(160, 44)),
            onPressed: session.skipRest,
            child: const Text('Bỏ qua nghỉ'),
          ),
        ]),
      ),
    );
  }
}
