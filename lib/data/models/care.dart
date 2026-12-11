/// Hồ sơ điều trị, phác đồ và báo cáo tiến độ (docs/CARE_API.md).
library;

DateTime _date(Object v) => DateTime.parse(v as String);

String? _text(Object? v) {
  final s = (v as String?)?.trim();
  return s == null || s.isEmpty ? null : s;
}

/// Ngày dạng YYYY-MM-DD để gửi lên backend.
String apiDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Hồ sơ bệnh án (`GET /api/patients/{id}/profile`). Chưa có hồ sơ thì các trường đều null.
class PatientProfile {
  const PatientProfile({
    required this.patientId,
    this.doctorId,
    this.doctorName,
    this.diagnosis,
    this.injuryHistory,
    this.treatmentGoals,
    this.safetyNotes,
  });

  final int patientId;
  final int? doctorId;
  final String? doctorName;
  final String? diagnosis;
  final String? injuryHistory;
  final String? treatmentGoals;
  final String? safetyNotes;

  bool get isEmpty =>
      diagnosis == null && injuryHistory == null && treatmentGoals == null && safetyNotes == null;

  factory PatientProfile.fromJson(Map<String, dynamic> j) => PatientProfile(
    patientId: (j['patient_id'] as num).toInt(),
    doctorId: (j['doctor_id'] as num?)?.toInt(),
    doctorName: _text(j['doctor_full_name']),
    diagnosis: _text(j['diagnosis']),
    injuryHistory: _text(j['injury_history']),
    treatmentGoals: _text(j['treatment_goals']),
    safetyNotes: _text(j['safety_notes']),
  );
}

/// Phác đồ: một bài tập bác sĩ giao (`PrescriptionResponse`).
class Prescription {
  const Prescription({
    required this.id,
    required this.exerciseId,
    required this.exerciseCode,
    required this.exerciseName,
    required this.targetReps,
    required this.sets,
    required this.restSeconds,
    required this.weekdays,
    required this.startDate,
    required this.endDate,
    required this.isActive,
    this.passScore,
    this.notes,
    this.courseId,
    this.dayIndex,
  });

  final int id;
  final int exerciseId;
  final String exerciseCode;
  final String exerciseName;
  final int targetReps; // số lần mỗi hiệp
  final int sets;
  final int restSeconds; // nghỉ giữa các hiệp
  final List<int> weekdays; // 0 = thứ 2 ... 6 = chủ nhật; rỗng = mỗi ngày
  final DateTime startDate;
  final DateTime endDate;
  final double? passScore; // null: dùng ngưỡng mặc định của hệ thống
  final String? notes;
  final bool isActive;
  final int? courseId; // bài thuộc khoá tập (null = phác đồ lẻ cũ)
  final int? dayIndex; // ngày thứ mấy của khoá

  int get totalReps => targetReps * sets;

  bool get inCourse => courseId != null;

  /// Khối lượng: bài trong khoá luôn 1 hiệp nên chỉ ghi số lần.
  String get volumeLabel => inCourse ? '$targetReps lần' : '$sets hiệp × $targetReps lần';

  /// Đang trong thời gian áp dụng (tính theo ngày [today]).
  bool isCurrent(DateTime today) {
    final d = DateTime(today.year, today.month, today.day);
    return isActive && !d.isBefore(startDate) && !d.isAfter(endDate);
  }

  /// Có lịch tập vào ngày [day]. DateTime.weekday: 1 = thứ 2 → backend 0.
  bool scheduledOn(DateTime day) =>
      isCurrent(day) && (weekdays.isEmpty || weekdays.contains(day.weekday - 1));

  factory Prescription.fromJson(Map<String, dynamic> j) => Prescription(
    id: (j['id'] as num).toInt(),
    exerciseId: (j['exercise_id'] as num).toInt(),
    exerciseCode: (j['exercise_code'] as String).toUpperCase(),
    exerciseName: j['exercise_name'] as String,
    targetReps: (j['target_reps'] as num).toInt(),
    sets: (j['sets'] as num).toInt(),
    restSeconds: (j['rest_seconds'] as num?)?.toInt() ?? 0,
    weekdays: [for (final d in (j['weekdays'] as List? ?? const [])) (d as num).toInt()]..sort(),
    startDate: _date(j['start_date']),
    endDate: _date(j['end_date']),
    passScore: (j['pass_score'] as num?)?.toDouble(),
    notes: _text(j['notes']),
    isActive: j['is_active'] as bool? ?? true,
    courseId: (j['course_id'] as num?)?.toInt(),
    dayIndex: (j['day_index'] as num?)?.toInt(),
  );
}

enum PlanStatus { notStarted, inProgress, completed }

extension PlanStatusX on PlanStatus {
  String get label => switch (this) {
    PlanStatus.notStarted => 'Chưa tập',
    PlanStatus.inProgress => 'Đang tập',
    PlanStatus.completed => 'Hoàn thành',
  };

  static PlanStatus parse(String s) => switch (s) {
    'completed' => PlanStatus.completed,
    'in_progress' => PlanStatus.inProgress,
    _ => PlanStatus.notStarted,
  };
}

/// Một bài trong kế hoạch ngày (`PlanItem`). Chỉ lần tập hợp lệ mới được cộng vào [validReps].
class PlanItem {
  const PlanItem({
    required this.prescription,
    required this.status,
    required this.validReps,
    required this.targetTotalReps,
  });

  final Prescription prescription;
  final PlanStatus status;
  final int validReps;
  final int targetTotalReps;

  double get progress => targetTotalReps <= 0 ? 0 : (validReps / targetTotalReps).clamp(0, 1);

  factory PlanItem.fromJson(Map<String, dynamic> j) => PlanItem(
    prescription: Prescription.fromJson(j['prescription'] as Map<String, dynamic>),
    status: PlanStatusX.parse(j['status'] as String),
    validReps: (j['valid_reps'] as num).toInt(),
    targetTotalReps: (j['target_total_reps'] as num).toInt(),
  );
}

/// Số liệu một ngày trong báo cáo.
class DailyProgress {
  const DailyProgress({
    required this.date,
    required this.sessions,
    required this.validReps,
    required this.correctReps,
    this.wrongExerciseReps = 0,
    this.averageScore,
  });

  final DateTime date;
  final int sessions;
  final int validReps;
  final int correctReps;
  final int wrongExerciseReps;
  final double? averageScore;

  factory DailyProgress.fromJson(Map<String, dynamic> j) => DailyProgress(
    date: _date(j['date']),
    sessions: (j['sessions'] as num).toInt(),
    validReps: (j['valid_reps'] as num).toInt(),
    correctReps: (j['correct_reps'] as num).toInt(),
    wrongExerciseReps: (j['wrong_exercise_reps'] as num?)?.toInt() ?? 0,
    averageScore: (j['average_score'] as num?)?.toDouble(),
  );
}

/// Báo cáo tiến độ (`GET /api/patients/{id}/report`).
class PatientReport {
  const PatientReport({
    required this.from,
    required this.to,
    required this.totalSessions,
    required this.validReps,
    required this.correctReps,
    required this.scheduledExercises,
    required this.completedExercises,
    this.wrongExerciseReps = 0,
    this.attentionSessions = 0,
    this.correctRatePercent,
    this.averageScore,
    this.adherencePercent,
    this.errorTypes = const {},
    this.bodyParts = const {},
    this.severities = const {},
    this.daily = const [],
  });

  final DateTime from;
  final DateTime to;
  final int totalSessions;
  final int validReps;
  final int correctReps;
  final int wrongExerciseReps; // số lần tập nhầm bài
  final int attentionSessions; // số buổi cần bác sĩ chú ý
  final double? correctRatePercent;
  final double? averageScore;
  final int scheduledExercises; // số lượt bài có lịch trong khoảng ngày
  final int completedExercises; // số lượt đạt đủ số lần
  final double? adherencePercent;
  final Map<String, int> errorTypes;
  final Map<String, int> bodyParts;
  final Map<String, int> severities;
  final List<DailyProgress> daily;

  static Map<String, int> _counts(Object? m) => {
    for (final e in ((m as Map?) ?? const {}).entries) '${e.key}': (e.value as num).toInt(),
  };

  factory PatientReport.fromJson(Map<String, dynamic> j) => PatientReport(
    from: _date(j['from_date']),
    to: _date(j['to_date']),
    totalSessions: (j['total_sessions'] as num).toInt(),
    validReps: (j['valid_reps'] as num).toInt(),
    correctReps: (j['correct_reps'] as num).toInt(),
    wrongExerciseReps: (j['wrong_exercise_reps'] as num?)?.toInt() ?? 0,
    attentionSessions: (j['attention_sessions'] as num?)?.toInt() ?? 0,
    correctRatePercent: (j['correct_rate_percent'] as num?)?.toDouble(),
    averageScore: (j['average_score'] as num?)?.toDouble(),
    scheduledExercises: (j['scheduled_exercises'] as num).toInt(),
    completedExercises: (j['completed_exercises'] as num).toInt(),
    adherencePercent: (j['adherence_percent'] as num?)?.toDouble(),
    errorTypes: _counts(j['error_types']),
    bodyParts: _counts(j['body_parts']),
    severities: _counts(j['severities']),
    daily: [
      for (final d in (j['daily'] as List? ?? const []).cast<Map<String, dynamic>>())
        DailyProgress.fromJson(d),
    ],
  );
}

/// Nhãn tiếng Việt cho các giá trị cố định của model AI.
String bodyPartLabel(String key) => switch (key) {
  'Spine' => 'Cột sống / thân',
  'BothArms' => 'Cả hai tay',
  'RightArm' => 'Tay phải',
  'LeftArm' => 'Tay trái',
  _ => key,
};

String severityLabel(String key) => switch (key) {
  'SmallError' => 'Lỗi nhẹ',
  'LargeError' => 'Lỗi nặng',
  _ => key,
};

/// Error1..3 mang nghĩa riêng theo từng bài, nên báo cáo chung chỉ ghi số thứ tự.
String errorTypeLabel(String key) {
  final n = RegExp(r'^Error(\d+)$').firstMatch(key)?.group(1);
  if (n != null) return 'Lỗi số $n';
  return switch (key) {
    'Other' => 'Lỗi khác',
    'WrongExercise' => 'Sai bài tập',
    'UnknownExercise' => 'Không nhận ra bài',
    _ => key,
  };
}

/// Tên các ngày trong tuần theo quy ước backend (0 = thứ 2).
const apiWeekdayNames = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

String weekdaysLabel(List<int> days) {
  if (days.isEmpty || days.length == 7) return 'Mỗi ngày';
  return days.map((d) => apiWeekdayNames[d]).join(', ');
}
