import 'package:drift/drift.dart';

import 'workspaces_table.dart';

/// Tasks, events, alarms and notes. How the columns are read is decided in
/// one place: `lib/features/items/domain/item_time.dart`.
@DataClassName('Item')
@TableIndex(name: 'items_workspace_id_idx', columns: {#workspaceId, #deletedAt})
@TableIndex(name: 'items_category_idx', columns: {#category, #deletedAt})
@TableIndex(name: 'items_kind_idx', columns: {#kind, #deletedAt})
@TableIndex(
    name: 'items_status_priority_idx',
    columns: {#status, #priority, #deletedAt})
@TableIndex(name: 'items_fire_at_idx', columns: {#fireAt})
@TableIndex(name: 'items_deadline_idx', columns: {#deadline})
@TableIndex(name: 'items_parent_id_idx', columns: {#parentId})
class Items extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text().nullable().references(Workspaces, #id)();

  /// Set on subtasks.
  TextColumn get parentId => text().nullable()();

  TextColumn get title => text()();
  TextColumn get notes => text().nullable()();

  /// 'alarm' or 'reminder'.
  TextColumn get category => text()();

  /// 'task', 'event', 'note', or 'generic' for an alarm.
  TextColumn get kind => text()();

  // Times are milliseconds since 1970.

  /// When an alarm rings.
  IntColumn get fireAt => integer().nullable()();

  /// When a task is due.
  IntColumn get deadline => integer().nullable()();
  IntColumn get startTime => integer().nullable()();
  IntColumn get endTime => integer().nullable()();

  /// The user gave a day but no time.
  BoolColumn get isAllDay => boolean().withDefault(const Constant(false))();
  TextColumn get location => text().nullable()();

  /// 'high', 'medium' or 'low'.
  TextColumn get priority => text().withDefault(const Constant('medium'))();

  /// 'pending' or 'completed'. An alarm that is switched off is completed.
  TextColumn get status => text().withDefault(const Constant('pending'))();

  BoolColumn get isRecurring => boolean().withDefault(const Constant(false))();
  TextColumn get recurrenceRule => text().nullable()();

  /// One extra reminder, asked for with Snooze.
  IntColumn get snoozedUntil => integer().nullable()();

  /// The occurrence that was snoozed, so that "Done" completes the right day.
  IntColumn get snoozedDue => integer().nullable()();

  /// The ringtone of an alarm. Null for the phone's default.
  TextColumn get soundUri => text().nullable()();

  /// What the user said, if this came from a capture.
  TextColumn get aiTranscript => text().nullable()();

  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
