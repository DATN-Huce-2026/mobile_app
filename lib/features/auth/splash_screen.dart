import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';

class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final auth = ref.watch(authProvider);
    final onPrimary = scheme.onPrimary;
    return Scaffold(
      backgroundColor: scheme.primary,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.accessibility_new, size: 72, color: onPrimary),
              const SizedBox(height: 16),
              Text(
                'PhysioCare',
                style: TextStyle(color: onPrimary, fontSize: 28, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 24),
              // Không tải được tài khoản. Riverpod tự thử lại (isLoading = true) nhưng
              // vẫn giữ lỗi, nên hiện lỗi ngay thay vì quay mãi.
              if (auth.hasError) ...[
                _ErrorReason(error: auth.error!, color: onPrimary),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: onPrimary,
                    side: BorderSide(color: onPrimary),
                  ),
                  onPressed: () {
                    ref.invalidate(serverHealthProvider);
                    ref.invalidate(authProvider);
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Thử lại'),
                ),
              ] else
                CircularProgressIndicator(color: onPrimary),
            ],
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
          style: TextStyle(color: color),
        ),
      ],
    );
  }
}
