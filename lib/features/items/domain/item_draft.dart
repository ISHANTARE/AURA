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
