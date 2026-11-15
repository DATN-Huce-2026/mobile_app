enum FeedbackType { comment, planUpdate, conclusion }

extension FeedbackTypeX on FeedbackType {
  String get label => switch (this) {
        FeedbackType.comment => 'Nhận xét',
        FeedbackType.planUpdate => 'Điều chỉnh đơn tập',
        FeedbackType.conclusion => 'Kết luận',
      };
}

/// Nhận xét / đánh giá / kết luận của bác sĩ gửi về app.
class DoctorFeedback {
  const DoctorFeedback({
    required this.id,
    required this.doctorName,
    required this.createdAt,
    required this.type,
    required this.title,
    required this.content,
    this.sessionId,
    this.read = false,
  });

  final String id;
  final String doctorName;
  final DateTime createdAt;
  final FeedbackType type;
  final String title;
  final String content;
  final String? sessionId;
  final bool read;

  DoctorFeedback markRead() => DoctorFeedback(
        id: id,
        doctorName: doctorName,
        createdAt: createdAt,
        type: type,
        title: title,
        content: content,
        sessionId: sessionId,
        read: true,
      );

  factory DoctorFeedback.fromJson(Map<String, dynamic> j) => DoctorFeedback(
        id: j['id'].toString(),
        doctorName: j['doctor_name'] as String,
        createdAt: DateTime.parse(j['created_at']),
        type: switch (j['type']) {
          'plan_update' => FeedbackType.planUpdate,
          'conclusion' => FeedbackType.conclusion,
          _ => FeedbackType.comment,
        },
        title: j['title'] as String? ?? '',
        content: j['content'] as String,
        sessionId: j['session_id']?.toString(),
        read: j['read'] as bool? ?? false,
      );
}
