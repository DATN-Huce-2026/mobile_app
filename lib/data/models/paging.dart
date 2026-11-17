import 'session.dart';

/// Một trang dữ liệu theo con trỏ (cursor/keyset pagination).
///
/// Khác phân trang theo số trang (offset): khi có buổi tập mới chen vào đầu
/// danh sách, trang sau không bị lặp hay sót, và server truy vấn nhanh nhờ index
/// (WHERE (started_at, id) < cursor) thay vì OFFSET ngày càng lớn.
class PagedResult<T> {
  const PagedResult({required this.items, required this.total, this.nextCursor});

  final List<T> items;
  final int total; // tổng số bản ghi khớp bộ lọc (để hiển thị)
  final String? nextCursor; // null = hết dữ liệu

  bool get hasMore => nextCursor != null;
}

/// Con trỏ = thời điểm + id của bản ghi cuối trang (id để phân định khi trùng giờ).
/// Dùng chung cho mọi danh sách sắp xếp mới → cũ (buổi tập, thông báo).
class TimeCursor {
  const TimeCursor(this.at, this.id);
  final DateTime at;
  final String id;

  String encode() => '${at.toIso8601String()}|$id';

  static TimeCursor? decode(String? s) {
    if (s == null) return null;
    final i = s.lastIndexOf('|');
    return TimeCursor(DateTime.parse(s.substring(0, i)), s.substring(i + 1));
  }

  /// Bản ghi ([time], [itemId]) nằm sau con trỏ theo thứ tự mới → cũ.
  bool precedes(DateTime time, String itemId) {
    final c = time.compareTo(at);
    return c < 0 || (c == 0 && itemId.compareTo(id) < 0);
  }

  /// So sánh mới → cũ, trùng giờ thì theo id (cùng thứ tự với con trỏ).
  static int newestFirst(DateTime aTime, String aId, DateTime bTime, String bId) {
    final c = bTime.compareTo(aTime);
    return c != 0 ? c : bId.compareTo(aId);
  }
}

/// Bộ lọc buổi tập. Dùng làm key cho provider family nên cần == và hashCode.
class SessionQuery {
  const SessionQuery({this.from, this.to, this.exerciseId});

  final DateTime? from; // tính từ đầu ngày
  final DateTime? to; // tính đến hết ngày
  final String? exerciseId;

  Map<String, dynamic> toParams() => {
        if (from != null) 'from': _ymd(from!),
        if (to != null) 'to': _ymd(to!),
        if (exerciseId != null) 'exercise_id': exerciseId,
      };

  bool matches(SessionResult s) {
    final d = DateTime(s.startedAt.year, s.startedAt.month, s.startedAt.day);
    if (from != null && d.isBefore(DateTime(from!.year, from!.month, from!.day))) return false;
    if (to != null && d.isAfter(DateTime(to!.year, to!.month, to!.day))) return false;
    return exerciseId == null || s.exerciseId == exerciseId;
  }

  static String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is SessionQuery &&
      other.from == from &&
      other.to == to &&
      other.exerciseId == exerciseId;

  @override
  int get hashCode => Object.hash(from, to, exerciseId);
}

/// Mức gộp số liệu cho biểu đồ: khoảng càng dài thì gộp càng thô,
/// để số điểm luôn ở mức vài chục dù lịch sử có hàng nghìn buổi.
enum StatBucket { day, week, month }

extension StatBucketX on StatBucket {
  String get label => switch (this) {
        StatBucket.day => 'ngày',
        StatBucket.week => 'tuần',
        StatBucket.month => 'tháng',
      };

  /// Đầu khoảng chứa [d] (tuần bắt đầu từ thứ Hai).
  DateTime startOf(DateTime d) => switch (this) {
        StatBucket.day => DateTime(d.year, d.month, d.day),
        StatBucket.week => DateTime(d.year, d.month, d.day - (d.weekday - 1)),
        StatBucket.month => DateTime(d.year, d.month),
      };

  /// Số khoảng từ [from] đến [d] (trục X của biểu đồ).
  int offset(DateTime from, DateTime d) => switch (this) {
        StatBucket.day => startOf(d).difference(startOf(from)).inDays,
        StatBucket.week => startOf(d).difference(startOf(from)).inDays ~/ 7,
        StatBucket.month => (d.year - from.year) * 12 + d.month - from.month,
      };
}

/// Chọn mức gộp theo độ dài khoảng lọc.
StatBucket bucketFor(SessionQuery q) {
  if (q.from == null) return StatBucket.month; // toàn bộ lịch sử
  final days = (q.to ?? DateTime.now()).difference(q.from!).inDays;
  if (days <= 120) return StatBucket.day;
  if (days <= 366) return StatBucket.week;
  return StatBucket.month;
}

/// Số buổi tập trong một tháng (danh mục để nhảy nhanh tới tháng cũ).
class MonthCount {
  const MonthCount(this.month, this.count);
  final DateTime month; // ngày 1 của tháng
  final int count;

  factory MonthCount.fromJson(Map<String, dynamic> j) =>
      MonthCount(DateTime.parse('${j['month']}-01'), (j['count'] as num).toInt());
}

/// Số liệu một khoảng (ngày / tuần / tháng tuỳ [ProgressSummary.bucket]).
class DailyStat {
  const DailyStat({
    required this.date,
    required this.sessions,
    required this.avgScore,
    required this.completedReps,
    required this.correctReps,
  });

  final DateTime date;
  final int sessions;
  final double avgScore;
  final int completedReps;
  final int correctReps;

  factory DailyStat.fromJson(Map<String, dynamic> j) => DailyStat(
        date: DateTime.parse(j['date']),
        sessions: (j['sessions'] as num).toInt(),
        avgScore: (j['avg_score'] as num).toDouble(),
        completedReps: (j['completed_reps'] as num).toInt(),
        correctReps: (j['correct_reps'] as num).toInt(),
      );
}

/// Thống kê tổng hợp do server tính sẵn, app không cần tải từng buổi.
class ProgressSummary {
  const ProgressSummary({
    required this.totalSessions,
    required this.avgScore,
    required this.totalReps,
    required this.painStops,
    required this.streakDays,
    required this.daily,
    required this.exercises,
    this.lastSessionAt,
    this.bucket = StatBucket.day,
  });

  final StatBucket bucket; // mức gộp của [daily]

  final int totalSessions;
  final double avgScore;
  final int totalReps;
  final int painStops;
  final int streakDays; // số ngày tập liên tiếp tính đến hôm nay
  final DateTime? lastSessionAt;
  final List<DailyStat> daily;
  final Map<String, String> exercises; // id -> tên, cho bộ lọc

  factory ProgressSummary.fromJson(Map<String, dynamic> j) => ProgressSummary(
        totalSessions: (j['total_sessions'] as num).toInt(),
        avgScore: (j['avg_score'] as num).toDouble(),
        totalReps: (j['total_reps'] as num).toInt(),
        painStops: (j['pain_stops'] as num).toInt(),
        streakDays: (j['streak_days'] as num).toInt(),
        lastSessionAt:
            j['last_session_at'] == null ? null : DateTime.parse(j['last_session_at']),
        daily: (j['daily'] as List).map((e) => DailyStat.fromJson(e)).toList(),
        exercises: (j['exercises'] as Map? ?? {}).cast<String, String>(),
        bucket: StatBucket.values.byName(j['bucket'] as String? ?? 'day'),
      );
}
