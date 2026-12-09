import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../platform/app_target.dart';

/// Where the device token lives: the system keychain (Windows Credential
/// Manager, the GNOME keyring through libsecret, the iOS Keychain). With it
/// the key of an encrypted account (`Vault.encode()`).
abstract interface class TokenStore {
  Future<String?> read();
  Future<void> write(String token);

  /// Deletes the token and the vault.
  Future<void> delete();

  Future<String?> readVault();
  Future<void> writeVault(String vault);
  Future<void> deleteVault();
}

class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _key = 'taskwise_device_token';
  static const _vaultKey = 'taskwise_vault';

  /// iOS: readable after the first unlock since the phone started, so
  /// background sync works while the phone is locked. The keychain matches
  /// on this attribute, so tokens saved before M7 (readable only while
  /// unlocked) are moved over by [read].
  static const _ios = IOSOptions(
    accessibility: KeychainAccessibility.first_unlock,
  );

  /// How tokens were stored before M7.
  static const _iosBefore = IOSOptions();

  @override
  Future<String?> read() async {
    final token = await _storage.read(key: _key, iOptions: _ios);
    if (token != null || appTarget != AppTarget.ios) return token;
    final old = await _storage.read(key: _key, iOptions: _iosBefore);
    if (old != null) {
      await _storage.write(key: _key, value: old, iOptions: _ios);
      await _storage.delete(key: _key, iOptions: _iosBefore);
    }
    return old;
  }

  @override
  Future<void> write(String token) =>
      _storage.write(key: _key, value: token, iOptions: _ios);

  @override
  Future<void> delete() async {
    await deleteVault();
    await _storage.delete(key: _key, iOptions: _ios);
    if (appTarget == AppTarget.ios) {
      await _storage.delete(key: _key, iOptions: _iosBefore);
    }
  }

  @override
  Future<String?> readVault() => _storage.read(key: _vaultKey, iOptions: _ios);

  @override
  Future<void> writeVault(String vault) =>
      _storage.write(key: _vaultKey, value: vault, iOptions: _ios);

  @override
  Future<void> deleteVault() => _storage.delete(key: _vaultKey, iOptions: _ios);
}

/// Keeps the token in memory (tests).
class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this.token]);

  String? token;
  String? vault;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String token) async => this.token = token;

  @override
  Future<void> delete() async => token = vault = null;

  @override
  Future<String?> readVault() async => vault;

  @override
  Future<void> writeVault(String vault) async => this.vault = vault;

  @override
  Future<void> deleteVault() async => vault = null;
}
