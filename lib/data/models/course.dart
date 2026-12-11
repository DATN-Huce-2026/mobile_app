/// Khoá tập theo ngày (`GET /api/courses/...`, docs/MOBILE_API.md mục 4.2).
library;

import 'session.dart';

DateTime _date(Object v) => DateTime.parse(v as String);

DateTime? _time(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();

String? _text(Object? v) {
  final s = (v as String?)?.trim();
  return s == null || s.isEmpty ? null : s;
}

enum CourseStatus { active, completed, cancelled }

extension CourseStatusX on CourseStatus {
  String get label => switch (this) {
    CourseStatus.active => 'Đang tập',
    CourseStatus.completed => 'Đã kết thúc',
    CourseStatus.cancelled => 'Đã huỷ',
  };

  static CourseStatus parse(String s) => switch (s) {
    'completed' => CourseStatus.completed,
    'cancelled' => CourseStatus.cancelled,
    _ => CourseStatus.active,
  };
}

/// Trạng thái của một bài / một ngày trong khoá.
enum CourseItemStatus { upcoming, notStarted, inProgress, completed, missed, cancelled }

extension CourseItemStatusX on CourseItemStatus {
  String get label => switch (this) {
    CourseItemStatus.upcoming => 'Sắp tới',
    CourseItemStatus.notStarted => 'Chưa tập',
    CourseItemStatus.inProgress => 'Đang tập',
    CourseItemStatus.completed => 'Hoàn thành',
    CourseItemStatus.missed => 'Bị lỡ',
    CourseItemStatus.cancelled => 'Đã huỷ',
  };

  static CourseItemStatus parse(String s) => switch (s) {
    'upcoming' => CourseItemStatus.upcoming,
    'in_progress' => CourseItemStatus.inProgress,
    'completed' => CourseItemStatus.completed,
    'missed' => CourseItemStatus.missed,
    'cancelled' => CourseItemStatus.cancelled,
    _ => CourseItemStatus.notStarted,
  };
}

/// Tóm tắt một video đã nộp cho bài trong khoá.
class CourseSessionBrief {
  const CourseSessionBrief({
    required this.id,
    required this.status,
    required this.validReps,
    required this.correctReps,
    required this.createdAt,
    this.score,
    this.needsAttention = false,
    this.reviewStatus,
    this.reviewResult,
    this.reviewedAt,
  });

  final int id;
  final SessionStatus status;
  final double? score;
  final int validReps;
  final int correctReps;
  final bool needsAttention;
  final ReviewStatus? reviewStatus;
  final ReviewResult? reviewResult;
  final DateTime? reviewedAt;
  final DateTime createdAt;

  factory CourseSessionBrief.fromJson(Map<String, dynamic> j) => CourseSessionBrief(
    id: (j['id'] as num).toInt(),
    status: SessionStatusX.parse(j['status'] as String),
    score: (j['score'] as num?)?.toDouble(),
    validReps: (j['valid_reps'] as num?)?.toInt() ?? 0,
    correctReps: (j['correct_reps'] as num?)?.toInt() ?? 0,
    needsAttention: j['needs_attention'] as bool? ?? false,
    reviewStatus: ReviewStatusX.tryParse(j['review_status'] as String?),
    reviewResult: ReviewResultX.tryParse(j['review_result'] as String?),
    reviewedAt: _time(j['reviewed_at']),
    createdAt: _time(j['created_at'])!,
  );
}

/// Một bài trong một ngày của khoá. [prescriptionId] dùng khi tập / nộp video.
class CourseItem {
  const CourseItem({
    required this.prescriptionId,
    required this.exerciseId,
    required this.exerciseCode,
    required this.exerciseName,
    required this.targetReps,
    required this.status,
    required this.validReps,
    this.guideImageUrl,
    this.passScore,
    this.notes,
    this.sessions = const [],
  });

  final int prescriptionId;
  final int exerciseId;
  final String exerciseCode;
  final String exerciseName;
  final String? guideImageUrl;
  final int targetReps;
  final double? passScore;
  final String? notes;
  final CourseItemStatus status;
  final int validReps;
  final List<CourseSessionBrief> sessions;

  double get progress => targetReps <= 0 ? 0 : (validReps / targetReps).clamp(0, 1);

  /// Chỉ bài của hôm nay mới tập được theo khoá.
  bool get isTrainable =>
      status == CourseItemStatus.notStarted || status == CourseItemStatus.inProgress;

  factory CourseItem.fromJson(Map<String, dynamic> j) => CourseItem(
    prescriptionId: (j['prescription_id'] as num).toInt(),
    exerciseId: (j['exercise_id'] as num).toInt(),
    exerciseCode: (j['exercise_code'] as String).toUpperCase(),
    exerciseName: j['exercise_name'] as String,
    guideImageUrl: _text(j['guide_image_url']),
    targetReps: (j['target_reps'] as num).toInt(),
    passScore: (j['pass_score'] as num?)?.toDouble(),
    notes: _text(j['notes']),
    status: CourseItemStatusX.parse(j['status'] as String),
    validReps: (j['valid_reps'] as num?)?.toInt() ?? 0,
    sessions: [
      for (final s in (j['sessions'] as List? ?? const []).cast<Map<String, dynamic>>())
        CourseSessionBrief.fromJson(s),
    ],
  );
}

class CourseDay {
  const CourseDay({
    required this.day,
    required this.date,
    required this.status,
    required this.items,
  });

  final int day; // ngày thứ mấy, từ 1
  final DateTime date;
  final CourseItemStatus status;
  final List<CourseItem> items;

  factory CourseDay.fromJson(Map<String, dynamic> j) => CourseDay(
    day: (j['day'] as num).toInt(),
    date: _date(j['date']),
    status: CourseItemStatusX.parse(j['status'] as String),
    items: [
      for (final i in (j['items'] as List? ?? const []).cast<Map<String, dynamic>>())
        CourseItem.fromJson(i),
    ],
  );
}

/// Khoá tập bác sĩ giao (`CourseResponse`).
class Course {
  const Course({
    required this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
    required this.status,
    required this.totalDays,
    required this.totalItems,
    required this.completedItems,
    required this.missedItems,
    required this.createdAt,
    this.doctorName,
    this.notes,
    this.currentDay,
    this.cancelledAt,
    this.days = const [],
  });

  final int id;
  final String name;
  final String? doctorName;
  final String? notes;
  final DateTime startDate;
  final DateTime endDate;
  final CourseStatus status;
  final int totalDays;
  final int? currentDay; // null: hôm nay khoá không chạy
  final int totalItems;
  final int completedItems;
  final int missedItems;
  final DateTime? cancelledAt;
  final DateTime createdAt;
  final List<CourseDay> days;

  double get progress => totalItems <= 0 ? 0 : (completedItems / totalItems).clamp(0, 1);

  CourseDay? get today =>
      currentDay == null ? null : days.where((d) => d.day == currentDay).firstOrNull;

  factory Course.fromJson(Map<String, dynamic> j) => Course(
    id: (j['id'] as num).toInt(),
    name: j['name'] as String,
    doctorName: _text(j['doctor_full_name']),
    notes: _text(j['notes']),
    startDate: _date(j['start_date']),
    endDate: _date(j['end_date']),
    status: CourseStatusX.parse(j['status'] as String),
    totalDays: (j['total_days'] as num).toInt(),
    currentDay: (j['current_day'] as num?)?.toInt(),
    totalItems: (j['total_items'] as num?)?.toInt() ?? 0,
    completedItems: (j['completed_items'] as num?)?.toInt() ?? 0,
    missedItems: (j['missed_items'] as num?)?.toInt() ?? 0,
    cancelledAt: _time(j['cancelled_at']),
    createdAt: _time(j['created_at'])!,
    days: [
      for (final d in (j['days'] as List? ?? const []).cast<Map<String, dynamic>>())
        CourseDay.fromJson(d),
    ],
  );
}
