// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'shared_content_dao.dart';

// ignore_for_file: type=lint
mixin _$SharedContentDaoMixin on DatabaseAccessor<AppDatabase> {
  $WorkspacesTable get workspaces => attachedDatabase.workspaces;
  $WorkspaceSectionsTable get workspaceSections =>
      attachedDatabase.workspaceSections;
  $ItemsTable get items => attachedDatabase.items;
  $SharedContentsTable get sharedContents => attachedDatabase.sharedContents;
  SharedContentDaoManager get managers => SharedContentDaoManager(this);
}

class SharedContentDaoManager {
  final _$SharedContentDaoMixin _db;
  SharedContentDaoManager(this._db);
  $$WorkspacesTableTableManager get workspaces =>
      $$WorkspacesTableTableManager(_db.attachedDatabase, _db.workspaces);
  $$WorkspaceSectionsTableTableManager get workspaceSections =>
      $$WorkspaceSectionsTableTableManager(
          _db.attachedDatabase, _db.workspaceSections);
  $$ItemsTableTableManager get items =>
      $$ItemsTableTableManager(_db.attachedDatabase, _db.items);
  $$SharedContentsTableTableManager get sharedContents =>
      $$SharedContentsTableTableManager(
          _db.attachedDatabase, _db.sharedContents);
}
