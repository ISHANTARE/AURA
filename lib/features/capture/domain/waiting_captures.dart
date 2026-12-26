import 'package:uuid/uuid.dart';

import '../../../core/log.dart';
import '../../../database/app_database.dart';
import '../../items/domain/item_draft.dart';
import '../../items/domain/item_service.dart';
import '../../items/domain/item_time.dart';
import '../data/ai_client.dart';
import 'capture_action.dart';
import 'capture_saver.dart';

/// Captures that were made without a connection. They are read by the AI when
/// there is one and the app is open.
class WaitingCaptures {
  WaitingCaptures(
    this._queue,
    this._saver, {
    required Future<Understanding> Function(String text, DateTime spokenAt)
        read,
    required Future<bool> Function() isOnline,
    DateTime Function() now = DateTime.now,
  })  : _read = read,
        _isOnline = isOnline,
        _now = now;

  final OfflineQueueDao _queue;
  final CaptureSaver _saver;
  final Future<Understanding> Function(String text, DateTime spokenAt) _read;
  final Future<bool> Function() _isOnline;
  final DateTime Function() _now;

  bool _isRunning = false;

  Future<void> add(String text, DateTime spokenAt) =>
      _queue.add(id: const Uuid().v4(), text: text, spokenAt: spokenAt);

  /// Keeps words that the user has not finished.
  Future<Undo> keep(String text, DateTime spokenAt) async {
    final id = const Uuid().v4();
    await _queue.add(id: id, text: text, spokenAt: spokenAt, status: 'review');
    return () => _queue.remove(id);
  }

  /// While the user looks at a capture, it must not be saved behind them.
  Future<void> hold(OfflineQueue capture) => _queue.needsReview(capture.id);

  /// The user looked, but did not decide.
  Future<void> letGo(OfflineQueue capture) => _queue.putBack(capture);

  /// Removes a capture. Returns how to put it back.
  Future<Undo> remove(OfflineQueue capture) async {
    await _queue.remove(capture.id);
    return () => putBack(capture);
  }

  Future<void> putBack(OfflineQueue capture) => _queue.putBack(capture);

  /// Removes a capture that the user has sorted. Undo brings it back, too.
  Future<Saved> settle(OfflineQueue capture, Saved saved) async {
    final putBack = await remove(capture);
    return saved.withUndo(() async {
      await saved.undo?.call();
      await putBack();
    });
  }

  /// Reads everything that waits, and returns what was saved. Safe to call at
  /// any time.
  Future<List<Saved>> run() async {
    if (_isRunning) return const [];
    _isRunning = true;
    final done = <Saved>[];
    try {
      await _run(done);
    } finally {
      _isRunning = false;
    }
    return done;
  }

  Future<void> _run(List<Saved> done) async {
    while (await _isOnline()) {
      final capture = await _queue.claimNext(_now());
      if (capture == null) return;
      final spokenAt = DateTime.fromMillisecondsSinceEpoch(capture.createdAt);
      try {
        final understood = await _read(capture.content, spokenAt);
        // The user may have sorted or removed it while the AI was reading.
        if (!await _queue.isClaimed(capture.id)) continue;
        final saved = _isOver(understood, spokenAt)
            ? null
            : await _saver.saveIfClear(understood, id: capture.id);
        if (saved == null) {
          await _queue.needsReview(capture.id);
        } else {
          // After an undo the user decides, or it would be saved again.
          done.add(await settle(capture.copyWith(status: 'review'), saved));
        }
      } on AiException catch (e) {
        switch (e.problem) {
          case AiProblem.answer:
            await _queue.needsReview(capture.id);
          case AiProblem.temporary:
            await _queue.recordFailure(capture);
            return; // The others would fail as well.
          case AiProblem.settings:
            await _queue.needsSettings(capture.id);
            return;
        }
      } catch (e) {
        // Counted, so that it cannot block the others for ever.
        logFailure('A waiting capture could not be read', e);
        await _queue.recordFailure(capture);
        return;
      }
    }
  }

  /// "Wake me at 7", read at 8: the user has to say what they want now. So
  /// does who said "tomorrow", if the reminder of that day would have come by
  /// now.
  bool _isOver(Understanding understood, DateTime spokenAt) {
    if (understood.action
        case CreateItem(
          draft: ItemDraft(
            :final time?,
            :final allDay,
            recurrence: null,
          )
        )) {
      final now = _now();
      return !time.isAfter(now) ||
          allDay &&
              isTooLateToRemind(time, now) &&
              !isTooLateToRemind(time, spokenAt);
    }
    return false;
  }
}
