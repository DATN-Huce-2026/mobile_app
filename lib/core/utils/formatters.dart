import 'package:intl/intl.dart';

final _date = DateFormat('dd/MM/yyyy');
final _dateTime = DateFormat('HH:mm dd/MM/yyyy');
final _shortDate = DateFormat('dd/MM');

String fmtDate(DateTime d) => _date.format(d);
String fmtDateTime(DateTime d) => _dateTime.format(d);
String fmtShortDate(DateTime d) => _shortDate.format(d);

String fmtDuration(int seconds) {
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

/// Thời gian tương đối: "Vừa xong", "5 phút trước", "Hôm qua 08:30", ngày đầy đủ.
String fmtRelative(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final diff = n.difference(d);
  if (diff.inMinutes < 1) return 'Vừa xong';
  if (diff.inMinutes < 60) return '${diff.inMinutes} phút trước';
  if (sameDay(d, n)) return '${diff.inHours} giờ trước';
  if (sameDay(d, n.subtract(const Duration(days: 1)))) {
    return 'Hôm qua ${DateFormat.Hm().format(d)}';
  }
  // Đếm theo ngày lịch để khớp tiêu đề nhóm ngày (không theo số giờ trôi qua)
  final days = dateOnly(n).difference(dateOnly(d)).inDays;
  if (days < 7) return '$days ngày trước';
  return fmtDateTime(d);
}

const weekdayNames = {1: 'T2', 2: 'T3', 3: 'T4', 4: 'T5', 5: 'T6', 6: 'T7', 7: 'CN'};

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
