import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class TokenStore {
  TokenStore(this._secure, this._prefs);

  final FlutterSecureStorage _secure;
  final SharedPreferences _prefs;

  static const _accessKey = 'sekitar_access_token';
  static const _refreshKey = 'sekitar_refresh_token';
  static const _accountKey = 'sekitar_active_account';
  static const _deviceKey = 'sekitar_device_uuid';
  static const _sessionsKey = 'sekitar_saved_sessions';
  static const _pinKeyPrefix = 'sekitar_pin_hash_';
  static const _legacyPinKey = 'sekitar_pin_hash';

  static Future<TokenStore> create() async {
    final prefs = await SharedPreferences.getInstance();
    return TokenStore(const FlutterSecureStorage(), prefs);
  }

  Future<String?> readAccessToken() => _secure.read(key: _accessKey);
  Future<String?> readRefreshToken() => _secure.read(key: _refreshKey);

  Future<void> saveTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    // Write the refresh token first: if the process dies between the two
    // writes, the next launch can still refresh with the newer token.
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await _secure.write(key: _refreshKey, value: refreshToken);
    }
    await _secure.write(key: _accessKey, value: accessToken);
  }

  int? get activeAccountId {
    final value = _prefs.getInt(_accountKey);
    return value;
  }

  Future<void> saveActiveAccount(int? accountId) async {
    if (accountId == null) {
      await _prefs.remove(_accountKey);
    } else {
      await _prefs.setInt(_accountKey, accountId);
    }
  }

  String get deviceUuid {
    final existing = _prefs.getString(_deviceKey);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final generated = const Uuid().v4();
    _prefs.setString(_deviceKey, generated);
    return generated;
  }

  String _pinKey(int userId) => '$_pinKeyPrefix$userId';

  Future<String?> readPinHash(int userId) =>
      _secure.read(key: _pinKey(userId));
  Future<void> savePinHash(int userId, String value) =>
      _secure.write(key: _pinKey(userId), value: value);
  Future<void> deletePinHash(int userId) =>
      _secure.delete(key: _pinKey(userId));

  Future<String?> readLegacyPinHash() => _secure.read(key: _legacyPinKey);
  Future<void> deleteLegacyPinHash() => _secure.delete(key: _legacyPinKey);

  Future<String?> readSavedSessions() => _secure.read(key: _sessionsKey);

  Future<void> writeSavedSessions(String json) =>
      _secure.write(key: _sessionsKey, value: json);

  Future<void> clear() async {
    await _secure.delete(key: _accessKey);
    await _secure.delete(key: _refreshKey);
    await _prefs.remove(_accountKey);
  }
}
