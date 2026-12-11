import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import 'app_config.dart';

/// Địa chỉ backend đang dùng: mặc định lấy lúc build, người dùng có thể đổi ở màn đăng nhập
/// (IP máy chủ thuê có thể đổi sau mỗi lần bật lại).
class ServerConfig {
  ServerConfig._();

  static const _key = 'server_url';
  static String _current = AppConfig.apiBaseUrl;

  static String get current => _current;
  static String get host => Uri.tryParse(_current)?.host ?? '';
  static bool get isDefault => _current == AppConfig.apiBaseUrl;

  static Future<void> load() async {
    final saved = (await SharedPreferences.getInstance()).getString(_key);
    if (saved != null && normalize(saved) != null) _current = saved;
  }

  /// Lưu địa chỉ mới; null = quay về mặc định.
  static Future<void> save(String? url) async {
    final prefs = await SharedPreferences.getInstance();
    if (url == null) {
      _current = AppConfig.apiBaseUrl;
      await prefs.remove(_key);
    } else {
      _current = url;
      await prefs.setString(_key, url);
    }
  }

  /// Chuẩn hoá "1.2.3.4:8001" → "http://1.2.3.4:8001"; trả null nếu không hợp lệ.
  static String? normalize(String input) {
    var s = input.trim();
    if (s.isEmpty) return null;
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'http://$s';
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    final uri = Uri.tryParse(s);
    if (uri == null || uri.host.isEmpty) return null;
    return s;
  }
}

/// Máy chủ thuê có thể dùng chứng chỉ HTTPS tự ký: chỉ chấp nhận cho đúng host backend,
/// các host khác vẫn kiểm tra chứng chỉ bình thường. Áp dụng cho cả Dio và Image.network.
class ServerCertOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => super.createHttpClient(context)
    ..badCertificateCallback = (cert, host, port) => host == ServerConfig.host;
}
