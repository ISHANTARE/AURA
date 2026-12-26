import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/time_text.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../../database/app_database.dart';
import '../../workspaces/presentation/workspace_picker.dart';
import '../domain/item_draft.dart';
import '../domain/item_time.dart';
import 'item_look.dart';

/// Completes [item], or opens it again. [day] matters for a repeating item:
/// each of its days is done on its own.
Future<void> toggleDone(
  BuildContext context,
  WidgetRef ref,
  Item item, {
  required bool isDone,
  DateTime? day,
}) {
  final service = ref.read(itemServiceProvider);
  if (!isDone) {
    return changeWithUndo(context, 'Done: ${item.title}',
        () => service.complete(item.id, occurrence: day));
  }
  if (!item.isRecurring || day == null) {
    return changeWithUndo(context, 'Open again', () => service.reopen(item.id));
  }
  final dao = ref.read(databaseProvider).itemDao;
  final (text, now) = (context.timeText, ref.read(nowProvider));
  return changeWithUndo(
    context,
    'Not done: ${item.title}',
    () => service.reopen(item.id, day: day),
    warning: () async {
      final next = (await dao.getById(item.id))?.storedTime;
      if (next == null || !dayOf(next).isAfter(dayOf(day))) return null;
      // Later days are done, or it is not on this day any more.
      return 'The next time is still ${inSentence(text.day(next, now: now))}.';
    },
  );
}

Future<void> deleteItem(BuildContext context, WidgetRef ref, Item item) =>
    changeWithUndo(context, 'Deleted: ${item.title}',
        () => ref.read(itemServiceProvider).delete(item.id));

Future<void> moveItemToWorkspace(
    BuildContext context, WidgetRef ref, Item item) async {
  final choice = await showWorkspacePicker(context, item.workspaceId);
  if (choice == null || choice.id == item.workspaceId || !context.mounted) {
    return;
  }
  final id = choice.id;
  // It may have been created a moment ago.
  final name = id == null
      ? null
      : (await ref.read(databaseProvider).workspaceDao.getById(id))?.name;
  if (!context.mounted) return;
  await changeWithUndo(
    context,
    name == null ? 'Removed from its workspace' : 'Moved to $name',
    () => ref.read(itemServiceProvider).moveToWorkspace(item.id, choice.id),
  );
}

/// "Skip today", "Skip Mon, 28 Dec": the time that goes if [item] is skipped.
String skipLabel(BuildContext context, Item item, {required DateTime now}) {
  final time = item.timeAt(now);
  final day = time == null ? '' : context.timeText.day(time, now: now);
  return 'Skip ${inSentence(day)}';
}

/// Moves an item to another day, or several to today, which is [day] then.
Future<void> moveItems(
  BuildContext context,
  WidgetRef ref,
  List<String> ids,
  DateTime day,
) {
  final service = ref.read(itemServiceProvider);
  final dao = ref.read(databaseProvider).itemDao;
  final text = context.timeText;
  final now = DateTime.now();
  final before = <Item>[];
  return changeWithUndo(
    context,
    'Moved to ${inSentence(text.day(day, now: now))}',
    () async {
      for (final id in ids) {
        if (await dao.getById(id) case final item?) before.add(item);
      }
      return ids.length == 1
          ? service.moveToDay(ids.single, day)
          : service.moveToToday(ids);
    },
    warning: () async {
      final moved = <({Item before, ItemDraft after})>[];
      for (final old in before) {
        final item = await dao.getById(old.id);
        if (item == null) continue;
        final reminders = await dao.reminderMinutes(old.id).get();
        moved.add((
          before: old,
          after: ItemDraft.of(item, reminders: reminders.toSet()),
        ));
      }
      return problemAfterMove(moved, now: now, text: text);
    },
  );
}

/// What can be done with an item without opening it.
Future<void> showItemMenu(BuildContext context, WidgetRef ref, Item item) {
  final service = ref.read(itemServiceProvider);
  final now = DateTime.now();
  final type = item.type;
  // A step is seen in its task only, wherever else it is put.
  final isStep = item.isSubtask;
  final canMove = item.isOpen &&
      !isStep &&
      (type == ItemType.task || type == ItemType.event);

  DateTime inDays(int days) => DateTime(now.year, now.month, now.day + days);
  Future<void> moveTo(DateTime day) => moveItems(context, ref, [item.id], day);

  return showSheet<void>(
    context,
    builder: (sheet) {
      Widget row(IconData icon, String label, Future<void> Function() action,
              {bool isDangerous = false}) =>
          ListTile(
            leading: Icon(icon,
                color: isDangerous ? Theme.of(sheet).colorScheme.error : null),
            title: Text(label),
            onTap: () {
              Navigator.pop(sheet);
              if (context.mounted) action();
            },
          );
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: Gaps.l),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gaps.l, 0, Gaps.l, Gaps.s),
            child: Text(item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(sheet).textTheme.titleMedium),
          ),
          if (canMove && item.recurrence != null)
            row(
                Icons.skip_next_outlined,
                skipLabel(context, item, now: now),
                () => changeWithUndo(
                    context, 'Skipped', () => service.skip(item.id))),
          if (canMove && item.recurrence == null) ...[
            row(Icons.today_outlined, 'Move to today', () => moveTo(inDays(0))),
            row(Icons.wb_sunny_outlined, 'Move to tomorrow',
                () => moveTo(inDays(1))),
            row(Icons.calendar_month_outlined, 'Move to another day', () async {
              final day = await showDatePicker(
                context: context,
                firstDate: inDays(0),
                lastDate: DateTime(now.year + 20, 12, 31),
              );
              if (day != null && context.mounted) await moveTo(day);
            }),
          ],
          if (type != ItemType.alarm && !isStep)
            row(Icons.folder_outlined, 'Move to a workspace',
                () => moveItemToWorkspace(context, ref, item)),
          if (!isStep)
            row(Icons.copy_outlined, 'Duplicate', () async {
              final router = GoRouter.of(context);
              final copy =
                  await attempt(context, () => service.duplicate(item.id));
              if (copy != null) await router.push('/item/${copy.id}');
            }),
          row(Icons.delete_outline, 'Delete',
              () => deleteItem(context, ref, item),
              isDangerous: true),
        ],
      );
    },
  );
}
