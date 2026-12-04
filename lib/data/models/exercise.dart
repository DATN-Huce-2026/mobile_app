/// Bài tập (`GET /api/exercises`). Mã bài khớp nhãn của model AI (ELK, RTK...).
class Exercise {
  const Exercise({
    required this.id,
    required this.code,
    required this.name,
    this.description,
    this.guideUrl,
    this.guideImageUrl,
    this.guideVideoUrl,
    this.commonErrors = const {},
  });

  final int id;
  final String code;
  final String name;
  final String? description;
  final String? guideUrl; // link ngoài do admin nhập
  final String? guideImageUrl; // ảnh hướng dẫn admin upload (đường dẫn tương đối, không cần token)
  final String? guideVideoUrl; // video hướng dẫn admin upload
  final Map<String, String> commonErrors; // Error1..3 → mô tả lỗi hay gặp

  /// Link ngoài là file video phát được ngay trong app.
  bool get hasPlayableGuideUrl {
    final u = guideUrl?.toLowerCase() ?? '';
    return u.startsWith('http') &&
        (u.endsWith('.mp4') || u.endsWith('.webm') || u.endsWith('.mov') || u.endsWith('.m3u8'));
  }

  factory Exercise.fromJson(Map<String, dynamic> j) => Exercise(
    id: (j['id'] as num).toInt(),
    code: (j['code'] as String).toUpperCase(),
    name: j['name'] as String,
    description: (j['description'] as String?)?.trim(),
    guideUrl: _blankToNull(j['guide_url']),
    guideImageUrl: _blankToNull(j['guide_image_url']),
    guideVideoUrl: _blankToNull(j['guide_video_url']),
    commonErrors: {
      for (final e in ((j['common_errors'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}',
    },
  );
}

String? _blankToNull(Object? v) {
  final s = (v as String?)?.trim();
  return s == null || s.isEmpty ? null : s;
}
