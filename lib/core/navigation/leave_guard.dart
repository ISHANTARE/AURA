import 'package:flutter/material.dart';

/// A page or a sheet that may hold something unsaved. It is closed with Back,
/// and by a notification that leads somewhere else, only after [onLeave]
/// agrees.
class LeaveGuard extends StatefulWidget {
  const LeaveGuard({
    super.key,
    required this.isUnsaved,
    required this.onLeave,
    required this.child,
  });

  /// Whether leaving now would lose something.
  final bool isUnsaved;

  /// Saves it, or asks the user. Returns whether the page may be closed.
  final Future<bool> Function() onLeave;
  final Widget child;

  static final _open = <_LeaveGuardState>[];

  /// Asks every open page, the one in front first. Returns whether all of them
  /// may be closed.
  static Future<bool> mayLeaveAll() => _ask((route) => true);

  /// The same for the sheets on top of the page in front.
  static Future<bool> mayLeaveSheets() => _ask((route) => route is! PageRoute);

  static Future<bool> _ask(bool Function(Route<Object?> route) isMeant) async {
    for (final guard in _open.reversed.toList()) {
      if (!guard.mounted) continue;
      final route = ModalRoute.of(guard.context);
      // One that is on its way out has been asked.
      if (route == null || !route.isActive || !isMeant(route)) continue;
      if (!await guard._mayLeave()) return false;
    }
    return true;
  }

  @override
  State<LeaveGuard> createState() => _LeaveGuardState();
}

class _LeaveGuardState extends State<LeaveGuard> {
  Future<bool>? _answer;

  @override
  void initState() {
    super.initState();
    LeaveGuard._open.add(this);
  }

  @override
  void dispose() {
    LeaveGuard._open.remove(this);
    super.dispose();
  }

  /// Asks once, however often Back is pressed.
  Future<bool> _mayLeave() async {
    if (!widget.isUnsaved) return true;
    return _answer ??= widget.onLeave().whenComplete(() => _answer = null);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !widget.isUnsaved,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop || _answer != null) return;
          if (await _mayLeave() && context.mounted) closePage(context);
        },
        child: widget.child,
      );
}

/// Closes the page of [context], unless it is on its way out already. Two taps
/// in a row must not close the page below as well.
void closePage<T>(BuildContext context, [T? result]) {
  if (ModalRoute.of(context)?.isCurrent ?? false) {
    Navigator.of(context).pop(result);
  }
}
