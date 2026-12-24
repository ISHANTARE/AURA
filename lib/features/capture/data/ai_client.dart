import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../../core/config/ai_providers.dart';
import '../../../core/config/ai_settings.dart';

enum AiProblem {
  /// The user has to change something in Settings.
  settings,

  /// Trying again later may work.
  temporary,

  /// The answer could not be read.
  answer,
}

/// Why the AI provider could not help. [message] is written for the user.
class AiException implements Exception {
  const AiException(this.problem, this.message);

  final AiProblem problem;
  final String message;

  @override
  String toString() => message;
}

/// Lets the user stop a request that is running.
class AiRequest {
  http.Client? _client;
  bool _isCancelled = false;

  void cancel() {
    _isCancelled = true;
    _client?.close();
  }
}

/// Talks to any provider with an OpenAI-compatible chat address.
class AiClient {
  const AiClient({http.Client Function() newClient = http.Client.new})
      : _newClient = newClient;

  final http.Client Function() _newClient;

  static const Duration timeout = Duration(seconds: 25);

  /// Sends one question and returns the JSON object in the answer.
  Future<Map<String, Object?>> ask(
    AiSettings settings, {
    required String instructions,
    required String question,
    AiRequest? request,
  }) async {
    final client = _newClient();
    request?._client = client;
    try {
      final response = await client
          .post(
            Uri.parse('${settings.baseUrl}/chat/completions'),
            headers: {
              'Content-Type': 'application/json',
              if (settings.apiKey.isNotEmpty)
                'Authorization': 'Bearer ${settings.apiKey}',
            },
            body: jsonEncode({
              'model': settings.model,
              'messages': [
                {'role': 'system', 'content': instructions},
                {'role': 'user', 'content': question},
              ],
              // No temperature: Google asks for it to be left out.
              // Models that think first spend these tokens on that too. A
              // server of the user may refuse the name of this field.
              if (AiProvider.ofAddress(settings.baseUrl) != null)
                'max_tokens': 4096,
              'response_format': {'type': 'json_object'},
            }),
          )
          .timeout(timeout);
      _checkStatus(response, settings);
      return _readAnswer(response);
    } on TimeoutException {
      throw const AiException(
          AiProblem.temporary, 'The AI provider took too long to answer.');
    } on SocketException {
      throw const AiException(
          AiProblem.temporary, 'The AI provider could not be reached.');
    } on HandshakeException {
      throw const AiException(AiProblem.temporary,
          'A safe connection to the AI provider was not possible.');
    } on http.ClientException {
      throw AiException(
          AiProblem.temporary,
          request?._isCancelled ?? false
              ? 'Stopped.'
              : 'The AI provider could not be reached.');
    } on AiException {
      rethrow;
    } catch (_) {
      // For example a key with a character that cannot be sent.
      throw const AiException(AiProblem.settings,
          'The address or the key of the AI service is not valid.');
    } finally {
      client.close();
    }
  }

  void _checkStatus(http.Response response, AiSettings settings) {
    final code = response.statusCode;
    if (code == 200) return;
    final body = response.body.toLowerCase();
    // Gemini answers 400, not 401, when the key is wrong.
    if (code == 401 ||
        code == 403 ||
        (code == 400 && body.contains('api key'))) {
      throw const AiException(
          AiProblem.settings, 'The AI provider did not accept your key.');
    }
    if (code == 400 || code == 404) {
      throw AiException(
          AiProblem.settings,
          'The AI provider does not know the model "${settings.model}", '
          'or it cannot be used with your key.');
    }
    if (code == 402) {
      throw const AiException(AiProblem.settings,
          'Your account with the AI provider has no credit left.');
    }
    if (code == 429) {
      throw const AiException(AiProblem.temporary,
          'You have reached the limit of your AI provider for now.');
    }
    throw AiException(AiProblem.temporary,
        'The AI provider has a problem at the moment ($code).');
  }

  Map<String, Object?> _readAnswer(http.Response response) {
    try {
      // Read as UTF-8, because some providers do not name the encoding.
      final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
      final message = ((body['choices'] as List).first as Map)['message'];
      final content = (message as Map)['content'] as String;
      // Some models wrap the object in a sentence or a code block.
      final start = content.indexOf('{');
      final end = content.lastIndexOf('}');
      return (jsonDecode(content.substring(start, end + 1)) as Map).cast();
    } catch (_) {
      throw const AiException(
          AiProblem.answer, 'The answer of the AI could not be read.');
    }
  }
}
