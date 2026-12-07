import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';

class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    const onPrimary = Colors.white;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.primaryDeep, AppColors.primary, AppColors.primaryLight],
          ),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                  ),
                  child: const Icon(Icons.accessibility_new_rounded, size: 54, color: onPrimary),
                ),
                const SizedBox(height: 18),
                const Text(
                  'PhysioCare',
                  style: TextStyle(
                    color: onPrimary,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Tập vật lý trị liệu thông minh',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 14),
                ),
                const SizedBox(height: 28),
                // Không tải được tài khoản. Riverpod tự thử lại (isLoading = true) nhưng
                // vẫn giữ lỗi, nên hiện lỗi ngay thay vì quay mãi.
                if (auth.hasError) ...[
                  _ErrorReason(error: auth.error!, color: onPrimary),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: onPrimary,
                      side: const BorderSide(color: onPrimary),
                    ),
                    onPressed: () {
                      ref.invalidate(serverHealthProvider);
                      ref.invalidate(authProvider);
                    },
                    icon: const Icon(Icons.refresh),
                    label: const Text('Thử lại'),
                  ),
                ] else
                  const SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(color: onPrimary, strokeWidth: 3),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lỗi kèm tình trạng máy chủ (GET /health): máy chủ tắt hay máy chủ lỗi khi xử lý.
class _ErrorReason extends ConsumerWidget {
  const _ErrorReason({required this.error, required this.color});
  final Object error;
  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alive = ref.watch(serverHealthProvider).value;
    final title = switch (alive) {
      false => 'Không kết nối được máy chủ',
      true => 'Máy chủ đang chạy nhưng gặp lỗi',
      null => 'Không tải được tài khoản',
    };
    return Column(
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          '$error',
          textAlign: TextAlign.center,
          style: TextStyle(color: color.withValues(alpha: 0.9)),
        ),
      ],
    );
  }
}
