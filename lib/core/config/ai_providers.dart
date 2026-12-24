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
    this.keyUrl,
    this.notice,
  });

  /// Saved in preferences, so never change it.
  final String id;
  final String label;
  final String baseUrl;

  /// Suggested models. The first is the default.
  final List<String> models;

  /// Names this app once offered and the provider has since shut down.
  final Set<String> retiredModels;

  /// Where the user can create a key.
  final String? keyUrl;

  /// What the user should know before sending personal text there.
  final String? notice;

  String get defaultModel => models.first;

  static const gemini = AiProvider(
    id: 'Google Gemini (Recommended)',
    label: 'Google Gemini (Recommended)',
    baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
    models: ['gemini-3.5-flash-lite', 'gemini-3.8-flash'],
    retiredModels: {'gemini-2.0-flash', 'gemini-1.5-flash', 'gemini-1.5-pro'},
    keyUrl: 'https://aistudio.google.com/app/apikey',
    notice: 'Google has a free tier. On it, Google may use what you send to '
        'improve its products.',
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
      keyUrl: 'https://build.nvidia.com',
      notice: 'This is a trial service. Its terms ask you not to send personal '
          'or confidential text, which is what AURA sends. Choose another '
          'provider unless you have your own agreement with NVIDIA.',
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
      keyUrl: 'https://console.groq.com/keys',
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
      keyUrl: 'https://openrouter.ai/keys',
    ),
    AiProvider(
      id: 'Local LLM (Ollama / LM Studio)',
      label: 'Own computer (Ollama, LM Studio)',
      // An example. The user enters the address of their own computer.
      baseUrl: 'http://192.168.1.10:11434/v1',
      models: ['llama3.2', 'deepseek-r1:8b', 'qwen2.5:3b', 'mistral'],
      notice: 'Enter the address of your computer. The phone must be on the '
          'same network. No key is needed.',
    ),
  ];

  /// The preset saved under [id], or null for a custom provider.
  static AiProvider? byId(String id) =>
      all.where((p) => p.id == id).firstOrNull;

  /// [url] without the spaces and trailing slashes that break the request.
  static String normalizeBaseUrl(String url) =>
      url.trim().replaceFirst(RegExp(r'/+$'), '');

  /// Whether [url] points to the phone itself or to its own network.
  static bool isLocalAddress(String url) {
    final host = Uri.tryParse(normalizeBaseUrl(url))?.host.toLowerCase() ?? '';
    if (host.isEmpty) return false;
    if (host.contains(':')) {
      return host == '::1' || host.startsWith(RegExp('f[cd]|fe[89ab]'));
    }
    final parts = host.split('.').map(int.tryParse).toList();
    if (parts.length == 4 && !parts.contains(null)) {
      final a = parts[0]!, b = parts[1]!;
      return a == 127 ||
          a == 10 ||
          (a == 192 && b == 168) ||
          (a == 172 && b >= 16 && b <= 31);
    }
    return !host.contains('.') || host.endsWith('.local');
  }

  /// Why [url] cannot be used, in words for the user, or null if it can.
  static String? addressProblem(String url) {
    final uri = Uri.tryParse(normalizeBaseUrl(url));
    if (uri == null || uri.host.isEmpty) {
      return 'Enter a full web address, starting with https://';
    }
    if (uri.isScheme('https')) return null;
    if (uri.isScheme('http')) {
      return isLocalAddress(url)
          ? null
          : 'Use https://. With http://, others on the network could read '
              'your key and your text.';
    }
    return 'Enter a full web address, starting with https://';
  }

  /// [model], or its replacement if the provider at [baseUrl] retired it.
  static String currentModel({required String baseUrl, required String model}) {
    final provider = ofAddress(baseUrl);
    return provider != null && provider.retiredModels.contains(model.trim())
        ? provider.defaultModel
        : model.trim();
  }

  /// The provider at [url], or null for a server of the user's own choice.
  static AiProvider? ofAddress(String url) {
    final host = Uri.tryParse(normalizeBaseUrl(url))?.host;
    return all.where((p) => Uri.parse(p.baseUrl).host == host).firstOrNull;
  }
}
