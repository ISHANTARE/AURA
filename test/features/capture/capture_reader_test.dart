import 'dart:convert';
import 'dart:io';

import 'package:aura/core/config/ai_settings.dart';
import 'package:aura/core/security/secret_store.dart';
import 'package:aura/features/capture/data/ai_client.dart';
import 'package:aura/features/capture/data/capture_reader.dart';
import 'package:aura/features/capture/domain/capture_action.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/items/domain/recurrence.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Thursday, noon.
  final now = DateTime(2026, 12, 24, 12);

  group('an answer of the AI', () {
    Understanding read(Map<String, Object?> answer) =>
        understandAnswer(answer, text: 'the words', now: now);
    ItemDraft item(Map<String, Object?> answer) =>
        (read(answer).action as CreateItem).draft;

    test('becomes an event with every detail', () {
      final understood = read({
        'action': 'event',
        'title': 'Project meeting',
        'date': '2026-12-28',
        'time': '15:00',
        'end_time': '16:30',
        'place': 'Room 4',
        'workspace': 'College',
        'priority': 'high',
        'remind_minutes_before': [15, 0],
        'sure': true,
      });

      final action = understood.action as CreateItem;
      expect(action.workspaceName, 'College');
      final draft = action.draft;
      expect(draft.type, ItemType.event);
      expect(draft.time, DateTime(2026, 12, 28, 15));
      expect(draft.end, DateTime(2026, 12, 28, 16, 30));
      expect(draft.place, 'Room 4');
      expect(draft.priority, ItemPriority.high);
      expect(draft.reminders, {0, 15});
      expect(draft.transcript, 'the words');
      expect(understood.isSure, isTrue);
    });

    test('with a field that cannot be read is shown first', () {
      const good = {'action': 'task', 'title': 'a', 'sure': true};
      expect(read(good).isSure, isTrue);
      for (final odd in <Map<String, Object?>>[
        {'date': '2027-02-30', 'time': '10:00'},
        {'date': 'next week'},
        {'time': '7:00 PM'},
        {'time': 19},
        {'repeat': 'weekly'},
        {'repeat': 'yearly', 'date': '2026-12-28'},
        {
          'repeat': 'weekly',
          'date': '2026-12-28',
          'weekdays': ['someday']
        },
      ]) {
        expect(read({...good, ...odd}).isSure, isFalse, reason: '$odd');
      }
      expect(item({...good, 'time': '7:00 PM'}).time, isNull);
    });

    test('names its reminders in any form a model may use', () {
      const good = {
        'action': 'task',
        'title': 'a',
        'date': '2026-12-26',
        'time': '10:00',
        'sure': true,
      };
      for (final (value, wanted) in [
        (30, {30}),
        ('30', {30}),
        ([15, '60'], {15, 60}),
        (<Object>[], null),
        (null, null),
      ]) {
        final understood = read({...good, 'remind_minutes_before': value});
        expect((understood.action as CreateItem).draft.reminders, wanted,
            reason: '$value');
        expect(understood.isSure, isTrue, reason: '$value');
      }
      for (final odd in <Object>[
        'an hour',
        -5,
        [10, 'soon'],
        99999999
      ]) {
        expect(read({...good, 'remind_minutes_before': odd}).isSure, isFalse,
            reason: '$odd');
      }
    });

    test('with only a day has no time', () {
      final draft =
          item({'action': 'task', 'title': 'a', 'date': '2026-12-26'});

      expect(draft.allDay, isTrue);
      expect(dayOf(draft.time!), DateTime(2026, 12, 26));
    });

    test('with only a time means the next such moment', () {
      expect(item({'action': 'task', 'title': 'a', 'time': '09:00'}).time,
          DateTime(2026, 12, 25, 9));
      expect(item({'action': 'task', 'title': 'a', 'time': '18:00'}).time,
          DateTime(2026, 12, 24, 18));
    });

    test('repeats on the days it names', () {
      Recurrence? rule(Map<String, Object?> more) => item({
            'action': 'task',
            'title': 'a',
            'date': '2026-12-28',
            'time': '18:00',
            ...more
          }).recurrence;

      expect(rule({'repeat': 'daily'}), Recurrence.daily);
      expect(rule({'repeat': 'weekly'}), Recurrence.weekly([1]));
      expect(
          rule({
            'repeat': 'weekly',
            'weekdays': ['Tue', 'friday', 'x', 3]
          }),
          Recurrence.weekly([2, 5]));
      expect(rule({'repeat': 'monthly'}), Recurrence.monthly(28));
      expect(rule({'repeat': 'custom'}), isNull);
    });

    test('repeats on a day of the month, also on the last one', () {
      const rent = {
        'action': 'task',
        'title': 'Rent',
        'date': '2027-02-28',
        'repeat': 'monthly',
        'sure': true,
      };
      expect(
          item({...rent, 'month_day': 31}).recurrence, Recurrence.monthly(31));
      expect(
          item({...rent, 'month_day': 28}).recurrence, Recurrence.monthly(28));
      expect(read({...rent, 'month_day': 31}).isSure, isTrue);
      // The 28th or the last day? The user has to say.
      expect(read(rent).isSure, isFalse);
      expect(read({...rent, 'month_day': 32}).isSure, isFalse);
      expect(read({...rent, 'date': '2027-02-05'}).isSure, isTrue);
    });

    test('that repeats without a date starts on the next such day', () {
      final plants = read({
        'action': 'task',
        'title': 'Water the plants',
        'repeat': 'weekly',
        'weekdays': ['mon'],
        'sure': true,
      });
      final draft = (plants.action as CreateItem).draft;
      expect(draft.recurrence, Recurrence.weekly([1]));
      expect(draft.time, DateTime(2026, 12, 28, 23, 59));
      expect(draft.allDay, isTrue);
      expect(plants.isSure, isTrue);

      final rent = read({
        'action': 'task',
        'title': 'Pay rent',
        'repeat': 'monthly',
        'month_day': 1,
        'sure': true,
      });
      expect(
          (rent.action as CreateItem).draft.time, DateTime(2027, 1, 1, 23, 59));

      // On which day of the week? The model did not say.
      expect(
          read({
            'action': 'task',
            'title': 'Clean',
            'repeat': 'weekly',
            'sure': true
          }).isSure,
          isFalse);
    });

    test('about several days is shown first, because AURA keeps one', () {
      final trip = read({
        'action': 'event',
        'title': 'Trip',
        'date': '2027-06-12',
        'end_date': '2027-06-14',
        'sure': true,
      });
      expect((trip.action as CreateItem).draft.time,
          DateTime(2027, 6, 12, 23, 59));
      expect(trip.isSure, isFalse);
      expect(trip.notice, contains('one day'));

      // Also with clock times. Only the first day would be shown.
      final fair = read({
        'action': 'event',
        'title': 'Fair',
        'date': '2027-06-12',
        'time': '09:00',
        'end_date': '2027-06-14',
        'end_time': '17:00',
        'sure': true,
      });
      expect((fair.action as CreateItem).draft.end, isNull);
      expect(fair.isSure, isFalse);
      expect(fair.notice, contains('one day'));

      final party = read({
        'action': 'event',
        'title': 'Party',
        'date': '2027-06-12',
        'time': '20:00',
        'end_date': '2027-06-13',
        'end_time': '02:00',
        'sure': true,
      });
      expect((party.action as CreateItem).draft.end, DateTime(2027, 6, 13, 2));
      expect(party.isSure, isTrue);

      final exam = read({
        'action': 'event',
        'title': 'Exam',
        'date': '2027-06-12',
        'end_date': '2027-06-12',
        'sure': true,
      });
      expect(exam.isSure, isTrue);
    });

    test('to be reminded of today is shown first once the morning is over', () {
      final answer = {
        'action': 'task',
        'title': 'Call Dad',
        'date': '2026-12-24',
        'sure': true,
      };
      Understanding at(int hour, String text) => understandAnswer(answer,
          text: text, now: DateTime(2026, 12, 24, hour));
      expect(at(12, 'remind me to call Dad today').isSure, isFalse);
      expect(at(8, 'remind me to call Dad today').isSure, isTrue);
      expect(at(12, 'call Dad today').isSure, isTrue);
    });

    test('that would lose something is shown first', () {
      const note = {'action': 'note', 'title': 'Exam', 'sure': true};
      expect(read(note).isSure, isTrue);
      for (final lost in <Map<String, Object?>>[
        {'date': '2027-01-05'},
        {'time': '10:00'},
        {'repeat': 'daily'},
        {
          'remind_minutes_before': [1440]
        },
      ]) {
        expect(read({...note, ...lost}).isSure, isFalse, reason: '$lost');
      }
    });

    test('that repeats on no day in particular is shown first', () {
      for (final repeat in ['weekly', 'monthly']) {
        final understood = read({
          'action': 'task',
          'title': 'Water the plants',
          'time': '07:00',
          'repeat': repeat,
          'sure': true,
        });
        expect(understood.isSure, isFalse, reason: repeat);
      }
    });

    test('that reminds some time before an unknown time is shown first', () {
      Understanding before(int minutes) => read({
            'action': 'event',
            'title': 'Exam',
            'date': '2027-01-05',
            'remind_minutes_before': [minutes],
            'sure': true,
          });
      expect(before(30).isSure, isFalse);
      expect(before(1440).isSure, isTrue);
    });

    test('without a time is shown first if the user wants a reminder', () {
      const task = {'action': 'task', 'title': 'Buy milk', 'sure': true};
      Understanding of(String text, [Map<String, Object?> more = const {}]) =>
          understandAnswer({...task, ...more}, text: text, now: now);
      expect(of('buy milk').isSure, isTrue);
      expect(of('Remind me to buy milk').isSure, isFalse);
      expect(of('Remind me to buy milk', {'time': '18:00'}).isSure, isTrue);
      expect(of('buy milk', {'remind_minutes_before': 10}).isSure, isFalse);
    });

    test('about the next day is shown first in the hours after midnight', () {
      final late = DateTime(2026, 12, 24, 0, 40);
      Understanding of(Map<String, Object?> more) => understandAnswer(
          {'action': 'task', 'title': 'Call', 'sure': true, ...more},
          text: 'words', now: late);
      expect(of({'date': '2026-12-25', 'time': '09:00'}).isSure, isFalse);
      expect(of({'date': '2026-12-24', 'time': '20:00'}).isSure, isFalse);
      expect(of({'date': '2026-12-28', 'time': '09:00'}).isSure, isTrue);
      expect(of({'time': '09:00'}).isSure, isTrue);
    });

    test('is not trusted blindly', () {
      expect(read({'action': 'alarm', 'title': 'Up', 'sure': true}).isSure,
          isFalse,
          reason: 'an alarm without a time');
      expect(
          read({
            'action': 'task',
            'title': 'a',
            'date': '2025-01-01',
            'sure': true
          }).isSure,
          isFalse,
          reason: 'long ago');
      expect(read({'action': 'task', 'title': 'a'}).isSure, isFalse);
      expect(item({'action': 'task', 'title': 'a', 'date': '2026-02-31'}).time,
          isNull);
      expect(
          item({'action': 'task', 'title': 7, 'time': 9}).title, 'the words');
      expect(() => read({'action': 'launch'}), throwsA(isA<AiException>()));
      expect(() => read({}), throwsA(isA<AiException>()));
    });

    test('that deletes is never sure', () {
      final understood =
          read({'action': 'delete_item', 'title': 'Milk', 'sure': true});

      expect((understood.action as DeleteByName).name, 'Milk');
      expect(understood.isSure, isFalse);
    });

    test('to a question saves nothing', () {
      expect(read({'action': 'none'}).action, isA<NotAnAction>());
    });
  });

  group('asking the AI', () {
    late List<http.Request> sent;

    Future<void> setUpPhone(
        {bool consent = true, String key = 'test-key'}) async {
      SharedPreferences.setMockInitialValues(
          {if (consent) 'CAPTURE_CONSENT_GIVEN': true});
      FlutterSecureStorage.setMockInitialValues({});
      if (key.isNotEmpty) {
        await const SecretStore()
            .writeApiKey((await AiSettings.load()).baseUrl, key);
      }
      sent = [];
    }

    CaptureReader reader(Future<http.Response> Function() respond) =>
        CaptureReader(
          client: AiClient(
            newClient: () => MockClient((request) {
              sent.add(request);
              return respond();
            }),
          ),
        );

    http.Response answer(String content) => http.Response.bytes(
          utf8.encode(jsonEncode({
            'choices': [
              {
                'message': {'content': content}
              }
            ]
          })),
          200,
        );

    Future<Understanding> readWith(Future<http.Response> Function() respond) =>
        reader(respond).read('call Zoë at 6 pm',
            spokenAt: now, workspaces: const ['College']);

    test('sends the sentence with the moment it was spoken', () async {
      await setUpPhone();

      final understood = await readWith(() async => answer(
          'Here it is: ```json\n{"action":"task","title":"Call Zoë"}\n```'));

      expect((understood.action as CreateItem).draft.title, 'Call Zoë');
      final body = jsonDecode(sent.single.body) as Map;
      final question = ((body['messages'] as List).last as Map)['content'];
      expect(question, contains('Thursday, 2026-12-24 12:00'));
      expect(question, contains('College'));
      expect(question, contains('call Zoë at 6 pm'));
      expect(sent.single.headers['Authorization'], 'Bearer test-key');
      expect(body.containsKey('temperature'), isFalse);
      expect(body['max_tokens'], greaterThan(1000));
    });

    test('leaves out what a server of the user may not know', () async {
      await setUpPhone();
      await AiSettings.save(
          providerId: 'custom',
          baseUrl: 'https://ai.example.com/v1',
          model: 'their-model');
      await const SecretStore()
          .writeApiKey('https://ai.example.com/v1', 'test-key');

      await readWith(() async => answer('{"action":"task","title":"Call"}'));

      final body = jsonDecode(sent.single.body) as Map;
      expect(body['model'], 'their-model');
      expect(body.containsKey('max_tokens'), isFalse,
          reason: 'newer models refuse it');
    });

    test('sends nothing without consent or without a key', () async {
      for (final (consent, key) in [(false, 'test-key'), (true, '')]) {
        await setUpPhone(consent: consent, key: key);

        final understood =
            await readWith(() async => fail('nothing may be sent'));

        expect((understood.action as CreateItem).draft.time,
            DateTime(2026, 12, 24, 18));
        expect(await CaptureReader.usesAi(), isFalse);
      }
    });

    test('tells the user what to do about a failure', () async {
      await setUpPhone();
      Future<AiProblem> problem(
          Future<http.Response> Function() respond) async {
        try {
          await readWith(respond);
          fail('should not succeed');
        } on AiException catch (e) {
          expect(e.message, isNot(contains('Exception')));
          return e.problem;
        }
      }

      expect(await problem(() async => http.Response('', 401)),
          AiProblem.settings);
      expect(
          await problem(
              () async => http.Response('Please pass a valid API key.', 400)),
          AiProblem.settings);
      expect(await problem(() async => http.Response('', 404)),
          AiProblem.settings);
      expect(await problem(() async => http.Response('', 429)),
          AiProblem.temporary);
      expect(await problem(() async => http.Response('', 503)),
          AiProblem.temporary);
      expect(await problem(() async => throw const SocketException('x')),
          AiProblem.temporary);
      expect(await problem(() async => answer('I am sorry')), AiProblem.answer);
      expect(await problem(() async => http.Response('<html>', 200)),
          AiProblem.answer);
    });
  });
}
