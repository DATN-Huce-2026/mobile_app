import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/providers.dart';
import '../../data/models/patient.dart';
import '../../shared/widgets.dart';

/// Ảnh đại diện: ảnh đã chọn, ảnh từ server, hoặc chữ cái đầu của tên.
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.patient, this.radius = 30, this.onTap});

  final Patient patient;
  final double radius;
  final VoidCallback? onTap; // có thì hiện nút máy ảnh để đổi ảnh

  ImageProvider? get _image {
    final url = patient.avatarUrl;
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('http')) return NetworkImage(url);
    final f = File(url);
    return f.existsSync() ? FileImage(f) : null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final image = _image;
    final initial = patient.fullName.trim().split(' ').last.characters.firstOrNull ?? '?';

    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: scheme.primaryContainer,
      foregroundImage: image,
      child: Text(initial,
          style: TextStyle(fontSize: radius * 0.8, color: scheme.onPrimaryContainer)),
    );
    if (onTap == null) return avatar;

    return GestureDetector(
      onTap: onTap,
      child: Stack(children: [
        avatar,
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            padding: EdgeInsets.all(radius * 0.12),
            decoration: BoxDecoration(
              color: scheme.primary,
              shape: BoxShape.circle,
              border: Border.all(color: scheme.surface, width: 2),
            ),
            child: Icon(Icons.photo_camera, size: radius * 0.38, color: scheme.onPrimary),
          ),
        ),
      ]),
    );
  }
}

/// Bottom sheet chọn ảnh đại diện: chụp, chọn từ thư viện hoặc xoá.
Future<void> showChangeAvatarSheet(BuildContext context, WidgetRef ref) async {
  final patient = ref.read(authProvider).value;
  if (patient == null) return;
  final hasAvatar = patient.avatarUrl != null;

  final action = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text('Ảnh đại diện', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        ),
        ListTile(
          leading: const Icon(Icons.photo_camera_outlined),
          title: const Text('Chụp ảnh mới'),
          onTap: () => Navigator.pop(c, 'camera'),
        ),
        ListTile(
          leading: const Icon(Icons.photo_library_outlined),
          title: const Text('Chọn từ thư viện'),
          onTap: () => Navigator.pop(c, 'gallery'),
        ),
        if (hasAvatar)
          ListTile(
            leading: Icon(Icons.delete_outline, color: Theme.of(c).colorScheme.error),
            title: Text('Xoá ảnh đại diện',
                style: TextStyle(color: Theme.of(c).colorScheme.error)),
            onTap: () => Navigator.pop(c, 'delete'),
          ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (action == null || !context.mounted) return;

  final auth = ref.read(authProvider.notifier);
  try {
    if (action == 'delete') {
      await auth.removeAvatar();
      if (context.mounted) showSnack(context, 'Đã xoá ảnh đại diện');
      return;
    }
    // App có khai báo quyền CAMERA nên Android bắt buộc phải được cấp trước khi chụp
    if (action == 'camera' && !(await Permission.camera.request()).isGranted) {
      if (context.mounted) showSnack(context, 'Cần cấp quyền camera để chụp ảnh');
      return;
    }
    final file = await ImagePicker().pickImage(
      source: action == 'camera' ? ImageSource.camera : ImageSource.gallery,
      preferredCameraDevice: CameraDevice.front,
      maxWidth: 512, // ảnh đại diện nhỏ, giảm dung lượng upload
      maxHeight: 512,
      imageQuality: 85,
    );
    if (file == null) return; // người dùng huỷ
    await auth.updateAvatar(file.path);
    if (context.mounted) showSnack(context, 'Đã cập nhật ảnh đại diện');
  } catch (e) {
    if (context.mounted) showSnack(context, 'Không đổi được ảnh: $e');
  }
}
