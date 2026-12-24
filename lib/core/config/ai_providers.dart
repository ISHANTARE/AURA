/// An AI service the user can pick in Settings.
///
/// Providers retire models every few months. When one goes, move its name from
/// [models] to [retiredModels], so that phones where it is saved keep working.
class AiProvider {
  const AiProvider({
    required this.id,
    required this.label,
    required this.baseUrl,
    required this.models,
    this.retiredModels = const {},
  });

  /// Saved in preferences, so never change it.
  final String id;
  final String label;
  final String baseUrl;

  /// Suggested models. The first is the default.
  final List<String> models;

  /// Names this app once offered and the provider has since shut down.
  final Set<String> retiredModels;

  String get defaultModel => models.first;

  static const gemini = AiProvider(
    id: 'Google Gemini (Recommended)',
    label: 'Google Gemini (Recommended)',
    baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
    models: ['gemini-3.5-flash-lite', 'gemini-3.8-flash'],
    retiredModels: {'gemini-2.0-flash', 'gemini-1.5-flash', 'gemini-1.5-pro'},
  );

  /// Checked against each provider's public model list on 2026-12-24.
  static const List<AiProvider> all = [
    gemini,
    AiProvider(
      id: 'NVIDIA NIM',
      label: 'NVIDIA NIM',
      baseUrl: 'https://integrate.api.nvidia.com/v1',
      models: ['nvidia/nemotron-3.5-lightning-30b-a3b', 'qwen/qwen4-35b-a3b'],
      retiredModels: {
        'meta/llama-3.3-70b-instruct',
        'deepseek-ai/deepseek-r1',
        'deepseek-ai/deepseek-v3',
        'nvidia/nemotron-4-340b-instruct',
        'mistralai/mixtral-8x7b-instruct',
      },
    ),
    AiProvider(
      id: 'Groq Cloud',
      label: 'Groq Cloud',
      baseUrl: 'https://api.groq.com/openai/v1',
      models: ['openai/gpt-oss-120b', 'openai/gpt-oss-20b'],
      // Groq still serves the first one, but only to enterprise customers.
      retiredModels: {
        'llama-3.3-70b-versatile',
        'deepseek-r1-distill-llama-70b',
        'llama3-70b-8192',
        'mixtral-8x7b-32768',
      },
    ),
    AiProvider(
      id: 'OpenRouter',
      label: 'OpenRouter',
      baseUrl: 'https://openrouter.ai/api/v1',
      models: [
        'google/gemini-3.5-flash-lite',
        'openai/gpt-oss-120b',
        'anthropic/claude-haiku-5.5',
        'meta-llama/llama-3.3-70b-instruct',
      ],
      retiredModels: {
        'google/gemini-2.0-flash-001',
        'deepseek/deepseek-r1',
        'anthropic/claude-3.5-haiku',
      },
    ),
    AiProvider(
      id: 'Local LLM (Ollama / LM Studio)',
      label: 'Local LLM (Ollama / PC Server)',
      baseUrl: 'http://10.0.2.2:11434/v1',
      models: ['llama3.2', 'deepseek-r1:8b', 'qwen2.5:3b', 'mistral'],
    ),
  ];

  /// The preset saved under [id], or null for a custom provider.
  static AiProvider? byId(String id) =>
      all.where((p) => p.id == id).firstOrNull;

  /// [url] without the spaces and trailing slashes that break the request.
  static String normalizeBaseUrl(String url) =>
      url.trim().replaceFirst(RegExp(r'/+$'), '');

  /// [model], or its replacement if the provider at [baseUrl] retired it.
  static String currentModel({required String baseUrl, required String model}) {
    final host = Uri.tryParse(normalizeBaseUrl(baseUrl))?.host;
    for (final provider in all) {
      if (Uri.parse(provider.baseUrl).host == host &&
          provider.retiredModels.contains(model.trim())) {
        return provider.defaultModel;
      }
    }
    return model.trim();
  }
}
