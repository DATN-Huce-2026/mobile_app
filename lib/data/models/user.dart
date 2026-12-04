/// Người dùng đang đăng nhập (`GET /api/auth/me`).
class AppUser {
  const AppUser({
    required this.id,
    required this.username,
    required this.fullName,
    required this.role,
    required this.isActive,
    this.createdAt,
  });

  final int id;
  final String username;
  final String fullName;
  final String role; // patient | doctor | admin
  final bool isActive;
  final DateTime? createdAt;

  bool get isPatient => role == 'patient';

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
    id: (j['id'] as num).toInt(),
    username: j['username'] as String,
    fullName: j['full_name'] as String,
    role: j['role'] as String,
    isActive: j['is_active'] as bool? ?? true,
    createdAt: j['created_at'] == null ? null : DateTime.parse(j['created_at']).toLocal(),
  );
}
