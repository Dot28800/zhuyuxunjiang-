
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
final tokenStorageProvider = Provider((ref) => TokenStorage());
class TokenStorage {
  final _storage = const FlutterSecureStorage();
  final _tokenKey = 'auth_token';
  final _userKey = 'user_id';
  final _themeKey = 'theme_index';
  Future<void> saveToken(String token) async {
    await _storage.write(key: _tokenKey, value: token);
  }

  Future<String?> getToken() async {
    return await _storage.read(key: _tokenKey);
  }

  Future<void> saveUserId(int userId) async {
    await _storage.write(key: _userKey, value: userId.toString());
  }

  Future<String?> getUserId() async {
    return await _storage.read(key: _userKey);
  }

  Future<void> deleteToken() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _userKey);
  }

  // [新增] 保存主题索引
  Future<void> saveThemeIndex(int index) async {
    await _storage.write(key: _themeKey, value: index.toString());
  }

  // [新增] 读取主题索引
  Future<int?> getThemeIndex() async {
    final s = await _storage.read(key: _themeKey);
    return s != null ? int.tryParse(s) : null;
  }
}
