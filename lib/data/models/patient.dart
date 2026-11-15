class Patient {
  const Patient({
    required this.id,
    required this.fullName,
    required this.phone,
    this.dateOfBirth,
    this.gender,
    this.doctorName,
    this.diagnosis,
    this.avatarUrl,
  });

  final String id;
  final String fullName;
  final String phone;
  final DateTime? dateOfBirth;
  final String? gender;
  final String? doctorName;
  final String? diagnosis;

  /// URL ảnh (REST) hoặc đường dẫn file trên máy (mock).
  final String? avatarUrl;

  /// Tuổi tính theo ngày sinh.
  int? get age {
    final d = dateOfBirth;
    if (d == null) return null;
    final now = DateTime.now();
    final hadBirthday = now.month > d.month || (now.month == d.month && now.day >= d.day);
    return now.year - d.year - (hadBirthday ? 0 : 1);
  }

  /// [clearAvatar] = true để xoá ảnh đại diện.
  Patient copyWith({String? avatarUrl, bool clearAvatar = false}) => Patient(
        id: id,
        fullName: fullName,
        phone: phone,
        dateOfBirth: dateOfBirth,
        gender: gender,
        doctorName: doctorName,
        diagnosis: diagnosis,
        avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
      );

  factory Patient.fromJson(Map<String, dynamic> j) => Patient(
        id: j['id'].toString(),
        fullName: j['full_name'] as String,
        phone: j['phone'] as String,
        dateOfBirth: j['date_of_birth'] == null ? null : DateTime.parse(j['date_of_birth']),
        gender: j['gender'] as String?,
        doctorName: j['doctor_name'] as String?,
        diagnosis: j['diagnosis'] as String?,
        avatarUrl: j['avatar_url'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'full_name': fullName,
        'phone': phone,
        'date_of_birth': dateOfBirth?.toIso8601String(),
        'gender': gender,
        'doctor_name': doctorName,
        'diagnosis': diagnosis,
        'avatar_url': avatarUrl,
      };
}

/// Hồ sơ sức khỏe ban đầu do bệnh nhân khai báo.
class HealthProfile {
  const HealthProfile({
    this.heightCm,
    this.weightKg,
    this.painLevel = 0,
    this.painAreas = const [],
    this.conditions = '',
    this.injuryHistory = '',
    this.surgeries = '',
    this.medications = '',
    this.notes = '',
    this.consentVideoStorage = false,
    this.updatedAt,
  });

  final double? heightCm;
  final double? weightKg;
  final int painLevel; // 0-10
  final List<String> painAreas;
  final String conditions;
  final String injuryHistory;
  final String surgeries;
  final String medications;
  final String notes;

  /// Đồng ý lưu video (đã làm mờ mặt) lên máy chủ.
  final bool consentVideoStorage;
  final DateTime? updatedAt;

  HealthProfile copyWith({
    double? heightCm,
    double? weightKg,
    int? painLevel,
    List<String>? painAreas,
    String? conditions,
    String? injuryHistory,
    String? surgeries,
    String? medications,
    String? notes,
    bool? consentVideoStorage,
    DateTime? updatedAt,
  }) =>
      HealthProfile(
        heightCm: heightCm ?? this.heightCm,
        weightKg: weightKg ?? this.weightKg,
        painLevel: painLevel ?? this.painLevel,
        painAreas: painAreas ?? this.painAreas,
        conditions: conditions ?? this.conditions,
        injuryHistory: injuryHistory ?? this.injuryHistory,
        surgeries: surgeries ?? this.surgeries,
        medications: medications ?? this.medications,
        notes: notes ?? this.notes,
        consentVideoStorage: consentVideoStorage ?? this.consentVideoStorage,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  factory HealthProfile.fromJson(Map<String, dynamic> j) => HealthProfile(
        heightCm: (j['height_cm'] as num?)?.toDouble(),
        weightKg: (j['weight_kg'] as num?)?.toDouble(),
        painLevel: (j['pain_level'] as num?)?.toInt() ?? 0,
        painAreas: (j['pain_areas'] as List?)?.cast<String>() ?? const [],
        conditions: j['conditions'] as String? ?? '',
        injuryHistory: j['injury_history'] as String? ?? '',
        surgeries: j['surgeries'] as String? ?? '',
        medications: j['medications'] as String? ?? '',
        notes: j['notes'] as String? ?? '',
        consentVideoStorage: j['consent_video_storage'] as bool? ?? false,
        updatedAt: j['updated_at'] == null ? null : DateTime.parse(j['updated_at']),
      );

  Map<String, dynamic> toJson() => {
        'height_cm': heightCm,
        'weight_kg': weightKg,
        'pain_level': painLevel,
        'pain_areas': painAreas,
        'conditions': conditions,
        'injury_history': injuryHistory,
        'surgeries': surgeries,
        'medications': medications,
        'notes': notes,
        'consent_video_storage': consentVideoStorage,
        'updated_at': updatedAt?.toIso8601String(),
      };
}

class AuthSession {
  const AuthSession({required this.token, required this.patient});
  final String token;
  final Patient patient;
}
