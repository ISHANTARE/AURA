import 'package:flutter/services.dart';

/// The phone's own list of alarm sounds.
///
/// A sound is an address, null for the phone's default, or empty for silence.
abstract final class SoundChannel {
  static const _channel = MethodChannel('aura/sounds');

  /// Returns the choice, or null if the user went back.
  static Future<({String? sound})?> pick(String? current) async {
    final choice = await _channel
        .invokeMapMethod<String, String?>('pick', {'current': current});
    return choice == null ? null : (sound: choice['sound']);
  }

  /// The name of a sound, or null if the phone no longer has it.
  static Future<String?> title(String? sound) =>
      _channel.invokeMethod<String>('title', {'sound': sound});
}
