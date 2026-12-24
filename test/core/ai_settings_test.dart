import 'package:aura/core/config/ai_providers.dart';
import 'package:aura/core/config/ai_settings.dart';
import 'package:aura/core/security/secret_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage.dart';

const geminiUrl = 'https://generativelanguage.googleapis.com/v1beta/openai';
const groqUrl = 'https://api.groq.com/openai/v1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('SecretStore', () {
    test('a key is only given to the server it was saved for', () async {
      const store = SecretStore();
      await store.writeApiKey(geminiUrl, 'gemini-key');

      expect(await store.readApiKey(geminiUrl), 'gemini-key');
      expect(await store.readApiKey(groqUrl), isEmpty);
    });

    test('a different path on the same server keeps the key', () async {
      const store = SecretStore();
      await store.writeApiKey(groqUrl, 'k');

      expect(await store.readApiKey('https://API.groq.com/openai/v2/'), 'k');
    });

    test('an empty value deletes the key', () async {
      const store = SecretStore();
      await store.writeApiKey(groqUrl, 'k');
      await store.writeApiKey(groqUrl, '  ');

      expect(await store.readApiKey(groqUrl), isEmpty);
    });

    test('a failure is reported and never leaves the key unencrypted',
        () async {
      breakSecureStorage();

      await expectLater(const SecretStore().writeApiKey(groqUrl, 'secret'),
          throwsA(isA<SecretStoreException>()));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().map(prefs.get), isNot(contains('secret')));
    });

    test('unreadable storage reads as no key', () async {
      breakSecureStorage();

      expect(await const SecretStore().readApiKey(groqUrl), isEmpty);
    });

    test('the key of an older version moves to the server it was used with',
        () async {
      SharedPreferences.setMockInitialValues({'LLM_BASE_URL': '$groqUrl/'});
      FlutterSecureStorage.setMockInitialValues({'aura.llm.api_key': 'old'});
      const store = SecretStore();

      await store.migrateLegacyKey();

      expect(await store.readApiKey(groqUrl), 'old');
      expect(await store.readApiKey(geminiUrl), isEmpty);
      expect(await const FlutterSecureStorage().read(key: 'aura.llm.api_key'),
          isNull);
    });

    test('a key that an older version kept in plain text is moved and wiped',
        () async {
      SharedPreferences.setMockInitialValues({'LLM_API_KEY': 'plain'});
      const store = SecretStore();

      await store.migrateLegacyKey();

      expect(await store.readApiKey(geminiUrl), 'plain');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('LLM_API_KEY'), isFalse);
    });

    test('moving an old key never replaces a newer one', () async {
      const store = SecretStore();
      await store.writeApiKey(geminiUrl, 'new');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('LLM_API_KEY', 'plain');

      await store.migrateLegacyKey();

      expect(await store.readApiKey(geminiUrl), 'new');
      expect(prefs.containsKey('LLM_API_KEY'), isFalse);
    });

    test('deleteAll removes the keys of every server', () async {
      const store = SecretStore();
      await store.writeApiKey(geminiUrl, 'a');
      await store.writeApiKey(groqUrl, 'b');

      await store.deleteAll();

      expect(await store.readApiKey(geminiUrl), isEmpty);
      expect(await store.readApiKey(groqUrl), isEmpty);
    });
  });

  group('AiProvider.addressProblem', () {
    test('accepts https anywhere and http only on the own network', () {
      for (final url in [
        geminiUrl,
        'http://localhost:11434/v1',
        'http://192.168.1.10:11434/v1',
        'http://10.0.2.2:11434/v1',
        'http://172.20.0.4/v1',
        'http://my-pc:1234/v1',
        'http://my-pc.local/v1',
      ]) {
        expect(AiProvider.addressProblem(url), isNull, reason: url);
      }
      for (final url in [
        'http://api.groq.com/openai/v1',
        'http://172.32.0.1/v1',
        'http://8.8.8.8/v1',
        'ftp://api.groq.com',
        'api.groq.com/openai/v1',
        'https://',
        '',
      ]) {
        expect(AiProvider.addressProblem(url), isNotNull, reason: url);
      }
    });
  });

  group('AiSettings', () {
    test('a new user gets the recommended provider without a key', () async {
      final settings = await AiSettings.load();

      expect(settings.providerId, AiProvider.gemini.id);
      expect(settings.baseUrl, geminiUrl);
      expect(settings.model, AiProvider.gemini.defaultModel);
      expect(settings.canCall, isFalse);
    });

    test('saved settings come back, with the key of that server', () async {
      await const SecretStore().writeApiKey(groqUrl, 'groq-key');
      await AiSettings.save(
          providerId: 'Groq Cloud',
          baseUrl: ' $groqUrl/ ',
          model: ' openai/gpt-oss-20b ');

      final settings = await AiSettings.load();

      expect(settings.providerId, 'Groq Cloud');
      expect(settings.baseUrl, groqUrl);
      expect(settings.model, 'openai/gpt-oss-20b');
      expect(settings.apiKey, 'groq-key');
      expect(settings.canCall, isTrue);
    });

    test('a server on the own network needs no key', () async {
      await AiSettings.save(
          providerId: 'Local LLM (Ollama / LM Studio)',
          baseUrl: 'http://192.168.1.10:11434/v1',
          model: 'llama3.2');

      expect((await AiSettings.load()).canCall, isTrue);
    });

    test('nothing is sent to an address that is not safe', () async {
      const url = 'http://llm.example.com/v1';
      await const SecretStore().writeApiKey(url, 'k');
      await AiSettings.save(providerId: 'custom', baseUrl: url, model: 'm');

      expect((await AiSettings.load()).canCall, isFalse);
    });
  });
}
