import '../models/enums.dart';
import '../models/list_item.dart';
import '../models/local_date.dart';
import '../models/reminder.dart';
import '../models/task.dart';
import 'recurrence.dart';
import 'text_fold.dart';

const _listTaskPrefix = 'list:';

/// The id a list item's reminders use in place of a task id.
String listTaskId(String itemId) => '$_listTaskPrefix$itemId';

/// Whether [taskId] stands for a list item (see [listReminderSources]).
bool isListTaskId(String taskId) => taskId.startsWith(_listTaskPrefix);

/// The id a class time's reminders and calendar entries use.
String classTaskId(String subjectId, String slotId) =>
    '${_listTaskPrefix}class:$subjectId:$slotId';

/// The id an exam's reminder and calendar entry use.
String examTaskId(String gradeItemId) => '${_listTaskPrefix}exam:$gradeItemId';

/// What a `list:` id stands for.
sealed class ListTarget {
  const ListTarget();
}

/// A list item (a continuing series).
final class ItemTarget extends ListTarget {
  const ItemTarget(this.itemId);

  final String itemId;

  @override
  bool operator ==(Object other) =>
      other is ItemTarget && other.itemId == itemId;

  @override
  int get hashCode => itemId.hashCode;
}

/// One weekly class time of a subject.
final class ClassTarget extends ListTarget {
  const ClassTarget(this.subjectId, this.slotId);

  final String subjectId;
  final String slotId;

  @override
  bool operator ==(Object other) =>
      other is ClassTarget &&
      other.subjectId == subjectId &&
      other.slotId == slotId;

  @override
  int get hashCode => Object.hash(subjectId, slotId);
}

/// An exam (a grade item with a date).
final class ExamTarget extends ListTarget {
  const ExamTarget(this.gradeItemId);

  final String gradeItemId;

  @override
  bool operator ==(Object other) =>
      other is ExamTarget && other.gradeItemId == gradeItemId;

  @override
  int get hashCode => gradeItemId.hashCode;
}

/// What [taskId] stands for; null for a real task.
ListTarget? parseListTarget(String taskId) {
  if (!isListTaskId(taskId)) return null;
  final rest = taskId.substring(_listTaskPrefix.length);
  if (rest.startsWith('class:')) {
    final parts = rest.substring(6).split(':');
    return parts.length == 2 ? ClassTarget(parts[0], parts[1]) : null;
  }
  if (rest.startsWith('exam:')) return ExamTarget(rest.substring(5));
  return ItemTarget(rest);
}

/// Continuing series with their reminder on, as tasks and reminders the
/// notification planners (`planNotifications`, `buildPushPlan`) understand.
///
/// They're built in memory and never stored, so their ids stay the same
/// for ever and older apps see nothing. The task id is [listTaskId]; the
/// planner marks their notifications `projected` (no Done button).
({List<Task> tasks, List<Reminder> reminders}) listReminderSources(
  Iterable<ListItem> items, {
  required LocalDate today,
  required String Function(ListItem item) title,
}) {
  final tasks = <Task>[];
  final reminders = <Reminder>[];
  for (final item in items) {
    final schedule = item.schedule;
    if (item.deleted || schedule == null || !schedule.remind) continue;
    final rule = RecurrenceRule.tryParse(schedule.rule);
    if (rule == null) continue;
    final next = rule.nextAfter(today.addDays(-1));
    if (next == null) continue;
    final id = listTaskId(item.id);
    tasks.add(
      Task(
        id: id,
        title: title(item),
        dueDate: next,
        dueTimeMinutes: schedule.minutes,
        recurrenceRule: schedule.rule,
        createdAt: item.createdAt,
        updatedAt: item.updatedAt,
      ),
    );
    reminders.add(
      Reminder(
        id: '$id:r',
        taskId: id,
        kind: ReminderKind.time,
        minutesBeforeDue: 0,
        updatedAt: item.updatedAt,
      ),
    );
  }
  return (tasks: tasks, reminders: reminders);
}

/// The [items] whose title contains [query], ignoring case, Arabic spelling
/// variants and the spaces around it; none for an empty query. The Lists tab's search, over the
/// items it already has.
List<ListItem> searchListItems(Iterable<ListItem> items, String query) {
  final needle = foldText(query.trim());
  if (needle.isEmpty) return const [];
  return [
    for (final item in items)
      if (foldText(item.title).contains(needle)) item,
  ];
}
