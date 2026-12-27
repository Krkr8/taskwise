import '../models/enums.dart';
import '../models/place.dart';
import '../models/reminder.dart';
import '../models/task.dart';
import 'location_plan.dart' show hasRung;
import 'push_plan.dart';

/// A location reminder at a saved place, for a web device: a web page can't
/// watch the location, so the server sends this when the iPhone's Shortcut
/// says the person arrived or left (docs/iphone-location-reminders.md).
final class PlacePlanItem {
  const PlacePlanItem({
    required this.placeId,
    required this.trigger,
    required this.taskId,
    required this.title,
    required this.body,
  });

  final String placeId;
  final LocationTrigger trigger;
  final String taskId;
  final String title;
  final String body;

  Map<String, Object?> toJson() => {
    'placeId': placeId,
    'trigger': trigger.name,
    'taskId': taskId,
    'title': title,
    'body': body,
  };
}

/// Most items a web device may have (the server's limit).
const maxPlacePlanItems = 200;

/// The location reminders of one web device ([notifiesDevice] says which
/// tasks notify on it): open tasks at **saved** places. A spot picked on the
/// map for one task has no Shortcut, so it's left out, and so is a reminder
/// that rings only once and did. The hours aren't in the plan: the server
/// reads them from the reminder itself (server/src/push/places.ts).
List<PlacePlanItem> buildPlacePlan({
  required Iterable<Task> tasks,
  required Iterable<Reminder> reminders,
  required Iterable<Place> places,
  required bool Function(Task) notifiesDevice,
  required String Function(Place, LocationTrigger) body,
}) {
  final open = {
    for (final t in tasks)
      if (!t.done && !t.deleted && notifiesDevice(t)) t.id: t,
  };
  final placesById = {
    for (final p in places)
      if (!p.deleted) p.id: p,
  };
  // Sorted by id, so that the same data always makes the same list.
  final items = <String, PlacePlanItem>{};
  for (final r in reminders) {
    if (r.deleted || r.kind != ReminderKind.location || hasRung(r)) continue;
    final task = open[r.taskId];
    final place = placesById[r.placeId];
    if (task == null || place == null) continue;
    final trigger = r.trigger ?? LocationTrigger.arrive;
    items['${place.id}|${trigger.name}|${task.id}'] = PlacePlanItem(
      placeId: place.id,
      trigger: trigger,
      taskId: task.id,
      title: task.title,
      body: body(place, trigger),
    );
  }
  final keys = items.keys.toList()..sort();
  return [for (final key in keys.take(maxPlacePlanItems)) items[key]!];
}

/// Tells whether a plan changed since the last upload.
String placePlanHash(List<PlacePlanItem> items) => stableHash([
  for (final i in items)
    '${i.placeId}|${i.trigger.name}|${i.taskId}|${i.title}|${i.body}\n',
]);
