import 'package:aura/database/app_database.dart';
import 'package:aura/features/capture/data/ai_client.dart';
import 'package:aura/features/capture/domain/capture_action.dart';
import 'package:aura/features/capture/domain/capture_saver.dart';
import 'package:aura/features/capture/domain/waiting_captures.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/items/domain/recurrence.dart';
import 'package:aura/features/workspaces/domain/workspace_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late CaptureSaver saver;
  late WaitingCaptures waiting;
  var isOnline = true;

  /// What the AI answers, by sentence.
  late Map<String, Object> answers;
  late List<(String, DateTime)> asked;

  Future<void> Function()? onAsk;

  final monday = DateTime(2026, 12, 21, 9);
  final now = DateTime(2026, 12, 24, 12);

  setUp(() {
    isOnline = true;
    answers = {};
    onAsk = null;
    asked = [];
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final items = ItemService(db, onChanged: (_) async {});
    saver = CaptureSaver(db, items, WorkspaceService(db, items));
    waiting = WaitingCaptures(
      db.offlineQueueDao,
      saver,
      read: (text, spokenAt) async {
        asked.add((text, spokenAt));
        await onAsk?.call();
        final answer = answers[text]!;
        if (answer is Exception) throw answer;
        return answer as Understanding;
      },
      isOnline: () async => isOnline,
      now: () => now,
    );
  });
  tearDown(() => db.close());

  Understanding task(String title, {bool isSure = true}) =>
      Understanding(CreateItem(ItemDraft(type: ItemType.task, title: title)),
          isSure: isSure);
  Future<List<String>> saved() async =>
      [for (final i in await db.itemDao.getAllActive()) i.title];
  Future<List<OfflineQueue>> list() => db.offlineQueueDao.waiting().get();

  test('are read with the moment they were spoken, and saved once', () async {
    answers['milk tomorrow'] = task('Milk');
    await waiting.add('milk tomorrow', monday);

    await Future.wait([waiting.run(), waiting.run()]);

    expect(asked, [('milk tomorrow', monday)]);
    expect(await saved(), ['Milk']);
    expect(await list(), isEmpty);
  });

  test('tell what was saved, and undo brings the words back', () async {
    answers['milk'] = task('Milk');
    answers['eggs'] = task('Eggs', isSure: false);
    await waiting.add('milk', monday);
    await waiting.add('eggs', monday);

    final done = await waiting.run();
    expect(done.map((s) => s.item!.title), ['Milk']);

    await done.single.undo!();
    expect(await saved(), isEmpty);
    expect({
      for (final c in await list()) c.content: c.status
    }, {
      'milk': 'review',
      'eggs': 'review'
    }, reason: 'or it would be saved again at once');
    expect(await waiting.run(), isEmpty);
  });

  test('stay while there is no network, without using up attempts', () async {
    isOnline = false;
    await waiting.add('milk', monday);
    await waiting.run();

    expect(asked, isEmpty);
    expect((await list()).single.attempts, 0);
  });

  test('are shown first if their time has passed while they waited', () async {
    Understanding at(DateTime time, {Recurrence? recurrence}) => Understanding(
        CreateItem(ItemDraft(
          type: ItemType.alarm,
          title: 'Up',
          time: time,
          recurrence: recurrence,
        )),
        isSure: true);
    answers['wake me at 7'] = at(DateTime(2026, 12, 22, 7));
    answers['wake me every day'] =
        at(DateTime(2026, 12, 22, 7), recurrence: Recurrence.daily);
    answers['wake me on friday'] = at(DateTime(2026, 12, 25, 7));
    for (final text in answers.keys) {
      await waiting.add(text, monday);
    }
    await waiting.run();

    expect(await saved(), hasLength(2));
    expect((await list()).single.content, 'wake me at 7');
    expect((await list()).single.status, 'review');
  });

  test('are shown first if their day has no reminder any more', () async {
    Understanding on(DateTime day) => Understanding(
        CreateItem(ItemDraft(
          type: ItemType.task,
          title: 'Call the bank',
          time: endOfDay(day),
          allDay: true,
        )),
        isSure: true);
    // It is noon now, and such a day reminds at nine.
    answers['said the day before'] = on(now);
    answers['for tomorrow'] = on(DateTime(2026, 12, 25));
    answers['said after nine'] = on(now);
    await waiting.add('said the day before', DateTime(2026, 12, 23, 20));
    await waiting.add('for tomorrow', DateTime(2026, 12, 23, 20));
    await waiting.add('said after nine', DateTime(2026, 12, 24, 10));
    await waiting.run();

    expect((await list()).single.content, 'said the day before');
    expect((await list()).single.status, 'review');
  });

  test('wait for the user when the AI is not sure', () async {
    answers['milk'] = task('Milk', isSure: false);
    answers['delete all'] =
        const Understanding(DeleteByName(DeleteKind.item, 'x'), isSure: false);
    await waiting.add('milk', monday);
    await waiting.add('delete all', monday);
    await waiting.run();

    expect(await saved(), isEmpty);
    expect((await list()).map((c) => c.status), ['review', 'review']);
  });

  test('are tried again after a short problem, up to a limit', () async {
    answers['milk'] =
        const AiException(AiProblem.temporary, 'The service is busy.');
    answers['eggs'] = task('Eggs');
    await waiting.add('milk', monday);
    await waiting.add('eggs', monday);

    await waiting.run();
    expect((await list()).first.attempts, 1);
    expect(asked, hasLength(1), reason: 'the next would fail as well');

    for (var i = 0; i < 6; i++) {
      await waiting.run();
    }
    final left = (await list()).single;
    expect(left.content, 'milk');
    expect(left.status, 'failed');
    expect(await saved(), ['Eggs']);
  });

  test('wait for the user to repair the settings', () async {
    answers['milk'] = const AiException(AiProblem.settings, 'Wrong key.');
    await waiting.add('milk', monday);
    await waiting.run();
    await waiting.run();

    expect((await list()).single.attempts, 0);
    expect((await list()).single.status, 'settings');

    answers['milk'] = task('Milk');
    await waiting.run();
    expect(await saved(), ['Milk']);
  });

  test('that cannot be read are left to the user', () async {
    answers['mumble'] = const AiException(AiProblem.answer, 'Unreadable.');
    await waiting.add('mumble', monday);
    await waiting.run();

    expect((await list()).single.status, 'review');
  });

  test('that the user removes while the AI is reading are not saved', () async {
    await waiting.add('milk', monday);
    onAsk = () async => waiting.remove((await list()).single);
    answers['milk'] = task('Milk');
    await waiting.run();

    expect(await saved(), isEmpty);
  });

  test('are saved once, even if the app is closed in between', () async {
    await waiting.add('milk', monday);
    final row = (await list()).single;
    answers['milk'] = task('Milk');
    await waiting.run();
    await waiting.putBack(row);
    await waiting.run();

    expect(await saved(), ['Milk']);
    expect(await list(), isEmpty);
  });

  test('come back as they were', () async {
    answers['milk'] = task('Milk', isSure: false);
    await waiting.add('milk', monday);
    await waiting.run();
    final undo = await waiting.remove((await list()).single);
    await undo();

    expect((await list()).single.status, 'review');
  });

  test('do not block each other after an unexpected error', () async {
    answers['milk'] = const FormatException('odd');
    answers['eggs'] = task('Eggs');
    await waiting.add('milk', monday);
    await waiting.add('eggs', monday);
    for (var i = 0; i < 6; i++) {
      await waiting.run();
    }

    expect((await list()).single.status, 'failed');
    expect(await saved(), ['Eggs']);
  });
}
