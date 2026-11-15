/// Cấu hình build, truyền qua --dart-define.
///
/// flutter run --dart-define=USE_MOCK=false --dart-define=API_BASE_URL=http://10.0.2.2:8000/api
class AppConfig {
  AppConfig._();

  static const bool useMock = bool.fromEnvironment('USE_MOCK', defaultValue: true);
  static const String apiBaseUrl =
      String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:8000/api');

  // Ngưỡng AI
  static const double minLandmarkLikelihood = 0.5;
  static const double angleSmoothing = 0.6; // EMA alpha
  static const Duration ttsCooldown = Duration(seconds: 4);
  static const int calibrationStableMs = 1500;
}
