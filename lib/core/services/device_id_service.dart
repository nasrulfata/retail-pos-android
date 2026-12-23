import 'package:retail_pos/core/security/secure_storage_service.dart';
import 'package:retail_pos/core/utils/formatters.dart';

class DeviceIdService {
  DeviceIdService(this._secureStorage);

  final SecureStorageService _secureStorage;
  String? _cachedDeviceId;

  Future<String> getOrCreateDeviceId() async {
    if (_cachedDeviceId != null) return _cachedDeviceId!;
    try {
      final existing = await _secureStorage.getDeviceId();
      if (existing != null && existing.isNotEmpty) {
        _cachedDeviceId = existing;
        return existing;
      }
      final generated = AppUuid.generate();
      await _secureStorage.saveDeviceId(generated);
      _cachedDeviceId = generated;
      return generated;
    } catch (_) {
      _cachedDeviceId ??= AppUuid.generate();
      return _cachedDeviceId!;
    }
  }
}
