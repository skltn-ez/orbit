import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where the OpenRouter API key lives. The key must never touch the drift
/// database, files in the documents directory, logs or backups — only this
/// Keystore-backed store.
abstract interface class CoachKeyStore {
  /// The stored key, or null when none is saved.
  Future<String?> readKey();

  /// Stores [key], replacing any previous value.
  Future<void> writeKey(String key);

  /// Removes the stored key.
  Future<void> deleteKey();
}

/// Production store backed by `flutter_secure_storage` (Android Keystore).
class SecureStorageCoachKeyStore implements CoachKeyStore {
  SecureStorageCoachKeyStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _keyName = 'openrouter_api_key';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readKey() => _storage.read(key: _keyName);

  @override
  Future<void> writeKey(String key) =>
      _storage.write(key: _keyName, value: key);

  @override
  Future<void> deleteKey() => _storage.delete(key: _keyName);
}

/// `sk-or-…wxyz` — the only form of the key the UI may ever show.
/// Never log or persist the raw key alongside this.
String maskCoachKey(String key) {
  final tail = key.length <= 4 ? key : key.substring(key.length - 4);
  final head = key.startsWith('sk-or-') ? 'sk-or-' : '';
  return '$head…$tail';
}
