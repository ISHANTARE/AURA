import 'package:flutter/foundation.dart';

/// Notes a failure that the user does not have to know about.
///
/// The text of an error can hold what the user wrote, so an app from the store
/// only notes its kind.
void logFailure(String what, Object error, [StackTrace? stack]) {
  debugPrint(kReleaseMode
      ? '$what: ${error.runtimeType}'
      : '$what: $error${stack == null ? '' : '\n$stack'}');
}
