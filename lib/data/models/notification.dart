/// Thông báo trong app (`GET /api/notifications`, docs/MOBILE_API.md mục 4.6).
class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.data = const {},
    this.readAt,
  });

  final int id;
  final String type; // course_assigned, daily_reminder, session_reviewed...
  final String title;
  final String body;
  final Map<String, dynamic> data; // session_id, course_id, day_index...
  final DateTime? readAt;
  final DateTime createdAt;

  bool get isRead => readAt != null;

  int? _int(String key) => (data[key] as num?)?.toInt();
  int? get sessionId => _int('session_id');
  int? get courseId => _int('course_id');

  /// Màn hình cần mở khi bấm (null: không có màn tương ứng).
  String? get route {
    switch (type) {
      case 'ai_result_ready' || 'ai_result_failed' || 'session_reviewed':
        return sessionId != null ? '/session/$sessionId' : null;
      case 'course_assigned' || 'course_cancelled' || 'session_missed':
        return courseId != null ? '/course/$courseId' : null;
      case 'daily_reminder':
        return '/home';
    }
    if (sessionId != null) return '/session/$sessionId';
    if (courseId != null) return '/course/$courseId';
    return null;
  }

  AppNotification copyWith({DateTime? readAt}) => AppNotification(
    id: id,
    type: type,
    title: title,
    body: body,
    data: data,
    readAt: readAt ?? this.readAt,
    createdAt: createdAt,
  );

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
    id: (j['id'] as num).toInt(),
    type: j['type'] as String,
    title: j['title'] as String? ?? '',
    body: j['body'] as String? ?? '',
    data: (j['data'] as Map?)?.cast<String, dynamic>() ?? const {},
    readAt: j['read_at'] == null ? null : DateTime.parse(j['read_at'] as String).toLocal(),
    createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
  );
}
