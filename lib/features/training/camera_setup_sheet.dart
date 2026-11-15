import 'package:material_ui/material_ui.dart';

import '../../data/models/exercise.dart';

/// Hướng dẫn đặt camera trước khi vào màn hình tập.
Future<bool?> showCameraSetupSheet(BuildContext context, CameraView view) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      final front = view == CameraView.front;
      final tips = [
        (Icons.phone_android, 'Dựng điện thoại theo chiều dọc, cố định trên giá hoặc tựa vào vật chắc chắn.'),
        (Icons.straighten, 'Đặt cách người tập khoảng 2 – 3 mét, camera ngang tầm hông.'),
        (
          front ? Icons.accessibility_new : Icons.airline_seat_flat,
          front
              ? 'Đứng quay mặt vào camera, toàn thân nằm trong khung hình.'
              : 'Đứng / nằm nghiêng một bên về phía camera, thấy rõ vai – hông – gối – cổ chân.'
        ),
        (Icons.light_mode_outlined, 'Phòng đủ sáng, tránh đứng ngược sáng cửa sổ.'),
        (Icons.checkroom, 'Mặc quần áo gọn, khác màu với nền để AI nhận diện tốt hơn.'),
      ];
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Chuẩn bị vị trí camera',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              for (final (icon, text) in tips)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(icon, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 12),
                    Expanded(child: Text(text)),
                  ]),
                ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Nếu thấy đau nhói, bấm nút DỪNG KHẨN CẤP màu đỏ. '
                  'Hệ thống sẽ ghi lại thời điểm để báo cho bác sĩ.',
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Hình ảnh camera chỉ được xử lý trên điện thoại. Ứng dụng chỉ gửi toạ độ khung xương '
                '(không gửi video) lên máy chủ để bác sĩ đánh giá.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Đã đặt xong, mở camera'),
              ),
            ],
          ),
        ),
      );
    },
  );
}
