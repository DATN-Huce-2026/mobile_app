/// Cấu hình build, truyền qua --dart-define.
///
/// flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8001
class AppConfig {
  AppConfig._();

  /// Địa chỉ backend mặc định. Emulator: 10.0.2.2; máy thật: IP LAN hoặc máy chủ thuê.
  /// Người dùng đổi được ở màn đăng nhập (xem ServerConfig).
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8001',
  );

  // Ngưỡng nhận diện tư thế trên máy
  static const double minLandmarkLikelihood = 0.5; // = AI_MIN_VISIBILITY của backend
  static const int calibrationStableMs = 1500;

  // Giới hạn của backend cho một lần tập / video
  static const double minAttemptSeconds = 3.0;
  static const double maxAttemptSeconds = 60.0;
  static const int maxVideoMb = 100;
  static const int maxVideoSeconds = 300; // server chỉ đọc 300 giây đầu, video có thể nhiều lần tập
}
