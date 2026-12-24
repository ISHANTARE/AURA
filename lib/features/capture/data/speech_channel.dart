import 'package:flutter/services.dart';

/// Why nothing was understood.
enum SpeechProblem {
  /// Silence, or nothing that sounds like words.
  nothingHeard,
  noPermission,
  noConnection,

  /// The phone has no speech service, or it is switched off.
  unavailable,

  /// The speech service does not know the chosen language.
  language,
  other,
}

sealed class SpeechEvent {
  const SpeechEvent(this.session);

  /// The number passed to [SpeechChannel.start]. A late event of an earlier
  /// recording can be told apart by it.
  final int session;
}

/// The words so far. They can still change.
class SpeechPartial extends SpeechEvent {
  const SpeechPartial(super.session, this.text);
  final String text;
}

/// The final words. The microphone is off.
class SpeechResult extends SpeechEvent {
  const SpeechResult(super.session, this.text);
  final String text;
}

/// How loud it is, from 0 to 1.
class SpeechLevel extends SpeechEvent {
  const SpeechLevel(super.session, this.level);
  final double level;
}

/// It did not work. The microphone is off.
class SpeechFailure extends SpeechEvent {
  const SpeechFailure(super.session, this.problem);
  final SpeechProblem problem;
}

/// The phone's own speech service, through `SpeechChannel.kt`.
class SpeechChannel {
  const SpeechChannel();

  static const MethodChannel _methods = MethodChannel('aura/speech');
  static const EventChannel _events = EventChannel('aura/speech/events');

  Stream<SpeechEvent> get events => _events
      .receiveBroadcastStream()
      .map((e) => parseSpeechEvent(e as Map<Object?, Object?>));

  /// Whether this phone can turn speech into text at all.
  Future<bool> isAvailable() async =>
      await _methods.invokeMethod<bool>('isAvailable') ?? false;

  /// Starts to listen. [locale] such as "en-IN", or null for the phone's
  /// language.
  Future<void> start(int session, {String? locale}) =>
      _methods.invokeMethod('start', {'session': session, 'locale': locale});

  /// Stops listening. The result still follows.
  Future<void> stop() => _methods.invokeMethod('stop');

  /// Stops listening and throws away what was heard.
  Future<void> cancel() => _methods.invokeMethod('cancel');
}

SpeechEvent parseSpeechEvent(Map<Object?, Object?> map) {
  final session = map['session'] as int? ?? -1;
  return switch (map['type']) {
    'partial' => SpeechPartial(session, map['text'] as String? ?? ''),
    'result' => SpeechResult(session, map['text'] as String? ?? ''),
    'level' => SpeechLevel(session, (map['level'] as num? ?? 0).toDouble()),
    _ => SpeechFailure(
        session,
        SpeechProblem.values
                .where((p) => p.name == map['problem'])
                .firstOrNull ??
            SpeechProblem.other),
  };
}
