// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'daily_log_dao.dart';

// ignore_for_file: type=lint
mixin _$DailyLogDaoMixin on DatabaseAccessor<AppDatabase> {
  $WorkspacesTable get workspaces => attachedDatabase.workspaces;
  $WorkspaceSectionsTable get workspaceSections =>
      attachedDatabase.workspaceSections;
  $ItemsTable get items => attachedDatabase.items;
  $DailyLogsTable get dailyLogs => attachedDatabase.dailyLogs;
  DailyLogDaoManager get managers => DailyLogDaoManager(this);
}

class DailyLogDaoManager {
  final _$DailyLogDaoMixin _db;
  DailyLogDaoManager(this._db);
  $$WorkspacesTableTableManager get workspaces =>
      $$WorkspacesTableTableManager(_db.attachedDatabase, _db.workspaces);
  $$WorkspaceSectionsTableTableManager get workspaceSections =>
      $$WorkspaceSectionsTableTableManager(
          _db.attachedDatabase, _db.workspaceSections);
  $$ItemsTableTableManager get items =>
      $$ItemsTableTableManager(_db.attachedDatabase, _db.items);
  $$DailyLogsTableTableManager get dailyLogs =>
      $$DailyLogsTableTableManager(_db.attachedDatabase, _db.dailyLogs);
}
