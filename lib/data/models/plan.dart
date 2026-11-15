import 'exercise.dart';

/// Một bài tập trong đơn, kèm liều lượng bác sĩ chỉ định.
class AssignedExercise {
  const AssignedExercise({
    required this.id,
    required this.exercise,
    required this.sets,
    required this.reps,
    this.holdSeconds = 0,
    this.restSeconds = 30,
    this.weekdays = const [1, 2, 3, 4, 5, 6, 7],
    this.timesPerDay = 1,
    this.doctorNote,
  });

  final String id;
  final Exercise exercise;
  final int sets;
  final int reps;
  final int holdSeconds; // giữ ở biên độ đích
  final int restSeconds; // nghỉ giữa các set
  final List<int> weekdays; // 1 = Thứ 2 ... 7 = CN
  final int timesPerDay;
  final String? doctorNote;

  int get totalReps => sets * reps;

  factory AssignedExercise.fromJson(Map<String, dynamic> j) => AssignedExercise(
        id: j['id'].toString(),
        exercise: Exercise.fromJson(j['exercise'] as Map<String, dynamic>),
        sets: (j['sets'] as num).toInt(),
        reps: (j['reps'] as num).toInt(),
        holdSeconds: (j['hold_seconds'] as num?)?.toInt() ?? 0,
        restSeconds: (j['rest_seconds'] as num?)?.toInt() ?? 30,
        weekdays: (j['weekdays'] as List?)?.cast<int>() ?? const [1, 2, 3, 4, 5, 6, 7],
        timesPerDay: (j['times_per_day'] as num?)?.toInt() ?? 1,
        doctorNote: j['doctor_note'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'exercise': exercise.toJson(),
        'sets': sets,
        'reps': reps,
        'hold_seconds': holdSeconds,
        'rest_seconds': restSeconds,
        'weekdays': weekdays,
        'times_per_day': timesPerDay,
        'doctor_note': doctorNote,
      };
}

/// Lộ trình điều trị (một giai đoạn) bác sĩ kê cho bệnh nhân.
class TreatmentPlan {
  const TreatmentPlan({
    required this.id,
    required this.title,
    required this.diagnosis,
    required this.phase,
    required this.startDate,
    required this.endDate,
    required this.doctorName,
    required this.items,
    this.reminderHour = 8,
    this.reminderMinute = 0,
    this.goals = '',
  });

  final String id;
  final String title;
  final String diagnosis;
  final String phase; // giai đoạn điều trị
  final DateTime startDate;
  final DateTime endDate;
  final String doctorName;
  final List<AssignedExercise> items;
  final int reminderHour;
  final int reminderMinute;
  final String goals;

  bool isActiveOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return !d.isBefore(DateTime(startDate.year, startDate.month, startDate.day)) &&
        !d.isAfter(DateTime(endDate.year, endDate.month, endDate.day));
  }

  /// Bài cần tập trong ngày [day].
  List<AssignedExercise> itemsOn(DateTime day) =>
      isActiveOn(day) ? items.where((e) => e.weekdays.contains(day.weekday)).toList() : [];

  factory TreatmentPlan.fromJson(Map<String, dynamic> j) => TreatmentPlan(
        id: j['id'].toString(),
        title: j['title'] as String,
        diagnosis: j['diagnosis'] as String? ?? '',
        phase: j['phase'] as String? ?? '',
        startDate: DateTime.parse(j['start_date']),
        endDate: DateTime.parse(j['end_date']),
        doctorName: j['doctor_name'] as String? ?? '',
        items: (j['items'] as List).map((e) => AssignedExercise.fromJson(e)).toList(),
        reminderHour: (j['reminder_hour'] as num?)?.toInt() ?? 8,
        reminderMinute: (j['reminder_minute'] as num?)?.toInt() ?? 0,
        goals: j['goals'] as String? ?? '',
      );
}
