import 'package:shared_preferences/shared_preferences.dart';

import '../security/secret_store.dart';
import 'ai_providers.dart';

/// Which AI service the user chose, and the key for it.
class AiSettings {
  const AiSettings({
    required this.providerId,
    required this.baseUrl,
    required this.model,
    required this.apiKey,
  });

  final String providerId;
  final String baseUrl;
  final String model;

  /// The key saved for [baseUrl]. Never one that belongs to another server.
  final String apiKey;

  static const _providerKey = 'LLM_PROVIDER_PRESET';
  static const _baseUrlKey = 'LLM_BASE_URL';
  static const _modelKey = 'LLM_MODEL';

  /// Why [baseUrl] cannot be used, in words for the user, or null.
  String? get addressProblem => AiProvider.addressProblem(baseUrl);

  /// Whether a request may be sent. A server on the user's own network needs
  /// no key.
  bool get canCall =>
      addressProblem == null &&
      model.isNotEmpty &&
      (apiKey.isNotEmpty || AiProvider.isLocalAddress(baseUrl));

  static Future<AiSettings> load([
    SecretStore secrets = const SecretStore(),
  ]) async {
    final prefs = await SharedPreferences.getInstance();
    // The capture and share sheets run in their own engines, each with its
    // own copy of the preferences.
    await prefs.reload();
    final baseUrl = AiProvider.normalizeBaseUrl(
        prefs.getString(_baseUrlKey) ?? AiProvider.gemini.baseUrl);
    return AiSettings(
      providerId: prefs.getString(_providerKey) ?? AiProvider.gemini.id,
      baseUrl: baseUrl,
      model: AiProvider.currentModel(
        baseUrl: baseUrl,
        model: prefs.getString(_modelKey) ?? AiProvider.gemini.defaultModel,
      ),
      apiKey: await secrets.readApiKey(baseUrl),
    );
  }

  /// Saves the choice of service. The key is saved with [SecretStore].
  static Future<void> save({
    required String providerId,
    required String baseUrl,
    required String model,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_providerKey, providerId);
    await prefs.setString(_baseUrlKey, AiProvider.normalizeBaseUrl(baseUrl));
    await prefs.setString(_modelKey, model.trim());
  }
}
