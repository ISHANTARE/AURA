import 'dart:async';

import 'package:aura/core/providers.dart';
import 'package:aura/core/settings/app_settings.dart';
import 'package:aura/database/app_database.dart';
import 'package:aura/features/capture/data/ai_client.dart';
import 'package:aura/features/capture/data/capture_reader.dart';
import 'package:aura/features/capture/data/connection.dart';
import 'package:aura/features/capture/data/speech_channel.dart';
import 'package:aura/features/capture/domain/capture_action.dart';
import 'package:aura/features/capture/presentation/capture_controller.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_alerts.dart';

class FakeSpeech implements SpeechChannel {
  final controller = StreamController<SpeechEvent>.broadcast(sync: true);
  int session = -1;
  String? locale;
  int starts = 0, stops = 0, cancels = 0;

  @override
  Stream<SpeechEvent> get events => controller.stream;
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<void> start(int session, {String? locale}) async {
    starts++;
    this.session = session;
    this.locale = locale;
  }

  @override
  Future<void> stop() async => stops++;
  @override
  Future<void> cancel() async => cancels++;

  void partial(String text) => controller.add(SpeechPartial(session, text));
  void result(String text) => controller.add(SpeechResult(session, text));
  void fail(SpeechProblem p) => controller.add(SpeechFailure(session, p));
}

class FakeReader implements CaptureReader {
  final answers = <String, Completer<Understanding>>{};

  @override
  Future<Understanding> read(String text,
          {required DateTime spokenAt,
          required List<String> workspaces,
          AiRequest? request}) =>
      (answers[text] ??= Completer()).future;

  void answer(String text, Understanding value) =>
      (answers[text] ??= Completer()).complete(value);
  void fail(String text, AiException e) => (answers[text] ??= Completer())
    ..future.ignore()
    ..completeError(e);

  @override
  Future<void> test(settings) async {}
}

class FakeConnection implements Connection {
  bool online = true;
  @override
  Future<bool> isOnline() async => online;
  @override
  Stream<void> get restored => const Stream.empty();
}

Understanding task(String title, {bool isSure = true}) =>
    Understanding(CreateItem(ItemDraft(type: ItemType.task, title: title)),
        isSure: isSure);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late ProviderContainer container;
  late FakeSpeech speech;
  late FakeReader reader;
  late FakeConnection connection;
  var microphone = true;

  Future<void> start([Map<String, Object> prefs = const {}]) async {
    microphone = true;
    FakeAlerts().install();
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues(
        {'CAPTURE_CONSENT_GIVEN': true, ...prefs});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    speech = FakeSpeech();
    reader = FakeReader();
    connection = FakeConnection();
    container = ProviderContainer(overrides: [
      prefsProvider.overrideWithValue(await SharedPreferences.getInstance()),
      databaseProvider.overrideWithValue(db),
      speechProvider.overrideWithValue(speech),
      captureReaderProvider.overrideWithValue(reader),
      connectionProvider.overrideWithValue(connection),
      microphoneProvider.overrideWithValue(() async => microphone),
    ]);
    container.listen(captureProvider, (_, __) {});
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
  }

  CaptureController controller() => container.read(captureProvider.notifier);
  CaptureState state() => container.read(captureProvider);
  Future<T> until<T extends CaptureState>() async {
    for (var i = 0; i < 200 && state() is! T; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    return state() as T;
  }

  Future<List<String>> saved() async =>
      [for (final i in await db.itemDao.getAllActive()) i.title];

  test('spoken words are read and saved, and can be taken back', () async {
    await start({'VOICE_LOCALE': 'en-IN'});
    await controller().listen();
    expect(speech.locale, 'en-IN');
    speech.partial('buy');
    expect((state() as CaptureListening).text, 'buy');
    speech.result('buy milk');
    await until<CaptureReading>();
    reader.answer('buy milk', task('Milk'));

    final done = await until<CaptureSaved>();
    expect(await saved(), ['Milk']);

    await controller().undo(done.saved);
    expect(await saved(), isEmpty);
    expect(state(), isA<CaptureReady>());
  });

  test('without consent the microphone stays off', () async {
    await start({'CAPTURE_CONSENT_GIVEN': false});
    await controller().listen();
    expect((state() as CaptureReady).needsConsent, isTrue);
    expect(speech.starts, 0);

    await controller().agreeAndListen();
    expect(speech.starts, 1);
  });

  test('without permission the user is told what to do', () async {
    await start();
    microphone = false;
    await controller().listen();
    expect((state() as CaptureReady).problem, contains('microphone'));
    expect(speech.starts, 0);
  });

  test('silence and errors lead back to a usable sheet', () async {
    await start();
    await controller().listen();
    speech.result('');
    expect((state() as CaptureReady).problem, contains('Nothing was heard'));

    await controller().listen();
    speech.fail(SpeechProblem.noConnection);
    expect((state() as CaptureReady).problem, contains('connection'));
  });

  test('an error after some words keeps the words', () async {
    await start();
    await controller().listen();
    speech.partial('call mom');
    speech.fail(SpeechProblem.other);
    expect((await until<CaptureReading>()).text, 'call mom');
  });

  test('a late event of an earlier recording is ignored', () async {
    await start();
    await controller().listen();
    final first = speech.session;
    await controller().listen();
    speech.controller.add(SpeechResult(first, 'old words'));
    expect(state(), isA<CaptureListening>());
  });

  test('a late answer cannot save what was cancelled', () async {
    await start();
    unawaited(controller().submit('first'));
    await until<CaptureReading>();
    controller().edit('first');
    reader.answer('first', task('First'));
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect((state() as CaptureReady).text, 'first');
    expect(await saved(), isEmpty);
  });

  test('what is cancelled while it is being saved is not kept', () async {
    await start();
    unawaited(controller().submit('milk'));
    await until<CaptureReading>();
    reader.answer('milk', task('Milk'));
    // At every moment, up to when it is there.
    for (var i = 0; i < 40 && (await saved()).isEmpty; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    if (state() is! CaptureSaved) controller().edit('milk');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(await saved(), state() is CaptureSaved ? ['Milk'] : isEmpty);
  });

  test('sending twice reads once', () async {
    await start();
    unawaited(controller().submit('milk'));
    unawaited(controller().submit('milk'));
    reader.answer('milk', task('Milk'));
    await until<CaptureSaved>();
    expect(await saved(), ['Milk']);
  });

  test('a guess is shown first, and saved once however often it is tapped',
      () async {
    await start();
    unawaited(controller().submit('milk'));
    reader.answer('milk', task('Milk', isSure: false));
    final review = await until<CaptureReview>();
    expect(await saved(), isEmpty);

    final draft = (review.understood.action as CreateItem).draft;
    unawaited(controller().confirm((s, id) => s.saveItem(draft, id: id)));
    unawaited(controller().confirm((s, id) => s.saveItem(draft, id: id)));
    await until<CaptureSaved>();
    expect(await saved(), ['Milk']);
  });

  test('when the AI fails, the phone reads it and the user checks', () async {
    await start();
    unawaited(controller().submit('buy milk tomorrow at 5 pm'));
    reader.fail('buy milk tomorrow at 5 pm',
        const AiException(AiProblem.temporary, 'The service is busy.'));

    final review = await until<CaptureReview>();
    expect(review.understood.notice, startsWith('The service is busy.'));
    final draft = (review.understood.action as CreateItem).draft;
    expect(draft.title.toLowerCase(), 'buy milk');
    expect(draft.time!.hour, 17);
  });

  group('offline with AI', () {
    const ai = {
      'LLM_BASE_URL': 'http://192.168.1.10:11434/v1',
      'LLM_MODEL': 'llama3.2',
    };

    test('what the phone cannot read for sure waits', () async {
      await start(ai);
      connection.online = false;
      await controller().submit('kal paanch baje doodh lana');
      expect(state(), isA<CaptureWaits>());
      expect(await db.offlineQueueDao.waiting().get(), hasLength(1));
    });

    test(
        'a waiting capture is checked, removed when saved, and undo returns it',
        () async {
      await start(ai);
      connection.online = false;
      await controller().submit('kal paanch baje doodh lana');
      final waiting = (await db.offlineQueueDao.waiting().get()).single;

      await controller().sort(waiting);
      expect(state(), isA<CaptureReview>());
      expect(await db.offlineQueueDao.waiting().get(), hasLength(1));

      await controller().confirm((s, id) => s.saveItem(
          const ItemDraft(type: ItemType.task, title: 'Milk'),
          id: id));
      final done = state() as CaptureSaved;
      expect(done.saved.item!.id, waiting.id,
          reason: 'if AURA is closed in between, it is not saved twice');
      expect(await db.offlineQueueDao.waiting().get(), isEmpty);

      await done.saved.undo!();
      expect(await saved(), isEmpty);
      final back = (await db.offlineQueueDao.waiting().get()).single;
      expect(back.createdAt, waiting.createdAt);
    });

    test('what has a time is checked at once, or it could come too late',
        () async {
      await start(ai);
      connection.online = false;
      await controller().submit('buy milk tonight or tomorrow at 6 pm');
      final review = state() as CaptureReview;
      expect(review.understood.isSure, isFalse);
      expect(review.understood.notice, contains('connection'));
      expect(await db.offlineQueueDao.waiting().get(), isEmpty);
    });

    test('what the phone can read for sure is saved', () async {
      await start(ai);
      connection.online = false;
      await controller().submit('Remind me to call mom at 5 pm');
      expect(state(), isA<CaptureSaved>());
      expect(await saved(), hasLength(1));
    });
  });

  test('"cancel" is a task if nothing has that name', () async {
    await start();
    const text = 'cancel the gym membership tomorrow';
    const heard = Understanding(DeleteByName(DeleteKind.item, 'gym membership'),
        isSure: false);
    unawaited(controller().submit(text));
    reader.answer(text, heard);
    final review = await until<CaptureReview>();
    final draft = (review.understood.action as CreateItem).draft;
    expect(draft.title, 'Cancel the gym membership');
    expect(draft.time, isNotNull);
    expect(review.understood.isSure, isFalse);

    controller().edit('');
    await container
        .read(itemServiceProvider)
        .create(const ItemDraft(type: ItemType.task, title: 'Gym membership'));
    unawaited(controller().submit(text));
    expect(
        (await until<CaptureReview>()).understood.action, isA<DeleteByName>());
    controller().reviewAsNew();
    expect((state() as CaptureReview).understood.action, isA<CreateItem>());
  });

  group('closing the sheet', () {
    Future<List<OfflineQueue>> kept() => db.offlineQueueDao.waiting().get();

    test('keeps words that are not saved, with a way back', () async {
      await start();
      await controller().listen();
      speech.partial('call the bank');
      final undo = await controller().leave();
      expect((await kept()).single.content, 'call the bank');
      expect((await kept()).single.status, 'review');
      await undo!();
      expect(await kept(), isEmpty);

      controller().edit('half a thought');
      await controller().leave();
      expect((await kept()).single.content, 'half a thought');
    });

    test('keeps what is being read or reviewed, but no deletion', () async {
      await start();
      unawaited(controller().submit('one'));
      await until<CaptureReading>();
      await controller().leave();
      expect((await kept()).map((c) => c.content), ['one']);

      controller().edit('');
      unawaited(controller().submit('two'));
      reader.answer('two', task('Two', isSure: false));
      await until<CaptureReview>();
      await controller().leave();
      expect((await kept()).map((c) => c.content), ['one', 'two']);

      controller().edit('');
      unawaited(controller().submit('three'));
      reader.answer('three', const Understanding(NotAnAction(), isSure: false));
      await until<CaptureReview>();
      expect(await controller().leave(), isNull);
      controller().edit('');
      expect(await controller().leave(), isNull);
      expect(await kept(), hasLength(2));
    });

    test('keeps the new words of a waiting capture', () async {
      await start();
      final spoken = DateTime(2026, 12, 20);
      await db.offlineQueueDao.add(id: 'q', text: 'milk', spokenAt: spoken);
      final waiting = (await db.offlineQueueDao.waiting().get()).single;
      unawaited(controller().sort(waiting));
      reader.answer('milk', task('Milk'));
      await until<CaptureReview>();
      controller().edit('milk');
      controller().draft = 'milk and bread';
      await controller().leave();

      final after = (await db.offlineQueueDao.waiting().get()).single;
      expect(after.id, 'q');
      expect(after.content, 'milk and bread');
      expect(after.createdAt, greaterThan(waiting.createdAt),
          reason: '"tomorrow" counts from when it was written');
    });

    test('leaves a waiting capture as it was', () async {
      await start();
      await db.offlineQueueDao
          .add(id: 'w', text: 'later', spokenAt: DateTime(2026));
      unawaited(controller().sort((await kept()).single));
      reader.answer('later', task('Later'));
      await until<CaptureReview>();
      expect((await kept()).single.status, 'review',
          reason: 'it must not be saved in the background meanwhile');
      expect(await controller().leave(), isNull);
      expect((await kept()).single.status, 'pending');
    });
  });

  test('speaking adds to what was typed', () async {
    await start();
    controller().draft = 'call the bank';
    await controller().listen();
    expect((state() as CaptureListening).text, 'call the bank');
    speech.fail(SpeechProblem.nothingHeard);
    expect((state() as CaptureReady).text, 'call the bank');

    await controller().listen();
    speech.result('about the card');
    expect(
        (await until<CaptureReading>()).text, 'call the bank about the card');
  });
}
