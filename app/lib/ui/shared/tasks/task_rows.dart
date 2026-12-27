import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../state/providers.dart';

/// One row of the task list: a section's header, one of its tasks, or the
/// Today strip (today's classes, new episodes and exams) under Today's
/// header.
final class TaskListRow {
  const TaskListRow.header(this.section) : index = -1;

  const TaskListRow.task(this.section, this.index);

  const TaskListRow.extras(this.section) : index = -2;

  const TaskListRow.classes(this.section) : index = -3;

  final TaskSection section;

  /// The task's place in its section; -1 for the header, -2 for the Today
  /// strip.
  final int index;

  bool get isHeader => index == -1;
  bool get isExtras => index == -2;

  /// This week's classes, as one row under the "Classes this week" header.
  bool get isClasses => index == -3;

  TaskEntry get entry => section.entries[index];

  /// Whether "My order" can move it: a task that isn't finished.
  bool get movable => index >= 0 && section.group != TaskGroup.completed;

  /// The first and last task of the section (for cards drawn in slices).
  bool get first => index == 0;
  bool get last => index == section.entries.length - 1;

  /// The row widget's key, so rows keep their state when the list changes.
  Key get key => isHeader
      ? ValueKey<TaskGroup>(section.group)
      : isExtras
      ? const ValueKey('today-extras')
      : isClasses
      ? const ValueKey('week-classes')
      : ValueKey(entry.task.id);
}

/// The rows of the task list, flattened from its sections.
///
/// Lists build their rows lazily from this (`ListView.builder`), so a list
/// of thousands of tasks only builds the rows on screen.
final class TaskListRows {
  TaskListRows(this.rows);

  final List<TaskListRow> rows;

  int get length => rows.length;
  bool get isEmpty => rows.isEmpty;
  TaskListRow operator [](int i) => rows[i];

  late final Map<Key, int> _indexByKey = {
    for (final (i, row) in rows.indexed) row.key: i,
  };

  /// Where the row with [key] is now, for `findChildIndexCallback`, so a row
  /// that moved keeps its state (a check box's animation, for example).
  int? indexOf(Key key) => _indexByKey[key];
}

/// The task list's rows: worked out once whenever the tasks, the filter,
/// the sort or the collapsed sections change, not on every build.
///
/// With the Today strip on (and no search or filter), new episodes and
/// exams get a row under Today's header, and Today shows even when no task
/// is due today. This week's classes get their own section after Today.
final taskListRowsProvider = Provider<AsyncValue<TaskListRows>>((ref) {
  final collapsed = ref.watch(collapsedGroupsProvider);
  final unfiltered = ref.watch(taskFilterProvider).isEmpty;
  final extras = ref.watch(todayExtrasProvider).isNotEmpty && unfiltered;
  final classCount = unfiltered
      ? ref.watch(weekClassesProvider.select((c) => c.length))
      : 0;
  return ref.watch(taskSectionsProvider).whenData((sections) {
    if (extras && !sections.any((s) => s.group == TaskGroup.today)) {
      final at = sections.indexWhere(
        (s) => s.group.index > TaskGroup.today.index,
      );
      sections = [...sections]
        ..insert(
          at < 0 ? sections.length : at,
          const TaskSection(TaskGroup.today, []),
        );
    }
    if (classCount > 0) {
      // Right after Today (or where Today would be).
      final at = sections.indexWhere(
        (s) => s.group.index > TaskGroup.today.index,
      );
      sections = [...sections]
        ..insert(
          at < 0 ? sections.length : at,
          TaskSection(TaskGroup.classes, const [], extraCount: classCount),
        );
    }
    return TaskListRows([
      for (final section in sections) ...[
        TaskListRow.header(section),
        if (!collapsed.contains(section.group)) ...[
          if (extras && section.group == TaskGroup.today)
            TaskListRow.extras(section),
          if (section.group == TaskGroup.classes) TaskListRow.classes(section),
          for (var i = 0; i < section.entries.length; i++)
            TaskListRow.task(section, i),
        ],
      ],
    ]);
  });
});
