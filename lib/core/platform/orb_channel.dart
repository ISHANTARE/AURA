import 'package:flutter/services.dart';

/// The floating button over other apps, in `OrbService.kt`.
///
/// Android remembers whether the user switched it on, so that it can come back
/// after a restart without the app.
class OrbChannel {
  const OrbChannel();

  static const MethodChannel _channel = MethodChannel('aura/orb');

  Future<bool> _bool(String method, [Object? argument]) async =>
      await _channel.invokeMethod<bool>(method, argument) ?? false;

  /// Whether the user switched it on.
  Future<bool> isOn() => _bool('isOn');

  /// Whether AURA may draw over other apps.
  Future<bool> isAllowed() => _bool('isAllowed');

  Future<void> openPermission() => _channel.invokeMethod('openPermission');

  /// Shows the button in [color]. False if that is not allowed.
  Future<bool> turnOn(Color color) => _bool('turnOn', color.toARGB32());

  Future<void> turnOff() => _channel.invokeMethod('turnOff');

  Future<void> setColor(Color color) =>
      _channel.invokeMethod('setColor', color.toARGB32());
}
