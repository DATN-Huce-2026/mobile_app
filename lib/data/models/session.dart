/// Chế độ tập của buổi tập trên backend.
enum SessionMode { realtime, offlineVideo }

/// Trạng thái buổi tập trên backend.
enum SessionStatus { inProgress, processing, completed, failed }

extension SessionModeX on SessionMode {
  String get label => switch (this) {
    SessionMode.realtime => 'Camera AI',
    SessionMode.offlineVideo => 'Video',
  };

  String get apiValue => this == SessionMode.offlineVideo ? 'offline_video' : 'realtime';

  static SessionMode parse(String s) =>
      s == 'offline_video' ? SessionMode.offlineVideo : SessionMode.realtime;
}

extension SessionStatusX on SessionStatus {
  String get label => switch (this) {
    SessionStatus.inProgress => 'Chưa kết thúc',
    SessionStatus.processing => 'Đang chấm',
    SessionStatus.completed => 'Hoàn thành',
    SessionStatus.failed => 'Lỗi xử lý',
  };

  String get apiValue => switch (this) {
    SessionStatus.inProgress => 'in_progress',
    SessionStatus.processing => 'processing',
    SessionStatus.completed => 'completed',
    SessionStatus.failed => 'failed',
  };

  static SessionStatus parse(String s) => switch (s) {
    'in_progress' => SessionStatus.inProgress,
    'processing' => SessionStatus.processing,
    'failed' => SessionStatus.failed,
    _ => SessionStatus.completed,
  };
}

/// Trạng thái bác sĩ đánh giá video.
enum ReviewStatus { pending, reviewed }

/// Kết luận của bác sĩ.
enum ReviewResult { passed, needsRetry }

extension ReviewStatusX on ReviewStatus {
  static ReviewStatus? tryParse(String? s) => switch (s) {
    'pending' => ReviewStatus.pending,
    'reviewed' => ReviewStatus.reviewed,
    _ => null,
  };
}

extension ReviewResultX on ReviewResult {
  String get label => this == ReviewResult.passed ? 'Đạt' : 'Cần tập lại';

  static ReviewResult? tryParse(String? s) => switch (s) {
    'passed' => ReviewResult.passed,
    'needs_retry' => ReviewResult.needsRetry,
    _ => null,
  };
}

/// Buổi tập (`WorkoutSessionResponse` / `WorkoutSessionDetailResponse`).
class WorkoutSession {
  const WorkoutSession({
    required this.id,
    required this.mode,
    required this.status,
    required this.createdAt,
    this.exerciseId,
    this.prescriptionId,
    this.passScore,
    this.expectedExerciseCode,
    this.detectedExerciseCode,
    this.score,
    this.isCorrect,
    this.totalReps = 0,
    this.validReps = 0,
    this.correctReps = 0,
    this.wrongExerciseReps = 0,
    this.largeErrorReps = 0,
    this.needsAttention = false,
    this.durationSeconds = 0,
    this.videoUrl,
    this.errorMessage,
    this.notes,
    this.reviewStatus,
    this.reviewResult,
    this.reviewedAt,
    this.completedAt,
    this.attempts = const [],
  });

  final int id;
  final int? exerciseId;
  final int? prescriptionId; // buổi tập theo phác đồ (null = tập tự do)
  final double? passScore; // ngưỡng điểm đạt của phác đồ
  final String? expectedExerciseCode;
  final String? detectedExerciseCode;
  final SessionMode mode;
  final SessionStatus status;
  final double? score; // null: chưa có lần tập nào được chấm
  final bool? isCorrect;
  final int totalReps; // số lần tập đã gửi
  final int validReps; // số lần AI chấm được
  final int correctReps; // số lần đúng
  final int wrongExerciseReps; // số lần tập nhầm bài (không tính vào validReps)
  final int largeErrorReps; // số lần hợp lệ có lỗi nặng
  final bool needsAttention; // nhiều lỗi nặng hoặc điểm < 50
  final double durationSeconds; // tổng thời lượng các lần tập
  final String? videoUrl;
  final String? errorMessage;
  final String? notes; // nhận xét của bác sĩ
  final ReviewStatus? reviewStatus; // null: không cần bác sĩ đánh giá (realtime / đang chấm)
  final ReviewResult? reviewResult; // kết luận cuối của bác sĩ, có thể khác điểm AI
  final DateTime? reviewedAt;
  final DateTime createdAt;
  final DateTime? completedAt;
  final List<AttemptAssessment> attempts; // chỉ có ở chi tiết buổi tập

  /// Mã bài: bài đã chọn, hoặc bài AI nhận ra.
  String? get exerciseCode => expectedExerciseCode ?? detectedExerciseCode;

  bool get isFinal => status == SessionStatus.completed || status == SessionStatus.failed;

  /// Buổi tập có video đã upload để xem lại.
  bool get hasVideo => videoUrl != null && videoUrl!.isNotEmpty;

  factory WorkoutSession.fromJson(Map<String, dynamic> j) => WorkoutSession(
    id: (j['id'] as num).toInt(),
    exerciseId: (j['exercise_id'] as num?)?.toInt(),
    prescriptionId: (j['prescription_id'] as num?)?.toInt(),
    passScore: (j['pass_score'] as num?)?.toDouble(),
    expectedExerciseCode: j['expected_exercise_code'] as String?,
    detectedExerciseCode: j['detected_exercise_code'] as String?,
    mode: SessionModeX.parse(j['mode'] as String),
    status: SessionStatusX.parse(j['status'] as String),
    score: (j['score'] as num?)?.toDouble(),
    isCorrect: j['is_correct'] as bool?,
    totalReps: (j['total_reps'] as num?)?.toInt() ?? 0,
    validReps: (j['valid_reps'] as num?)?.toInt() ?? 0,
    correctReps: (j['correct_reps'] as num?)?.toInt() ?? 0,
    wrongExerciseReps: (j['wrong_exercise_reps'] as num?)?.toInt() ?? 0,
    largeErrorReps: (j['large_error_reps'] as num?)?.toInt() ?? 0,
    needsAttention: j['needs_attention'] as bool? ?? false,
    durationSeconds: (j['duration_seconds'] as num?)?.toDouble() ?? 0,
    videoUrl: j['video_url'] as String?,
    errorMessage: j['error_message'] as String?,
    notes: (j['notes'] as String?)?.trim().isEmpty ?? true ? null : (j['notes'] as String).trim(),
    reviewStatus: ReviewStatusX.tryParse(j['review_status'] as String?),
    reviewResult: ReviewResultX.tryParse(j['review_result'] as String?),
    reviewedAt: j['reviewed_at'] == null ? null : DateTime.parse(j['reviewed_at']).toLocal(),
    createdAt: DateTime.parse(j['created_at']).toLocal(),
    completedAt: j['completed_at'] == null ? null : DateTime.parse(j['completed_at']).toLocal(),
    attempts: [
      for (final a in (j['attempts'] as List? ?? []).cast<Map<String, dynamic>>())
        AttemptAssessment.fromApi(a),
    ],
  );
}

/// Kết quả AI chấm một lần tập (`WorkoutAttemptResponse`).
class AttemptAssessment {
  const AttemptAssessment({
    required this.index,
    this.verdict,
    this.passed,
    this.score,
    this.grade,
    this.message,
    this.description,
    this.errorType,
    this.bodyPart,
    this.severity,
    this.warnings = const [],
    this.skippedReason,
    this.durationSeconds = 0,
    this.detectedExerciseCode,
  });

  final int index;
  final String? verdict; // ĐÚNG / SAI
  final bool? passed; // null: chưa chấm được
  final double? score;
  final String? grade;
  final String? message; // mô tả lỗi đầy đủ (tiếng Việt)
  final String? description; // tên lỗi ngắn
  final String?
  errorType; // Error1..3 / Other / WrongExercise, tra mô tả trong Exercise.commonErrors
  final String? bodyPart;
  final String? severity;
  final List<String> warnings;
  final String? skippedReason; // bị bỏ qua: quá ngắn, khuất khớp...
  final double durationSeconds;
  final String? detectedExerciseCode; // bài model nhận ra, có thể khác bài được giao

  bool get skipped => skippedReason != null;

  /// Tập nhầm sang bài khác: 0 điểm, không tính lần tập.
  bool get wrongExercise => passed == false && errorType == 'WrongExercise';

  /// Câu "Nhắc nhở nhẹ: ..." của lần tập đạt.
  String? get gentleReminder => warnings.where((w) => w.startsWith('Nhắc nhở nhẹ')).firstOrNull;

  /// Câu ngắn để hiển thị.
  String get summary {
    if (skippedReason != null) return 'Chưa chấm được: $skippedReason';
    if (passed == true) return 'Đúng · ${score?.toStringAsFixed(0) ?? '-'} điểm';
    if (wrongExercise) return description ?? 'Tập sai bài được giao';
    if (passed == false) return 'Chưa đúng: ${description ?? message ?? 'sai động tác'}';
    return warnings.isNotEmpty ? warnings.first : 'Chưa chấm được';
  }

  factory AttemptAssessment.fromApi(Map<String, dynamic> j) {
    final err = j['error_detail'] as Map<String, dynamic>?;
    return AttemptAssessment(
      index: (j['attempt_index'] as num).toInt(),
      verdict: j['verdict'] as String?,
      passed: j['passed'] as bool?,
      score: (j['score'] as num?)?.toDouble(),
      grade: j['grade'] as String?,
      message: err?['message'] as String?,
      description: err?['description'] as String?,
      errorType: j['error_type'] as String?,
      bodyPart: j['body_part'] as String?,
      severity: j['severity'] as String?,
      warnings: (j['warnings'] as List?)?.cast<String>() ?? const [],
      skippedReason: j['skipped_reason'] as String?,
      durationSeconds: (j['duration_seconds'] as num?)?.toDouble() ?? 0,
      detectedExerciseCode: j['detected_exercise_code'] as String?,
    );
  }
}

/// Một lần tập gửi AI: chuỗi khung xương kiểu MediaPipe world landmarks.
class AttemptPayload {
  const AttemptPayload({
    required this.timestamps,
    required this.landmarks,
    this.expectedExerciseCode,
  });

  final List<double> timestamps; // giây, tăng dần chặt
  final List<List<List<double>>> landmarks; // [T, 33, 4] = x, y, z (mét), visibility
  final String? expectedExerciseCode;

  double get duration => timestamps.isEmpty ? 0 : timestamps.last - timestamps.first;

  Map<String, dynamic> toJson() => {
    'timestamps': timestamps,
    'landmarks': landmarks,
    'expected_exercise_code': ?expectedExerciseCode,
  };
}

/// Link phát lại video buổi tập.
class SessionVideo {
  const SessionVideo({
    required this.url,
    this.headers = const {},
    this.expiresIn,
    this.storageBackend = 's3',
  });
  final String url;
  final Map<String, String> headers; // token khi video lưu trên máy chủ (local)
  final int? expiresIn; // giây, null = không hết hạn
  final String storageBackend; // s3 | local
}

/// Một trang danh sách. [nextCursor] = vị trí (skip) của trang sau, null nếu hết.
class PagedResult<T> {
  const PagedResult({required this.items, this.nextCursor});
  final List<T> items;
  final int? nextCursor;
  bool get hasMore => nextCursor != null;
}
