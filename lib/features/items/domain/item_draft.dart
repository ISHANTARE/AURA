import '../../../database/app_database.dart';
import 'item_time.dart';
import 'recurrence.dart';

/// Everything the user can decide about an item, before it is saved.
class ItemDraft {
  const ItemDraft({
    required this.type,
    required this.title,
    this.notes,
    this.time,
    this.end,
    this.allDay = false,
    this.recurrence,
    this.place,
    this.priority = ItemPriority.medium,
    this.reminders,
    this.workspaceId,
    this.parentId,
    this.soundUri,
    this.transcript,
  });

  /// The saved item as a form to edit.
  factory ItemDraft.of(Item item, {required Set<int> reminders}) => ItemDraft(
        type: item.type,
        title: item.title,
        notes: item.notes,
        time: item.storedTime,
        end: item.storedEnd,
        allDay: item.isAllDay,
        recurrence: item.recurrence,
        place: item.location,
        priority: ItemPriority.parse(item.priority),
        // Without a time there was nothing to decide yet.
        reminders: item.storedTime == null || item.type == ItemType.note
            ? null
            : reminders,
        workspaceId: item.workspaceId,
        parentId: item.parentId,
        soundUri: item.soundUri,
        transcript: item.aiTranscript,
      );

  final ItemType type;
  final String title;
  final String? notes;

  /// When a task is due, an event starts or an alarm rings.
  final DateTime? time;

  /// When an event ends.
  final DateTime? end;

  /// The user gave a day but no time.
  final bool allDay;
  final Recurrence? recurrence;
  final String? place;
  final ItemPriority priority;

  /// Minutes before [time]. Null means that the user has not decided, so the
  /// standard from Settings counts.
  final Set<int>? reminders;
  final String? workspaceId;
  final String? parentId;
  final String? soundUri;
  final String? transcript;

  /// What will really be saved: a note has no reminder, and neither has an
  /// item without a time.
  Set<int> get effectiveReminders =>
      time == null || type == ItemType.note ? const {} : reminders ?? const {0};

  /// What the user still has to give, or null if this can be saved.
  String? get missing => switch (type) {
        ItemType.alarm => time == null ? 'Choose a time for the alarm' : null,
        ItemType.note => _text.isEmpty ? 'Write something first' : null,
        _ => title.trim().isEmpty ? 'Give it a name first' : null,
      };

  /// With a name, also if the user gave none to an alarm or a note.
  ItemDraft get named => title.trim().isNotEmpty
      ? this
      : copyWith(
          title: type == ItemType.alarm ? 'Alarm' : _text.split('\n').first);

  String get _text => '$title\n${notes ?? ''}'.trim();

  /// The same item at another time of day.
  ///
  /// It stays on the day that the user chose. If the clock chose the day, as
  /// for an alarm at 7:00, it is the next day on which the new time comes.
  ItemDraft at({
    required int hour,
    required int minute,
    required DateTime now,
  }) {
    final current = time;
    final day = current ?? now;
    final onDay = DateTime(day.year, day.month, day.day, hour, minute);
    if (type != ItemType.alarm) {
      return movedTo(current == null ? nextTimeLike(onDay, now) : onDay,
          allDay: false);
    }
    if (recurrence case final rule?) {
      return movedTo(rule.firstFrom(now, time: onDay), allDay: false);
    }
    final isChosen = current != null &&
        dayOf(current).isAfter(dayOf(now)) &&
        (allDay || dayOf(current) != dayOf(nextTimeLike(current, now)));
    return movedTo(isChosen ? onDay : nextTimeLike(onDay, now), allDay: false);
  }

  /// An alarm for a moment that has passed rings when the clock shows that
  /// time again. Anything else stays as it is.
  ItemDraft ringingAfter(DateTime now) {
    final time = this.time;
    return type != ItemType.alarm ||
            time == null ||
            recurrence != null ||
            time.isAfter(now)
        ? this
        : movedTo(nextTimeLike(time, now), allDay: allDay);
  }

  /// Whether the user wants a reminder, but every moment for it has passed.
  bool isTooLateToRemind(DateTime now) {
    final time = this.time;
    if (time == null ||
        recurrence != null ||
        type == ItemType.alarm ||
        effectiveReminders.isEmpty) {
      return false;
    }
    return !(allDay ? morningOf(time) : time).isAfter(now);
  }

  /// Moves the start and keeps the length of an event.
  ItemDraft movedTo(DateTime time, {required bool allDay}) {
    final (start, end) = (this.time, this.end);
    return copyWith(
      time: time,
      allDay: allDay,
      end: start == null || end == null || allDay
          ? null
          : time.add(end.difference(start)),
      clearEnd: allDay,
      reminders: allDay ? _wholeDays(reminders) : null,
    );
  }

  /// Whether this has the type, time and repetition of [other].
  bool hasPlanOf(ItemDraft other) =>
      type == other.type &&
      time == other.time &&
      end == other.end &&
      allDay == other.allDay &&
      recurrence == other.recurrence;

  ItemDraft withPlanOf(ItemDraft other) => copyWith(
        type: other.type,
        time: other.time,
        clearTime: other.time == null,
        end: other.end,
        clearEnd: other.end == null,
        allDay: other.allDay,
        recurrence: other.recurrence,
        clearRecurrence: other.recurrence == null,
      );

  /// Without a time, "30 minutes before" and "at the time" are the same.
  static Set<int>? _wholeDays(Set<int>? minutes) =>
      minutes?.map((m) => m ~/ _day * _day).toSet();

  static const _day = 24 * 60;

  ItemDraft copyWith({
    ItemType? type,
    String? title,
    String? notes,
    DateTime? time,
    bool clearTime = false,
    DateTime? end,
    bool clearEnd = false,
    bool? allDay,
    Recurrence? recurrence,
    bool clearRecurrence = false,
    String? place,
    ItemPriority? priority,
    Set<int>? reminders,
    String? workspaceId,
    bool clearWorkspace = false,
    String? soundUri,
    bool clearSound = false,
  }) =>
      ItemDraft(
        type: type ?? this.type,
        title: title ?? this.title,
        notes: notes ?? this.notes,
        time: clearTime ? null : time ?? this.time,
        end: clearTime || clearEnd ? null : end ?? this.end,
        allDay: !clearTime && (allDay ?? this.allDay),
        recurrence:
            clearTime || clearRecurrence ? null : recurrence ?? this.recurrence,
        place: place ?? this.place,
        priority: priority ?? this.priority,
        reminders: reminders ?? this.reminders,
        workspaceId: clearWorkspace ? null : workspaceId ?? this.workspaceId,
        parentId: parentId,
        soundUri: clearSound ? null : soundUri ?? this.soundUri,
        transcript: transcript,
      );
}
