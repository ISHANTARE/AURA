/// How an alert reaches the user. The names are also used on the Kotlin side,
/// in `Alert.kt`.
enum AlertKind {
  /// Rings until it is stopped.
  alarm,

  /// A notification with "Done" and "Snooze".
  reminder,

  /// The morning summary.
  briefing,

  /// A hint about something that has been waiting.
  nudge,
}

/// One notification that Android keeps for us, whether or not the app runs.
class Alert {
  const Alert({
    required this.id,
    required this.at,
    required this.kind,
    required this.title,
    required this.body,
    required this.route,
    this.itemId,
    this.dueAt,
    this.isAllDay = false,
    this.repeatDays = const {},
    this.soundUri,
  });

  /// Stays the same between plans, so an unchanged alert is left alone.
  final String id;
  final DateTime at;
  final AlertKind kind;
  final String title;
  final String body;

  /// The screen that a tap opens.
  final String route;
  final String? itemId;

  /// The occurrence this is about, so that "Done" completes the right one.
  final DateTime? dueAt;

  /// Only the day of [dueAt] counts.
  final bool isAllDay;

  /// Weekdays on which Android repeats it by itself, at the time of [at].
  /// Empty for once.
  final Set<int> repeatDays;
  final String? soundUri;

  Map<String, Object?> toMap() => {
        'id': id,
        'at': at.millisecondsSinceEpoch,
        'kind': kind.name,
        'title': title,
        'body': body,
        'route': route,
        'itemId': itemId,
        'dueAt': dueAt?.millisecondsSinceEpoch,
        'isAllDay': isAllDay,
        // Bit 0 is Monday.
        'repeatDays': repeatDays.fold<int>(0, (bits, d) => bits | 1 << (d - 1)),
        'soundUri': soundUri,
      };

  @override
  String toString() => 'Alert($id at $at)';
}
