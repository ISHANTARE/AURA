import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aura/features/capture/data/datasources/llm_api_datasource.dart';

/// Mocks the flutter_secure_storage platform channel so [SecretStore] works
/// in tests. Backed by an in-memory map.
void mockSecureStorage({String? apiKey}) {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
    switch (call.method) {
      case 'read':
        return apiKey;
      case 'write':
        return null;
      case 'delete':
        return null;
      default:
        return null;
    }
  });
}

http.Response _okIntent(Map<String, dynamic> intent) => http.Response(
      jsonEncode({
        'choices': [
          {
            'message': {'content': jsonEncode(intent)}
          }
        ]
      }),
      200,
      headers: {'content-type': 'application/json'},
    );

/// Settings of a user who agreed to AI processing.
const agreed = <String, Object>{'VOICE_CONSENT_GIVEN': true};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LlmApiDataSource.extractIntentWithMeta', () {
    tearDown(() async {
      // Reset channel mocks between tests.
      TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
              const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
              null);
    });

    test('no API key → offline parser with explanatory notice', () async {
      SharedPreferences.setMockInitialValues({});
      mockSecureStorage(apiKey: null);

      final ds = LlmApiDataSource(client: MockClient((_) async {
        fail('HTTP must not be called without an API key');
      }));

      final outcome = await ds.extractIntentWithMeta(transcript: 'buy milk');

      expect(outcome.usedLocalFallback, isTrue);
      expect(outcome.fallbackNotice, contains('No API key'));
      expect(outcome.result.intentType, isNotEmpty);
    });

    /// Runs one capture with [saved] settings and returns the request sent.
    Future<http.Request> requestFor(Map<String, Object> saved) async {
      SharedPreferences.setMockInitialValues({...agreed, ...saved});
      mockSecureStorage(apiKey: 'test-key');
      late http.Request sent;
      await LlmApiDataSource(client: MockClient((request) async {
        sent = request;
        return _okIntent({'intent_type': 'create_task', 'title': 'Buy milk'});
      })).extractIntentWithMeta(transcript: 'buy milk');
      return sent;
    }

    Map<String, dynamic> bodyOf(http.Request request) =>
        jsonDecode(request.body) as Map<String, dynamic>;

    const geminiChat = 'https://generativelanguage.googleapis.com'
        '/v1beta/openai/chat/completions';

    test('nothing is sent before the user agrees to it', () async {
      SharedPreferences.setMockInitialValues({});
      mockSecureStorage(apiKey: 'test-key');
      final ds = LlmApiDataSource(
          client: MockClient((_) async => fail('text was sent')));

      final outcome = await ds.extractIntentWithMeta(transcript: 'buy milk');

      expect(outcome.usedLocalFallback, isTrue);
      expect(outcome.fallbackNotice, contains('Settings'));
      expect(outcome.fallbackNotice, isNot(contains('error')));
    });

    test('default address has no double slash', () async {
      expect((await requestFor({})).url.toString(), geminiChat);
    });

    test('an address saved with a trailing slash still works', () async {
      final request = await requestFor({
        'LLM_BASE_URL':
            'https://generativelanguage.googleapis.com/v1beta/openai/ ',
      });

      expect(request.url.toString(), geminiChat);
    });

    test('an unencrypted address outside the own network is refused', () async {
      SharedPreferences.setMockInitialValues(
          {...agreed, 'LLM_BASE_URL': 'http://llm.example.com/v1'});
      mockSecureStorage(apiKey: 'test-key');
      final ds = LlmApiDataSource(
          client: MockClient((_) async => fail('the key was sent')));

      await expectLater(
        ds.extractIntentWithMeta(transcript: 'buy milk'),
        throwsA(isA<LlmApiException>()
            .having((e) => e.isConfigError, 'isConfigError', isTrue)
            .having((e) => e.message, 'message', contains('https'))),
      );
    });

    test('a server on the own network is used without a key', () async {
      SharedPreferences.setMockInitialValues(
          {...agreed, 'LLM_BASE_URL': 'http://192.168.1.10:11434/v1'});
      mockSecureStorage(apiKey: null);
      late http.Request sent;
      final outcome = await LlmApiDataSource(client: MockClient((r) async {
        sent = r;
        return _okIntent({'intent_type': 'create_task', 'title': 'Buy milk'});
      })).extractIntentWithMeta(transcript: 'buy milk');

      expect(outcome.usedLocalFallback, isFalse);
      expect(sent.headers, isNot(contains('Authorization')));
    });

    test('a saved model that its provider retired is replaced', () async {
      final gemini = await requestFor({
        'LLM_BASE_URL':
            'https://generativelanguage.googleapis.com/v1beta/openai/',
        'LLM_MODEL': 'gemini-2.0-flash',
      });
      final groq = await requestFor({
        'LLM_BASE_URL': 'https://api.groq.com/openai/v1',
        'LLM_MODEL': 'llama3-70b-8192',
      });

      expect(bodyOf(gemini)['model'], 'gemini-3.5-flash-lite');
      expect(bodyOf(groq)['model'], 'openai/gpt-oss-120b');
    });

    test('the same model name on another server is left alone', () async {
      final request = await requestFor({
        'LLM_BASE_URL': 'https://llm.example.com/v1',
        'LLM_MODEL': 'llama3-70b-8192',
      });

      expect(bodyOf(request)['model'], 'llama3-70b-8192');
    });

    test('request suits models that think and reject temperature', () async {
      final body = bodyOf(await requestFor({}));

      expect(body, isNot(contains('temperature')));
      // Thinking counts towards this limit; 1000 can cut the JSON short.
      expect(body['max_tokens'], greaterThanOrEqualTo(4096));
    });

    test("Gemini's 400 for a wrong key is reported as a key problem",
        () async {
      SharedPreferences.setMockInitialValues(agreed);
      mockSecureStorage(apiKey: 'bad-key');
      final ds = LlmApiDataSource(
        client: MockClient((_) async => http.Response(
            '[{"error":{"code":400,"message":"Please pass a valid API key."}}]',
            400)),
      );

      await expectLater(
        ds.extractIntentWithMeta(transcript: 'buy milk'),
        throwsA(isA<LlmApiException>()
            .having((e) => e.kind, 'kind', LlmFailureKind.auth)),
      );
    });

    test('401 → throws LlmApiException(auth), never silently falls back',
        () async {
      SharedPreferences.setMockInitialValues(agreed);
      mockSecureStorage(apiKey: 'bad-key');

      final ds = LlmApiDataSource(
        client: MockClient((_) async =>
            http.Response('{"error":"invalid"}', 401)),
      );

      await expectLater(
        ds.extractIntentWithMeta(transcript: 'buy milk'),
        throwsA(isA<LlmApiException>()
            .having((e) => e.kind, 'kind', LlmFailureKind.auth)
            .having((e) => e.isConfigError, 'isConfigError', isTrue)),
      );
    });

    test('404 → throws LlmApiException(modelNotFound)', () async {
      SharedPreferences.setMockInitialValues(agreed);
      mockSecureStorage(apiKey: 'k');

      final ds = LlmApiDataSource(
        client: MockClient((_) async => http.Response('not found', 404)),
      );

      await expectLater(
        ds.extractIntentWithMeta(transcript: 'buy milk'),
        throwsA(isA<LlmApiException>().having(
            (e) => e.kind, 'kind', LlmFailureKind.modelNotFound)),
      );
    });

    test('500 → falls back to local parser with a visible notice', () async {
      SharedPreferences.setMockInitialValues(agreed);
      mockSecureStorage(apiKey: 'k');

      var calls = 0;
      final ds = LlmApiDataSource(
        client: MockClient((_) async {
          calls++;
          return http.Response('server exploded', 500);
        }),
      );

      final outcome = await ds.extractIntentWithMeta(transcript: 'buy milk');
      expect(calls, 1);
      expect(outcome.usedLocalFallback, isTrue);
      expect(outcome.fallbackNotice, isNotNull);
    });

    test('success → parsed IntentResult with no fallback notice', () async {
      SharedPreferences.setMockInitialValues(agreed);
      mockSecureStorage(apiKey: 'k');

      String? capturedAuthHeader;
      Uri? capturedUri;
      Map<String, dynamic>? capturedBody;
      final ds = LlmApiDataSource(
        client: MockClient((req) async {
          capturedAuthHeader = req.headers['Authorization'];
          capturedUri = req.url;
          capturedBody = jsonDecode(req.body) as Map<String, dynamic>;
          return _okIntent({
            'intent_type': 'create_task',
            'title': 'Buy milk',
            'confidence': 0.95,
          });
        }),
      );

      final outcome = await ds.extractIntentWithMeta(
        transcript: 'remind me to buy milk',
        userWorkspaces: ['Personal'],
      );

      expect(outcome.usedLocalFallback, isFalse);
      expect(outcome.result.title, 'Buy milk');
      expect(outcome.result.intentType, 'create_task');
      expect(capturedAuthHeader, 'Bearer k');
      expect(capturedUri!.path, endsWith('/chat/completions'));
      expect(capturedBody!['model'], isNotEmpty);
      // Workspace names are passed to the prompt context.
      final messages = capturedBody!['messages'] as List;
      expect(
        (messages.last as Map)['content'],
        contains('Personal'),
      );
    });

    test('user prefs override defaults for base URL and model', () async {
      SharedPreferences.setMockInitialValues({
        ...agreed,
        'LLM_BASE_URL': 'https://api.groq.com/openai/v1',
        'LLM_MODEL': 'openai/gpt-oss-20b',
      });
      mockSecureStorage(apiKey: 'k');

      Uri? capturedUri;
      Map<String, dynamic>? capturedBody;
      final ds = LlmApiDataSource(
        client: MockClient((req) async {
          capturedUri = req.url;
          capturedBody = jsonDecode(req.body) as Map<String, dynamic>;
          return _okIntent({'intent_type': 'create_task', 'title': 'x'});
        }),
      );

      await ds.extractIntentWithMeta(transcript: 'task x');

      expect(capturedUri.toString(),
          startsWith('https://api.groq.com/openai/v1/chat/completions'));
      expect(capturedBody!['model'], 'openai/gpt-oss-20b');
    });
  });
}
