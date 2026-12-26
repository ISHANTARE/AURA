import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/log.dart';
import '../../../core/providers.dart';
import '../../../core/settings/app_settings.dart';
import '../../../database/app_database.dart';
import '../../items/domain/item_draft.dart';
import '../../items/domain/item_service.dart';
import '../../items/domain/item_time.dart';
import '../data/ai_client.dart';
import '../data/capture_reader.dart';
import '../data/connection.dart';
import '../data/speech_channel.dart';
import '../domain/capture_action.dart';
import '../domain/capture_saver.dart';
import '../domain/local_parser.dart';
import '../domain/capture_consent.dart';
import '../domain/waiting_captures.dart';

final speechProvider = Provider((ref) => const SpeechChannel());
final captureReaderProvider = Provider((ref) => const CaptureReader());
final connectionProvider = Provider((ref) => const Connection());

final captureSaverProvider = Provider((ref) => CaptureSaver(
      ref.watch(databaseProvider),
      ref.watch(itemServiceProvider),
      ref.watch(workspaceServiceProvider),
    ));

final waitingCapturesProvider = Provider((ref) {
  final db = ref.watch(databaseProvider);
  final reader = ref.watch(captureReaderProvider);
  return WaitingCaptures(
    db.offlineQueueDao,
    ref.watch(captureSaverProvider),
    read: (text, spokenAt) async => reader.read(
      text,
      spokenAt: spokenAt,
      workspaces: [for (final w in await db.workspaceDao.getAll()) w.name],
    ),
    isOnline: () async =>
        !await CaptureReader.usesAi() ||
        await ref.read(connectionProvider).isOnline(),
  );
});

/// Asks Android for the microphone. A provider, so that tests can answer.
final microphoneProvider = Provider<Future<bool> Function()>(
    (ref) => () async => (await Permission.microphone.request()).isGranted);

/// Kept apart from the state, because it changes many times a second.
final microphoneLevelProvider = StateProvider.autoDispose<double>((ref) => 0);

/// Where a capture stands.
sealed class CaptureState {
  const CaptureState();
}

/// The sheet has just opened, and it is not clear yet whether AURA can listen.
class CapturePreparing extends CaptureState {
  const CapturePreparing();
}

/// Nothing is going on: the user can speak or type. [problem] says why the
/// last attempt ended here.
class CaptureReady extends CaptureState {
  const CaptureReady({
    this.text = '',
    this.problem,
    this.isRefused = false,
    this.needsConsent = false,
  });

  final String text;
  final String? problem;

  /// Only the settings of the phone can allow the microphone now.
  final bool isRefused;

  /// The user has to agree before the microphone may be used.
  final bool needsConsent;
}

class CaptureListening extends CaptureState {
  const CaptureListening(this.text);

  /// The words so far.
  final String text;
}

/// The words are being turned into an action.
class CaptureReading extends CaptureState {
  const CaptureReading(this.text);

  final String text;
}

/// The user has to look before something is saved.
class CaptureReview extends CaptureState {
  const CaptureReview(this.text, this.understood);

  final String text;
  final Understanding understood;
}

class CaptureSaved extends CaptureState {
  const CaptureSaved(this.saved);

  final Saved saved;
}

/// There is no connection. AURA reads it later.
class CaptureWaits extends CaptureState {
  const CaptureWaits(this.text);

  final String text;
}

final captureProvider =
    NotifierProvider.autoDispose<CaptureController, CaptureState>(
        CaptureController.new);

/// The review in which the user has corrected something.
final correctedReviewProvider = StateProvider<CaptureReview?>((_) => null);

/// Whether closing the sheet now would lose a correction.
final isCorrectedProvider = Provider.autoDispose((ref) =>
    identical(ref.watch(correctedReviewProvider), ref.watch(captureProvider)));

/// One capture from the first word until it is saved.
class CaptureController extends AutoDisposeNotifier<CaptureState> {
  /// Goes up with every step, so that a late answer of an earlier one is
  /// recognised and ignored.
  int _turn = 0;
  StreamSubscription<SpeechEvent>? _speech;
  Timer? _patience;
  AiRequest? _request;
  bool _isDisposed = false;

  /// The sheet is closed. What is being saved now is what the user wanted.
  bool _hasLeft = false;

  /// What the user is typing and has not sent.
  String draft = '';

  /// What was heard since the microphone is on.
  String _heard = '';

  @override
  CaptureState build() {
    _isDisposed = _hasLeft = false;
    _isSaving = false;
    _waiting = null;
    draft = '';
    final speech = ref.watch(speechProvider);
    ref.onDispose(() {
      _isDisposed = true;
      _stopEverything(speech);
    });
    return const CapturePreparing();
  }

  void _stopEverything(SpeechChannel speech) {
    _turn++;
    _patience?.cancel();
    _request?.cancel();
    if (_speech != null) {
      _speech?.cancel();
      _speech = null;
      speech.cancel().ignore();
    }
  }

  bool _isCurrent(int turn) => !_isDisposed && turn == _turn;

  // ── Speaking ──────────────────────────────────────────────────────────────

  Future<void> listen() async {
    final speech = ref.read(speechProvider);
    _stopEverything(speech);
    final turn = _turn;
    if (!await CaptureConsent.isGiven()) {
      if (_isCurrent(turn)) state = const CaptureReady(needsConsent: true);
      return;
    }
    if (!await ref.read(microphoneProvider)()) {
      if (_isCurrent(turn)) {
        _fail(
            'AURA may not use the microphone. You can type instead, or '
            'allow it in the settings of the phone.',
            isRefused: true);
      }
      return;
    }
    if (!_isCurrent(turn)) return;
    _heard = '';
    state = CaptureListening(_wordsSoFar);
    _speech = speech.events.where((e) => e.session == turn).listen(_onSpeech,
        onError: (_) => _onSpeechFailed(SpeechProblem.other));
    try {
      await speech.start(turn, locale: ref.read(settingsProvider).voiceLocale);
    } catch (e) {
      logFailure('Speech did not start', e);
      if (_isCurrent(turn)) _onSpeechFailed(SpeechProblem.unavailable);
    }
  }

  Future<void> agreeAndListen() async {
    await CaptureConsent.set(true);
    await listen();
  }

  /// The user has finished speaking.
  Future<void> stopListening() async {
    if (state is! CaptureListening) return;
    final turn = _turn;
    // Some speech services never answer. Then the words so far have to do.
    _patience?.cancel();
    _patience = Timer(const Duration(seconds: 4), () {
      if (_isCurrent(turn)) _onHeard('');
    });
    try {
      await ref.read(speechProvider).stop();
    } catch (e) {
      logFailure('Speech did not stop', e);
      if (_isCurrent(turn)) _onHeard('');
    }
  }

  /// Speaking adds to what was typed before.
  String get _wordsSoFar => '${draft.trim()} $_heard'.trim();

  void _onSpeech(SpeechEvent event) {
    switch (event) {
      case SpeechLevel(:final level):
        ref.read(microphoneLevelProvider.notifier).state = level;
      case SpeechPartial(:final text):
        if (text.isEmpty) return;
        _heard = text.trim();
        state = CaptureListening(_wordsSoFar);
      case SpeechResult(:final text):
        _onHeard(text);
      case SpeechFailure(:final problem):
        // The words so far are better than an error.
        _heard.isEmpty ? _onSpeechFailed(problem) : _onHeard('');
    }
  }

  /// The user has finished. An empty [text] means the words so far.
  void _onHeard(String text) {
    if (text.trim().isNotEmpty) _heard = text.trim();
    if (_heard.isEmpty) return _onSpeechFailed(SpeechProblem.nothingHeard);
    unawaited(submit(_wordsSoFar));
  }

  void _onSpeechFailed(SpeechProblem problem) => _fail(switch (problem) {
        SpeechProblem.nothingHeard => 'Nothing was heard. Try again, or type.',
        SpeechProblem.noPermission =>
          'The speech service of this phone may not use the microphone.',
        SpeechProblem.noConnection =>
          'The speech service of this phone needs a connection. You can type '
              'instead.',
        SpeechProblem.unavailable =>
          'This phone has no speech service. You can type instead.',
        SpeechProblem.language =>
          'The speech service does not know the language you chose. You can '
              'change it in Settings.',
        SpeechProblem.other => 'That did not work. Try again, or type.',
      });

  /// Back to the words, with a reason.
  void _fail(String problem, {bool isRefused = false}) {
    _stopEverything(ref.read(speechProvider));
    state = CaptureReady(text: draft, problem: problem, isRefused: isRefused);
  }

  // ── Understanding ─────────────────────────────────────────────────────────

  /// Sorts a capture that waited for a connection. The user always sees it
  /// before it is saved.
  Future<void> sort(OfflineQueue capture) {
    _waiting = capture;
    ref.read(waitingCapturesProvider).hold(capture).ignore();
    return submit(capture.content);
  }

  /// The waiting capture that this is about. It goes when something is saved.
  OfflineQueue? _waiting;

  /// Works out what [text] asks for. Saves it if nothing had to be guessed.
  Future<void> submit(String text) async {
    final words = text.trim();
    if (words.isEmpty || state is CaptureReading) return;
    _stopEverything(ref.read(speechProvider));
    final turn = _turn;
    final request = _request = AiRequest();
    final waiting = _waiting;
    // "Tomorrow" counts from when it was said, unless it is said anew.
    final now = waiting == null || words != waiting.content
        ? DateTime.now()
        : DateTime.fromMillisecondsSinceEpoch(waiting.createdAt);
    draft = words;
    state = CaptureReading(words);

    final workspaces = [
      for (final w in await ref.read(databaseProvider).workspaceDao.getAll())
        w.name,
    ];
    if (!_isCurrent(turn)) return;
    Understanding onPhone() =>
        parseLocally(words, now: now, workspaces: workspaces);

    final saver = ref.read(captureSaverProvider);
    Understanding understood;
    try {
      final canSend = !await CaptureReader.usesAi() ||
          await ref.read(connectionProvider).isOnline();
      if (!_isCurrent(turn)) return;
      if (canSend) {
        understood = await ref.read(captureReaderProvider).read(words,
            spokenAt: now, workspaces: workspaces, request: request);
      } else {
        understood = onPhone();
        final hasTime = switch (understood.action) {
          CreateItem(:final draft) => draft.time != null,
          _ => false,
        };
        if (!_isPlain(understood) && (hasTime || waiting != null)) {
          // Its time may come before there is a connection.
          understood = Understanding(understood.action,
              isSure: false,
              notice: 'There is no connection, so this was read without AI. '
                  'Please check it.');
        } else if (!_isPlain(understood)) {
          await ref.read(waitingCapturesProvider).add(words, now);
          if (_isCurrent(turn)) state = CaptureWaits(words);
          show().ignore();
          return;
        }
      }
    } on AiException catch (e) {
      final local = onPhone();
      understood = Understanding(local.action,
          isSure: false,
          notice: '${e.message} This was read without AI, so please check it.');
    } catch (e) {
      logFailure('Reading failed', e);
      understood = Understanding(onPhone().action,
          isSure: false, notice: 'Please check this before it is saved.');
    }
    if (!_isCurrent(turn)) return;
    try {
      understood = await _orAsNew(understood, onPhone);
      if (!_isCurrent(turn)) return;
      _isSaving = true;
      final saved =
          waiting == null ? await saver.saveIfClear(understood) : null;
      if (!_isCurrent(turn)) {
        // "Cancel" was pressed at the last moment.
        if (!_hasLeft) await saved?.undo?.call();
        return;
      }
      state = saved == null
          ? CaptureReview(words, understood)
          : CaptureSaved(saved);
      if (saved != null) show().ignore();
    } catch (e) {
      logFailure('Saving failed', e);
      if (_isCurrent(turn)) _fail('It could not be saved. Please try again.');
    } finally {
      _isSaving = false;
    }
  }

  /// "Cancel the subscription" is a task, unless something has that name.
  Future<Understanding> _orAsNew(
      Understanding understood, Understanding Function() onPhone) async {
    final action = understood.action;
    if (action is! DeleteByName || action.kind != DeleteKind.item) {
      return understood;
    }
    final local = onPhone().action;
    final otherwise =
        action.otherwise ?? (local is DeleteByName ? local.otherwise : null);
    if (otherwise == null) return understood;
    final matches = await ref.read(captureSaverProvider).findItems(action.name);
    return matches.isEmpty
        ? Understanding(otherwise.action,
            isSure: false,
            notice: 'Nothing is called “${action.name}”, so this would be new.')
        : Understanding(
            DeleteByName(action.kind, action.name, otherwise: otherwise),
            isSure: false,
            notice: understood.notice);
  }

  /// Whether the phone found a time or a note by itself. Anything else may be
  /// more than it seems, for example in another language.
  static bool _isPlain(Understanding understood) =>
      understood.isSure &&
      switch (understood.action) {
        CreateItem(:final draft) =>
          draft.time != null || draft.type == ItemType.note,
        _ => false,
      };

  // ── Deciding ──────────────────────────────────────────────────────────────

  /// Runs what the user confirmed. A second tap while it runs does nothing.
  ///
  /// [action] gets the id of the waiting capture, if this is about one, so
  /// that it is saved only once even if the app is closed in between.
  Future<void> confirm(
      Future<Saved> Function(CaptureSaver saver, String? id) action) async {
    if (_isSaving || state is! CaptureReview) return;
    _isSaving = true;
    final turn = _turn;
    try {
      var saved = await action(ref.read(captureSaverProvider), _waiting?.id);
      final waiting = _waiting;
      if (waiting != null) {
        saved = await ref.read(waitingCapturesProvider).settle(waiting, saved);
      }
      if (_isCurrent(turn)) state = CaptureSaved(saved);
    } catch (e) {
      logFailure('Saving failed', e);
      if (_isCurrent(turn)) _fail('It could not be saved. Please try again.');
    } finally {
      _isSaving = false;
    }
  }

  bool _isSaving = false;

  /// The user did not want to delete anything.
  void reviewAsNew() {
    if (state
        case CaptureReview(
          :final text,
          understood: Understanding(
            action: DeleteByName(:final otherwise?),
          ),
        )) {
      state = CaptureReview(text, otherwise);
    }
  }

  /// Keeps the words as they are, when AURA cannot do what they ask.
  Future<void> saveAsNote(String text) => confirm((saver, id) => saver.saveItem(
      ItemDraft(type: ItemType.note, title: text, transcript: text),
      id: id));

  /// Back to the words, to change them or to say something else.
  void edit(String text) {
    _stopEverything(ref.read(speechProvider));
    draft = text;
    state = CaptureReady(text: text);
  }

  /// What would be lost if this ended now.
  String get _unsavedWords => switch (state) {
        _ when _isSaving => '',
        CaptureReady() => draft,
        CaptureListening(:final text) || CaptureReading(:final text) => text,
        CaptureReview(
          :final text,
          understood: Understanding(action: CreateItem()),
        ) =>
          text,
        _ => '',
      }
          .trim();

  /// The sheet is being closed. Words that would be lost are kept on Home.
  /// Returns how to throw them away, or null if there was nothing to keep.
  Future<Undo?> leave() async {
    _hasLeft = true;
    final waitingCaptures = ref.read(waitingCapturesProvider);
    final waiting = _waiting;
    final words = _unsavedWords;
    final isOpen = !_isSaving && state is! CaptureSaved;
    _stopEverything(ref.read(speechProvider));
    final now = DateTime.now();
    if (waiting != null) {
      if (isOpen) {
        await waitingCaptures.letGo(words.isEmpty || words == waiting.content
            ? waiting
            : waiting.copyWith(
                content: words, createdAt: now.millisecondsSinceEpoch));
      }
      return null;
    }
    return words.isEmpty ? null : waitingCaptures.keep(words, now);
  }

  /// The app is out of sight. The microphone must not stay on behind another
  /// app, and Android may end this one, so the words are kept until [show].
  void hide() {
    if (state is CapturePreparing || state is CaptureListening) {
      edit(_wordsSoFar);
    }
    // A capture from Home is there anyway.
    final words = _waiting == null ? _unsavedWords : '';
    if (words.isEmpty) return;
    _throwAway = ref.read(waitingCapturesProvider).keep(words, DateTime.now())
      ..ignore();
  }

  Future<Undo>? _throwAway;

  /// The user is back and has the words on the screen, or they are saved.
  Future<void> show() async {
    final throwAway = _throwAway;
    _throwAway = null;
    await (await throwAway)?.call();
  }
}

/// Captures that wait for a connection or for the user.
final waitingListProvider = StreamProvider<List<OfflineQueue>>(
    (ref) => ref.watch(databaseProvider).offlineQueueDao.waiting().watch());
