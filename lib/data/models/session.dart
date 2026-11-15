enum SessionStatus { completed, stopped, painStopped }

extension SessionStatusX on SessionStatus {
  String get label => switch (this) {
        SessionStatus.completed => 'Hoàn thành',
        SessionStatus.stopped => 'Dừng giữa chừng',
        SessionStatus.painStopped => 'Dừng do đau',
      };
}

class RepRecord {
  const RepRecord({
    required this.index,
    required this.set,
    required this.peakAngle,
    required this.correct,
    required this.errors,
    required this.durationMs,
  });

  final int index;
  final int set;
  final double peakAngle;
  final bool correct;
  final List<String> errors; // id các FormRule bị vi phạm
  final int durationMs;

  factory RepRecord.fromJson(Map<String, dynamic> j) => RepRecord(
        index: (j['index'] as num).toInt(),
        set: (j['set'] as num).toInt(),
        peakAngle: (j['peak_angle'] as num).toDouble(),
        correct: j['correct'] as bool,
        errors: (j['errors'] as List?)?.cast<String>() ?? const [],
        durationMs: (j['duration_ms'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'index': index,
        'set': set,
        'peak_angle': peakAngle,
        'correct': correct,
        'errors': errors,
        'duration_ms': durationMs,
      };
}

/// Ghi nhận khi bệnh nhân bấm dừng khẩn cấp vì đau.
class PainEvent {
  const PainEvent({
    required this.at,
    required this.elapsedSeconds,
    required this.set,
    required this.rep,
    required this.painLevel,
    this.bodyArea,
    this.note,
    this.currentAngle,
    this.activeErrors = const [],
    this.phase,
  });

  final DateTime at;
  final int elapsedSeconds;
  final int set;
  final int rep;
  final int painLevel; // 0-10
  final String? bodyArea;
  final String? note;
  final double? currentAngle;
  final List<String> activeErrors;
  final String? phase;

  factory PainEvent.fromJson(Map<String, dynamic> j) => PainEvent(
        at: DateTime.parse(j['at']),
        elapsedSeconds: (j['elapsed_seconds'] as num).toInt(),
        set: (j['set'] as num).toInt(),
        rep: (j['rep'] as num).toInt(),
        painLevel: (j['pain_level'] as num).toInt(),
        bodyArea: j['body_area'] as String?,
        note: j['note'] as String?,
        currentAngle: (j['current_angle'] as num?)?.toDouble(),
        activeErrors: (j['active_errors'] as List?)?.cast<String>() ?? const [],
        phase: j['phase'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'at': at.toIso8601String(),
        'elapsed_seconds': elapsedSeconds,
        'set': set,
        'rep': rep,
        'pain_level': painLevel,
        'body_area': bodyArea,
        'note': note,
        'current_angle': currentAngle,
        'active_errors': activeErrors,
        'phase': phase,
      };
}

/// Đánh giá của model AI trên server (model v6), có thể chưa có.
class AiAssessment {
  const AiAssessment({
    required this.verdict,
    required this.score,
    required this.grade,
    this.message,
    this.warnings = const [],
  });

  final String verdict; // ĐÚNG / SAI
  final double score;
  final String grade;
  final String? message;
  final List<String> warnings;

  factory AiAssessment.fromJson(Map<String, dynamic> j) => AiAssessment(
        verdict: j['verdict'] as String,
        score: (j['score'] as num).toDouble(),
        grade: j['grade'] as String? ?? '',
        message: (j['error'] as Map?)?['message'] as String?,
        warnings: (j['warnings'] as List?)?.cast<String>() ?? const [],
      );

  Map<String, dynamic> toJson() => {
        'verdict': verdict,
        'score': score,
        'grade': grade,
        'error': message == null ? null : {'message': message},
        'warnings': warnings,
      };
}

class SessionResult {
  const SessionResult({
    required this.id,
    required this.assignmentId,
    required this.exerciseId,
    required this.exerciseName,
    required this.startedAt,
    required this.durationSeconds,
    required this.targetSets,
    required this.targetReps,
    required this.completedReps,
    required this.correctReps,
    required this.incompleteReps,
    required this.score,
    required this.status,
    this.reps = const [],
    this.errorCounts = const {},
    this.errorMessages = const {},
    this.painEvent,
    this.avgFps,
    this.ai,
    this.doctorComment,
  });

  final String id;
  final String assignmentId;
  final String exerciseId;
  final String exerciseName;
  final DateTime startedAt;
  final int durationSeconds;
  final int targetSets;
  final int targetReps; // tổng rep cần làm
  final int completedReps; // đạt biên độ
  final int correctReps; // đạt biên độ và đúng tư thế
  final int incompleteReps; // chưa đủ biên độ / giữ chưa đủ
  final double score; // 0-100
  final SessionStatus status;
  final List<RepRecord> reps;
  final Map<String, int> errorCounts;
  final Map<String, String> errorMessages; // id lỗi -> mô tả
  final PainEvent? painEvent;
  final double? avgFps;
  final AiAssessment? ai;
  final String? doctorComment;

  /// Bản rút gọn cho danh sách: bỏ chi tiết từng rep và thông tin đau.
  SessionResult toListItem() => SessionResult(
        id: id,
        assignmentId: assignmentId,
        exerciseId: exerciseId,
        exerciseName: exerciseName,
        startedAt: startedAt,
        durationSeconds: durationSeconds,
        targetSets: targetSets,
        targetReps: targetReps,
        completedReps: completedReps,
        correctReps: correctReps,
        incompleteReps: incompleteReps,
        score: score,
        status: status,
        doctorComment: doctorComment,
      );

  SessionResult copyWith({String? id, AiAssessment? ai, String? doctorComment}) =>
      SessionResult(
        id: id ?? this.id,
        assignmentId: assignmentId,
        exerciseId: exerciseId,
        exerciseName: exerciseName,
        startedAt: startedAt,
        durationSeconds: durationSeconds,
        targetSets: targetSets,
        targetReps: targetReps,
        completedReps: completedReps,
        correctReps: correctReps,
        incompleteReps: incompleteReps,
        score: score,
        status: status,
        reps: reps,
        errorCounts: errorCounts,
        errorMessages: errorMessages,
        painEvent: painEvent,
        avgFps: avgFps,
        ai: ai ?? this.ai,
        doctorComment: doctorComment ?? this.doctorComment,
      );

  factory SessionResult.fromJson(Map<String, dynamic> j) => SessionResult(
        id: j['id'].toString(),
        assignmentId: j['assignment_id'].toString(),
        exerciseId: j['exercise_id'].toString(),
        exerciseName: j['exercise_name'] as String,
        startedAt: DateTime.parse(j['started_at']),
        durationSeconds: (j['duration_seconds'] as num).toInt(),
        targetSets: (j['target_sets'] as num).toInt(),
        targetReps: (j['target_reps'] as num).toInt(),
        completedReps: (j['completed_reps'] as num).toInt(),
        correctReps: (j['correct_reps'] as num).toInt(),
        incompleteReps: (j['incomplete_reps'] as num?)?.toInt() ?? 0,
        score: (j['score'] as num).toDouble(),
        status: SessionStatus.values.byName(j['status'] as String),
        reps: (j['reps'] as List? ?? []).map((e) => RepRecord.fromJson(e)).toList(),
        errorCounts: (j['error_counts'] as Map? ?? {})
            .map((k, v) => MapEntry(k as String, (v as num).toInt())),
        errorMessages: (j['error_messages'] as Map? ?? {}).cast<String, String>(),
        painEvent: j['pain_event'] == null ? null : PainEvent.fromJson(j['pain_event']),
        avgFps: (j['avg_fps'] as num?)?.toDouble(),
        ai: j['ai_assessment'] == null ? null : AiAssessment.fromJson(j['ai_assessment']),
        doctorComment: j['doctor_comment'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'assignment_id': assignmentId,
        'exercise_id': exerciseId,
        'exercise_name': exerciseName,
        'started_at': startedAt.toIso8601String(),
        'duration_seconds': durationSeconds,
        'target_sets': targetSets,
        'target_reps': targetReps,
        'completed_reps': completedReps,
        'correct_reps': correctReps,
        'incomplete_reps': incompleteReps,
        'score': score,
        'status': status.name,
        'reps': reps.map((e) => e.toJson()).toList(),
        'error_counts': errorCounts,
        'error_messages': errorMessages,
        'pain_event': painEvent?.toJson(),
        'avg_fps': avgFps,
        'ai_assessment': ai?.toJson(),
        'doctor_comment': doctorComment,
      };
}

/// Chuỗi khung xương của buổi tập, gửi lên server cho model AI đánh giá.
/// Mỗi frame: t (ms) + 33 landmark × [x, y, z, likelihood], x/y chuẩn hóa 0-1.
class PoseRecording {
  PoseRecording({required this.imageWidth, required this.imageHeight});

  final int imageWidth;
  final int imageHeight;
  final List<int> timestampsMs = [];
  final List<List<double>> frames = [];

  bool get isEmpty => frames.isEmpty;

  Map<String, dynamic> toJson() => {
        'format': 'mlkit_blazepose_33',
        'image_width': imageWidth,
        'image_height': imageHeight,
        'timestamps_ms': timestampsMs,
        'frames': frames,
      };
}
