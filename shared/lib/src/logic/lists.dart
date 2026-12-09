import '../models/enums.dart';
import '../models/list.dart';
import '../models/list_item.dart';
import '../models/list_part.dart';
import '../models/local_date.dart';
import '../models/reminder.dart';
import '../models/task.dart';
import 'recurrence.dart';

const _listTaskPrefix = 'list:';

/// The id a list item's reminders use in place of a task id.
String listTaskId(String itemId) => '$_listTaskPrefix$itemId';

/// Whether [taskId] stands for a list item (see [listReminderSources]).
bool isListTaskId(String taskId) => taskId.startsWith(_listTaskPrefix);

/// The list item behind [taskId], or null for a real task (or a class or
/// an exam).
String? listItemIdOf(String taskId) => switch (parseListTarget(taskId)) {
  ItemTarget(:final itemId) => itemId,
  _ => null,
};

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

/// An episode's (or a film's) length when the item doesn't say.
int defaultLengthMinutes(ListType type) => switch (type) {
  ListType.anime => 24,
  ListType.series => 45,
  ListType.films => 120,
  ListType.watchLater || ListType.custom => 0,
};

final class ListStats {
  const ListStats({
    required this.episodesThisMonth,
    required this.minutesWatched,
    required this.averageRating,
    required this.rated,
  });

  final int episodesThisMonth;

  /// Episodes logged times their length, plus watched films (each rewatch
  /// counts again).
  final int minutesWatched;

  /// On the 1 to 10 scale; null when nothing is rated.
  final double? averageRating;

  /// How many items have a rating.
  final int rated;
}

/// Stats over [items] (deleted ones are skipped) for the month of [month].
ListStats statsFor({
  required Iterable<TaskList> lists,
  required Iterable<ListItem> items,
  required Iterable<WatchLog> logs,
  required LocalDate month,
}) {
  final typeOf = {for (final l in lists) l.id: l.type};
  final live = {
    for (final i in items)
      if (!i.deleted) i.id: i,
  };
  int lengthOf(ListItem item) =>
      item.lengthMinutes ??
      defaultLengthMinutes(typeOf[item.listId] ?? ListType.custom);

  var episodes = 0;
  var minutes = 0;
  for (final log in logs) {
    final item = live[log.itemId];
    if (log.deleted || item == null) continue;
    minutes += log.episodes * lengthOf(item);
    if (log.day.year == month.year && log.day.month == month.month) {
      episodes += log.episodes;
    }
  }
  var ratingSum = 0;
  var rated = 0;
  for (final item in live.values) {
    if (typeOf[item.listId] == ListType.films &&
        (item.status == ItemStatus.completed || item.watchedOn != null)) {
      minutes += lengthOf(item) * (1 + item.rewatchCount);
    }
    if (item.rating case final r?) {
      ratingSum += r;
      rated++;
    }
  }
  return ListStats(
    episodesThisMonth: episodes,
    minutesWatched: minutes,
    averageRating: rated == 0 ? null : ratingSum / rated,
    rated: rated,
  );
}
