import 'package:drift/drift.dart';

/// Captures made without a connection, waiting to be read by the AI.
class OfflineQueues extends Table {
  TextColumn get id => text()();
  TextColumn get type => text().withDefault(const Constant('transcript'))();
  TextColumn get content => text()();
  TextColumn get contextJson => text().nullable()();

  /// 'pending', 'processing', 'review', 'settings' or 'failed'.
  TextColumn get status => text().withDefault(const Constant('pending'))();
  IntColumn get attempts => integer().withDefault(const Constant(0))();

  /// When the user said it, which decides what "tomorrow" means.
  IntColumn get createdAt => integer()();
  IntColumn get processedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
