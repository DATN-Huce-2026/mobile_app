/// Bài tập (`GET /api/exercises`). Mã bài khớp nhãn của model AI (ELK, RTK...).
class Exercise {
  const Exercise({
    required this.id,
    required this.code,
    required this.name,
    this.description,
    this.guideUrl,
  });

  final int id;
  final String code;
  final String name;
  final String? description;
  final String? guideUrl; // link video / ảnh hướng dẫn do bác sĩ nhập

  /// Link hướng dẫn là file video phát được ngay trong app.
  bool get hasPlayableVideo {
    final u = guideUrl?.toLowerCase() ?? '';
    return u.startsWith('http') &&
        (u.endsWith('.mp4') || u.endsWith('.webm') || u.endsWith('.mov') || u.endsWith('.m3u8'));
  }

  factory Exercise.fromJson(Map<String, dynamic> j) => Exercise(
    id: (j['id'] as num).toInt(),
    code: (j['code'] as String).toUpperCase(),
    name: j['name'] as String,
    description: (j['description'] as String?)?.trim(),
    guideUrl: (j['guide_url'] as String?)?.trim(),
  );
}
