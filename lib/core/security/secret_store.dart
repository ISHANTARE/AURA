import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/ai_providers.dart';
import '../log.dart';

/// The phone could not store a secret safely.
class SecretStoreException implements Exception {
  const SecretStoreException();

  @override
  String toString() =>
      'This phone could not store the key safely, so it was not saved.';
}

/// Encrypted storage for API keys.
///
/// Every key belongs to one server, so changing the provider can never send a
/// key to somebody else. There is no unencrypted fallback: if the phone cannot
/// encrypt, the key is not saved and the user is told.
class SecretStore {
  const SecretStore();

  // The catches below are bare on purpose: a missing plugin throws an Error in
  // some engines, not an Exception.

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
      // After a restore on a new phone the old entries cannot be decrypted.
      // Start again rather than failing for ever.
      resetOnError: true,
    ),
  );

  static const String _legacySecureKey = 'aura.llm.api_key';
  static const String _legacyPrefsKey = 'LLM_API_KEY';

  static String _slot(String baseUrl) {
    final uri = Uri.tryParse(AiProvider.normalizeBaseUrl(baseUrl));
    return 'aura.llm.api_key@${uri?.authority.toLowerCase() ?? ''}';
  }

  /// The key for the server at [baseUrl], or an empty string.
  Future<String> readApiKey(String baseUrl) async {
    try {
      return await _storage.read(key: _slot(baseUrl)) ?? '';
    } catch (e) {
      logFailure('The API key could not be read', e);
      return '';
    }
  }

  /// Saves the key for the server at [baseUrl]. An empty [value] deletes it.
  ///
  /// Throws a [SecretStoreException] if the phone cannot do that.
  Future<void> writeApiKey(String baseUrl, String value) async {
    final key = value.trim();
    try {
      if (key.isEmpty) {
        await _storage.delete(key: _slot(baseUrl));
      } else {
        await _storage.write(key: _slot(baseUrl), value: key);
      }
    } catch (_) {
      throw const SecretStoreException();
    }
  }

  Future<void> deleteAll() async {
    try {
      await _storage.deleteAll();
    } catch (_) {
      throw const SecretStoreException();
    }
  }

  /// Moves the single key of versions before 2.2 to the server it was used
  /// with, and removes the unencrypted copy that some of them kept.
  Future<void> migrateLegacyKey() async {
    final prefs = await SharedPreferences.getInstance();
    String? old = prefs.getString(_legacyPrefsKey);
    try {
      final secure = await _storage.read(key: _legacySecureKey);
      if (secure != null && secure.isNotEmpty) old = secure;
    } catch (e) {
      logFailure('The old API key could not be read', e);
      return; // Try again at the next start.
    }
    if (old != null && old.isNotEmpty) {
      final server =
          prefs.getString('LLM_BASE_URL') ?? AiProvider.gemini.baseUrl;
      try {
        if ((await readApiKey(server)).isEmpty) await writeApiKey(server, old);
        await _storage.delete(key: _legacySecureKey);
      } catch (_) {
        return;
      }
    }
    await prefs.remove(_legacyPrefsKey);
    await prefs.remove('secure_migration_v1');
  }
}
