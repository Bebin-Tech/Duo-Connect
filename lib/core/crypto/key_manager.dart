import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Secure hardware-backed Key Manager for DuoConnect
class KeyManager {
  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
      resetOnError: false,
    ),
  );

  static const String _keyBiometricEnabled = 'dc_biometric_enabled';
  static const String _keyAppLockPin = 'dc_app_lock_pin';
  static const String _keySavedEmail = 'dc_saved_email';
  static const String _keySavedPassword = 'dc_saved_password';
  static const String _keySafetyNumber = 'dc_safety_number';

  static Future<String?> readSecret(String key) => _storage.read(key: key);
  static Future<void> writeSecret(String key, String value) =>
      _storage.write(key: key, value: value);
  static Future<void> removeSecret(String key) => _storage.delete(key: key);

  static Future<void> saveBiometricEnabled(bool enabled) async {
    await _storage.write(key: _keyBiometricEnabled, value: enabled.toString());
  }

  static Future<bool> isBiometricEnabled() async {
    final val = await _storage.read(key: _keyBiometricEnabled);
    return val == 'true';
  }

  static Future<void> saveCredentials(String email, String password) async {
    await _storage.write(key: _keySavedEmail, value: email);
    await _storage.write(key: _keySavedPassword, value: password);
  }

  static Future<Map<String, String?>> getSavedCredentials() async {
    final email = await _storage.read(key: _keySavedEmail);
    final password = await _storage.read(key: _keySavedPassword);
    return {'email': email, 'password': password};
  }

  static Future<void> clearSavedCredentials() async {
    await _storage.delete(key: _keySavedEmail);
    await _storage.delete(key: _keySavedPassword);
  }

  static Future<void> saveSafetyNumber(String number) async {
    await _storage.write(key: _keySafetyNumber, value: number);
  }

  static Future<String?> getSafetyNumber() async {
    return await _storage.read(key: _keySafetyNumber);
  }

  static Future<void> setAppLockPin(String pin) async {
    await _storage.write(key: _keyAppLockPin, value: pin);
  }

  static Future<String?> getAppLockPin() async {
    return await _storage.read(key: _keyAppLockPin);
  }
}
