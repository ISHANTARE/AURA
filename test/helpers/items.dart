import 'package:aura/database/app_database.dart';
import 'package:aura/features/items/domain/item_time.dart';

/// An open item with only what a test cares about.
Item makeItem({
  String id = 'item',
  ItemType type = ItemType.task,
  String? title,
  DateTime? time,
  DateTime? end,
  bool allDay = false,
  String? repeat,
  String status = 'pending',
  String priority = 'medium',
  String? notes,
  String? place,
  String? parentId,
  String? workspaceId,
  DateTime? snoozedUntil,
  DateTime? updatedAt,
}) {
  final ms = time?.millisecondsSinceEpoch;
  return Item(
    id: id,
    title: title ?? id,
    category: type.category,
    kind: type.kind,
    fireAt: type == ItemType.alarm ? ms : null,
    deadline: type == ItemType.task ? ms : null,
    startTime: type == ItemType.event ? ms : null,
    endTime: end?.millisecondsSinceEpoch,
    isAllDay: allDay,
    isRecurring: repeat != null,
    recurrenceRule: repeat,
    status: status,
    priority: priority,
    notes: notes,
    location: place,
    parentId: parentId,
    workspaceId: workspaceId,
    snoozedUntil: snoozedUntil?.millisecondsSinceEpoch,
    createdAt: 0,
    updatedAt: updatedAt?.millisecondsSinceEpoch ?? 0,
  );
}
