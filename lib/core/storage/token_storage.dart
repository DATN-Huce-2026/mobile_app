import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Nơi lưu cặp access token / refresh token.
abstract class TokenStorage {
  Future<String?> read(); // access token
  Future<String?> readRefresh();
  Future<void> write(String access, {String? refresh});
  Future<void> clear();
}

/// Lưu token trong Keystore (Android) / Keychain (iOS).
class SecureTokenStorage implements TokenStorage {
  static const _access = 'access_token';
  static const _refresh = 'refresh_token';
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read() => _storage.read(key: _access);
  @override
  Future<String?> readRefresh() => _storage.read(key: _refresh);
  @override
  Future<void> write(String access, {String? refresh}) async {
    await _storage.write(key: _access, value: access);
    if (refresh != null) await _storage.write(key: _refresh, value: refresh);
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _access);
    await _storage.delete(key: _refresh);
  }
}

/// Lưu trong bộ nhớ (dùng cho test).
class MemoryTokenStorage implements TokenStorage {
  String? _access, _refresh;
  @override
  Future<String?> read() async => _access;
  @override
  Future<String?> readRefresh() async => _refresh;
  @override
  Future<void> write(String access, {String? refresh}) async {
    _access = access;
    if (refresh != null) _refresh = refresh;
  }

  @override
  Future<void> clear() async => _access = _refresh = null;
}
