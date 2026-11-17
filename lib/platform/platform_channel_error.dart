/// Typed errors surfaced by AURA platform channel calls.
enum PlatformChannelErrorCode {
  permissionDenied,
  serviceUnavailable,
  notInitialized,
  timeout,
  unknown,
}

class PlatformChannelError implements Exception {
  final PlatformChannelErrorCode code;
  final String message;
  final Object? details;

  const PlatformChannelError({
    required this.code,
    required this.message,
    this.details,
  });

  factory PlatformChannelError.fromPlatformException(dynamic exception) {
    final codeStr = exception.code?.toString().toUpperCase() ?? '';
    final msg = exception.message?.toString() ?? 'An unknown platform error occurred';

    PlatformChannelErrorCode mappedCode;
    if (codeStr.contains('PERM') || codeStr.contains('DENIED')) {
      mappedCode = PlatformChannelErrorCode.permissionDenied;
    } else if (codeStr.contains('UNAVAILABLE') || codeStr.contains('NOT_FOUND')) {
      mappedCode = PlatformChannelErrorCode.serviceUnavailable;
    } else if (codeStr.contains('INIT')) {
      mappedCode = PlatformChannelErrorCode.notInitialized;
    } else if (codeStr.contains('TIMEOUT')) {
      mappedCode = PlatformChannelErrorCode.timeout;
    } else {
      mappedCode = PlatformChannelErrorCode.unknown;
    }

    return PlatformChannelError(
      code: mappedCode,
      message: msg,
      details: exception.details,
    );
  }

  @override
  String toString() => 'PlatformChannelError($code, message: $message)';
}

