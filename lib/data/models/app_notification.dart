/// Nguồn thông báo. Server có thể thêm loại mới: app hiển thị như [system].
enum NotificationType {
  doctorComment, // bác sĩ nhận xét / đánh giá
  conclusion, // kết luận chuyên môn
  planUpdate, // điều chỉnh đơn / lộ trình tập
  aiResult, // server phân tích xong buổi tập
  painReport, // báo cáo dừng do đau: đã gửi / bác sĩ đã xem
  reminder, // nhắc nhở, bỏ lỡ lịch tập
  system, // tài khoản, hệ thống
}

/// Nhóm hiển thị trong bộ lọc.
enum NotificationGroup { doctor, training, system }

extension NotificationTypeX on NotificationType {
  NotificationGroup get group => switch (this) {
        NotificationType.doctorComment ||
        NotificationType.conclusion ||
        NotificationType.planUpdate =>
          NotificationGroup.doctor,
        NotificationType.aiResult ||
        NotificationType.painReport ||
        NotificationType.reminder =>
          NotificationGroup.training,
        NotificationType.system => NotificationGroup.system,
      };

  String get wireName => switch (this) {
        NotificationType.doctorComment => 'doctor_comment',
        NotificationType.conclusion => 'conclusion',
        NotificationType.planUpdate => 'plan_update',
        NotificationType.aiResult => 'ai_result',
        NotificationType.painReport => 'pain_report',
        NotificationType.reminder => 'reminder',
        NotificationType.system => 'system',
      };

  static NotificationType parse(String? s) =>
      NotificationType.values.firstWhere((t) => t.wireName == s,
          orElse: () => NotificationType.system);
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.read = false,
    this.route,
  });

  final String id;
  final NotificationType type;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool read;

  /// Màn hình mở khi bấm (đường dẫn trong app, vd. /session/s12).
  final String? route;

  /// Chỉ chấp nhận đường dẫn nội bộ, bỏ qua URL lạ từ server.
  String? get safeRoute =>
      route != null && route!.startsWith('/') && !route!.startsWith('//') ? route : null;

  AppNotification markRead() => AppNotification(
        id: id,
        type: type,
        title: title,
        body: body,
        createdAt: createdAt,
        read: true,
        route: route,
      );

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: j['id'].toString(),
        type: NotificationTypeX.parse(j['type'] as String?),
        title: j['title'] as String? ?? '',
        body: j['body'] as String? ?? '',
        createdAt: DateTime.parse(j['created_at']),
        read: j['read'] as bool? ?? false,
        route: j['route'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.wireName,
        'title': title,
        'body': body,
        'created_at': createdAt.toIso8601String(),
        'read': read,
        'route': route,
      };
}
