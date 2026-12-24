import 'package:connectivity_plus/connectivity_plus.dart';

/// Whether the phone has a network. That does not promise that a server can
/// be reached.
class Connection {
  const Connection();

  static final Connectivity _connectivity = Connectivity();

  Future<bool> isOnline() async =>
      _isOnline(await _connectivity.checkConnectivity());

  /// Fires when a network comes back.
  Stream<void> get restored =>
      _connectivity.onConnectivityChanged.where(_isOnline);

  static bool _isOnline(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);
}
