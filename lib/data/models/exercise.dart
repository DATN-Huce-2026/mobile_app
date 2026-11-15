/// Góc đo trên khung xương. Tên landmark theo PoseLandmarkType của ML Kit
/// (vd. leftShoulder). Nếu [c] null thì đo góc giữa đoạn a→b và trục dọc.
class AngleSpec {
  const AngleSpec({required this.a, required this.b, this.c});

  final String a;
  final String b;
  final String? c;

  List<String> get landmarks => [a, b, ?c];

  factory AngleSpec.fromJson(Map<String, dynamic> j) =>
      AngleSpec(a: j['a'] as String, b: j['b'] as String, c: j['c'] as String?);

  Map<String, dynamic> toJson() => {'a': a, 'b': b, 'c': c};
}

/// Ràng buộc tư thế: góc phải nằm trong [min, max], sai thì báo [message].
class FormRule {
  const FormRule({
    required this.id,
    required this.message,
    required this.angles,
    this.min,
    this.max,
  });

  final String id;
  final String message;
  final List<AngleSpec> angles; // mỗi góc kiểm tra độc lập (vd. trái + phải)
  final double? min;
  final double? max;

  factory FormRule.fromJson(Map<String, dynamic> j) => FormRule(
        id: j['id'] as String,
        message: j['message'] as String,
        angles: (j['angles'] as List).map((e) => AngleSpec.fromJson(e)).toList(),
        min: (j['min'] as num?)?.toDouble(),
        max: (j['max'] as num?)?.toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'message': message,
        'angles': angles.map((e) => e.toJson()).toList(),
        'min': min,
        'max': max,
      };
}

enum CameraView { front, side }

/// Cấu hình biên độ khớp chuẩn do bác sĩ thiết lập trên web admin.
class MotionConfig {
  const MotionConfig({
    required this.primary,
    required this.startAngle,
    required this.targetAngle,
    this.formRules = const [],
    this.cameraView = CameraView.front,
    this.requiredLandmarks = const [],
  });

  /// Góc dùng để đếm rep; nhiều góc thì lấy trung bình (vd. 2 tay).
  final List<AngleSpec> primary;
  final double startAngle; // tư thế nghỉ
  final double targetAngle; // biên độ cần đạt
  final List<FormRule> formRules;
  final CameraView cameraView;
  final List<String> requiredLandmarks;

  Set<String> get allLandmarks => {
        ...requiredLandmarks,
        for (final a in primary) ...a.landmarks,
        for (final r in formRules)
          for (final a in r.angles) ...a.landmarks,
      };

  factory MotionConfig.fromJson(Map<String, dynamic> j) => MotionConfig(
        primary: (j['primary'] as List).map((e) => AngleSpec.fromJson(e)).toList(),
        startAngle: (j['start_angle'] as num).toDouble(),
        targetAngle: (j['target_angle'] as num).toDouble(),
        formRules:
            (j['form_rules'] as List? ?? []).map((e) => FormRule.fromJson(e)).toList(),
        cameraView: CameraView.values.byName(j['camera_view'] as String? ?? 'front'),
        requiredLandmarks: (j['required_landmarks'] as List?)?.cast<String>() ?? const [],
      );

  Map<String, dynamic> toJson() => {
        'primary': primary.map((e) => e.toJson()).toList(),
        'start_angle': startAngle,
        'target_angle': targetAngle,
        'form_rules': formRules.map((e) => e.toJson()).toList(),
        'camera_view': cameraView.name,
        'required_landmarks': requiredLandmarks,
      };
}

class Exercise {
  const Exercise({
    required this.id,
    required this.code,
    required this.name,
    required this.bodyRegion,
    required this.description,
    required this.steps,
    required this.motion,
    this.videoUrl,
    this.thumbnailUrl,
    this.cautions = const [],
  });

  final String id;
  final String code; // mã bài khớp với model AI (vd. CTK, ELK, RTK)
  final String name;
  final String bodyRegion;
  final String description;
  final List<String> steps;
  final List<String> cautions;
  final String? videoUrl;
  final String? thumbnailUrl;
  final MotionConfig motion;

  factory Exercise.fromJson(Map<String, dynamic> j) => Exercise(
        id: j['id'].toString(),
        code: j['code'] as String,
        name: j['name'] as String,
        bodyRegion: j['body_region'] as String? ?? '',
        description: j['description'] as String? ?? '',
        steps: (j['steps'] as List?)?.cast<String>() ?? const [],
        cautions: (j['cautions'] as List?)?.cast<String>() ?? const [],
        videoUrl: j['video_url'] as String?,
        thumbnailUrl: j['thumbnail_url'] as String?,
        motion: MotionConfig.fromJson(j['motion'] as Map<String, dynamic>),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'name': name,
        'body_region': bodyRegion,
        'description': description,
        'steps': steps,
        'cautions': cautions,
        'video_url': videoUrl,
        'thumbnail_url': thumbnailUrl,
        'motion': motion.toJson(),
      };
}
