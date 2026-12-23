import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Wrapper over FlutterSecureStorage for sensitive local secrets
/// (e.g., active session token, device identifier).
class SecureStorageService {
  SecureStorageService({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;

  static const String _keyDeviceId = 'retail_pos_device_id';
  static const String _keyActiveSessionId = 'retail_pos_active_session_id';

  Future<String?> getDeviceId() => _storage.read(key: _keyDeviceId);

  Future<void> saveDeviceId(String deviceId) =>
      _storage.write(key: _keyDeviceId, value: deviceId);

  Future<String?> getActiveSessionId() =>
      _storage.read(key: _keyActiveSessionId);

  Future<void> saveActiveSessionId(String sessionId) =>
      _storage.write(key: _keyActiveSessionId, value: sessionId);

  Future<void> clearActiveSessionId() =>
      _storage.delete(key: _keyActiveSessionId);
}
