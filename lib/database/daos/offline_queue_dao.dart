import 'package:drift/drift.dart';

import '../app_database.dart';

part 'offline_queue_dao.g.dart';

/// Captures that wait for a connection.
@DriftAccessor(tables: [OfflineQueues])
class OfflineQueueDao extends DatabaseAccessor<AppDatabase>
    with _$OfflineQueueDaoMixin {
  OfflineQueueDao(super.db);

  static const int maxAttempts = 5;

  /// A claim older than this belongs to an app that was closed half-way.
  static const Duration claimTimeout = Duration(minutes: 2);

  Future<void> add({
    required String id,
    required String text,
    required DateTime spokenAt,
    String status = 'pending',
  }) =>
      into(offlineQueues).insert(OfflineQueuesCompanion.insert(
        id: id,
        content: text,
        createdAt: spokenAt.millisecondsSinceEpoch,
        status: Value(status),
      ));

  Selectable<OfflineQueue> waiting() => (select(offlineQueues)
    ..where((q) => q.status.isNotValue('processed'))
    ..orderBy([(q) => OrderingTerm.asc(q.createdAt)]));

  /// Takes the oldest waiting capture. Two engines can never take the same
  /// one, because the update itself decides who gets it.
  Future<OfflineQueue?> claimNext(DateTime now) async {
    final nowMs = now.millisecondsSinceEpoch;
    final waiting = await (select(offlineQueues)
          ..where((q) =>
              q.status.equals('pending') |
              (q.status.equals('processing') &
                  q.processedAt
                      .isSmallerThanValue(nowMs - claimTimeout.inMilliseconds)))
          ..orderBy([(q) => OrderingTerm.asc(q.createdAt)]))
        .get();
    for (final row in waiting) {
      final taken = await (update(offlineQueues)
            ..where((q) =>
                q.id.equals(row.id) &
                q.status.equals(row.status) &
                q.processedAt.equalsNullable(row.processedAt)))
          .write(OfflineQueuesCompanion(
        status: const Value('processing'),
        processedAt: Value(nowMs),
      ));
      if (taken == 1) return row;
    }
    return null;
  }

  /// Puts a removed capture back as it was.
  Future<void> putBack(OfflineQueue row) =>
      into(offlineQueues).insertOnConflictUpdate(row
          .copyWith(status: row.status == 'processing' ? 'pending' : row.status)
          .toCompanion(false));

  /// Whether a claimed capture has not been taken over by the user.
  Future<bool> isClaimed(String id) async {
    final row = await (select(offlineQueues)..where((q) => q.id.equals(id)))
        .getSingleOrNull();
    return row?.status == 'processing';
  }

  Future<void> remove(String id) =>
      (delete(offlineQueues)..where((q) => q.id.equals(id))).go();

  Future<void> _set(String id, OfflineQueuesCompanion change) =>
      (update(offlineQueues)..where((q) => q.id.equals(id))).write(change);

  /// Gives a claimed capture back without counting the attempt.
  Future<void> release(String id) =>
      _set(id, const OfflineQueuesCompanion(status: Value('pending')));

  /// Counts a failed attempt. After [maxAttempts] the user has to act.
  Future<void> recordFailure(OfflineQueue row) {
    final attempts = row.attempts + 1;
    return _set(
      row.id,
      OfflineQueuesCompanion(
        attempts: Value(attempts),
        status: Value(attempts >= maxAttempts ? 'failed' : 'pending'),
      ),
    );
  }

  /// Leaves the decision to the user: this capture wants to delete something,
  /// or could not be understood.
  Future<void> needsReview(String id) =>
      _set(id, const OfflineQueuesCompanion(status: Value('review')));

  Future<void> retry(String id) => _set(
      id,
      const OfflineQueuesCompanion(
          status: Value('pending'), attempts: Value(0)));
}
