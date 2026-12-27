import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../data/app_settings.dart';
import '../data/db/app_database.dart';
import '../data/repositories/category_repository.dart';
import '../data/repositories/device_repository.dart';
import '../data/repositories/lesson_repository.dart';
import '../data/repositories/list_repository.dart';
import '../data/repositories/place_repository.dart';
import '../data/repositories/reminder_repository.dart';
import '../data/repositories/repository_base.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/task_repository.dart';

// ------------------------------------------------------------ infrastructure

/// The open database. Overridden in `main()` (and in tests).
final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('databaseProvider must be overridden'),
);

/// This install's device id. Overridden in `main()` (and in tests).
final deviceIdProvider = Provider<String>(
  (ref) => throw UnimplementedError('deviceIdProvider must be overridden'),
);

/// Settings loaded before the first frame, so the app opens with the right
/// theme and language instead of flashing the defaults.
final initialSettingsProvider = Provider<AppSettings>(
  (ref) => const AppSettings(),
);

final clockProvider = Provider<Clock>((ref) => DateTime.now);

final taskRepositoryProvider = Provider(
  (ref) => TaskRepository(
    ref.watch(databaseProvider),
    deviceId: ref.watch(deviceIdProvider),
    clock: ref.watch(clockProvider),
  ),
);

final listRepositoryProvider = Provider(
  (ref) => ListRepository(
    ref.watch(databaseProvider),
    deviceId: ref.watch(deviceIdProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// The Lists tab (1.9.0).
final listsProvider = StreamProvider<List<TaskList>>(
  (ref) => ref.watch(listRepositoryProvider).watchLists(),
);

// The providers for one list, item, semester, subject or task close with
// the last screen that shows it (autoDispose, M22): kept open, a long
// session would re-run a query for every one it ever opened at each change.
final listItemsProvider = StreamProvider.autoDispose
    .family<List<ListItem>, String>(
      (ref, listId) => ref.watch(listRepositoryProvider).watchItems(listId),
    );

final allListItemsProvider = StreamProvider<List<ListItem>>(
  (ref) => ref.watch(listRepositoryProvider).watchAllItems(),
);

final listItemProvider = StreamProvider.autoDispose.family<ListItem?, String>(
  (ref, id) => ref.watch(listRepositoryProvider).watchItem(id),
);

final listPartsProvider = StreamProvider.autoDispose
    .family<List<ListPart>, String>(
      (ref, itemId) => ref.watch(listRepositoryProvider).watchParts(itemId),
    );

// ---------------------------------------------------------------- lessons

final lessonRepositoryProvider = Provider(
  (ref) => LessonRepository(
    ref.watch(databaseProvider),
    deviceId: ref.watch(deviceIdProvider),
    clock: ref.watch(clockProvider),
  ),
);

final semestersProvider = StreamProvider<List<Semester>>(
  (ref) => ref.watch(lessonRepositoryProvider).watchSemesters(),
);

final semesterProvider = StreamProvider.autoDispose.family<Semester?, String>(
  (ref, id) => ref.watch(lessonRepositoryProvider).watchSemester(id),
);

/// Live subjects of live semesters.
final allSubjectsProvider = StreamProvider<List<Subject>>(
  (ref) => ref.watch(lessonRepositoryProvider).watchSubjects(),
);

final subjectsProvider = StreamProvider.autoDispose
    .family<List<Subject>, String>(
      (ref, semesterId) =>
          ref.watch(lessonRepositoryProvider).watchSubjects(semesterId),
    );

final subjectProvider = StreamProvider.autoDispose.family<Subject?, String>(
  (ref, id) => ref.watch(lessonRepositoryProvider).watchSubject(id),
);

/// Every live class mark (of live subjects).
final allClassMarksProvider = StreamProvider<List<ClassMark>>(
  (ref) => ref.watch(lessonRepositoryProvider).watchMarks(),
);

final classMarksProvider = StreamProvider.autoDispose
    .family<List<ClassMark>, String>(
      (ref, subjectId) =>
          ref.watch(lessonRepositoryProvider).watchMarks(subjectId),
    );

/// Every live grade item (of live subjects).
final allGradeItemsProvider = StreamProvider<List<GradeItem>>(
  (ref) => ref.watch(lessonRepositoryProvider).watchGradeItems(),
);

final gradeItemsProvider = StreamProvider.autoDispose
    .family<List<GradeItem>, String>(
      (ref, subjectId) =>
          ref.watch(lessonRepositoryProvider).watchGradeItems(subjectId),
    );

/// Today's classes: (subject, its semester, the class), by start time.
final todayClassesProvider =
    Provider<List<({Subject subject, Semester semester, ClassOccurrence at})>>((
      ref,
    ) {
      final today = ref.watch(todayProvider);
      final semesters = {
        for (final s
            in ref.watch(semestersProvider).value ?? const <Semester>[])
          s.id: s,
      };
      final out = [
        for (final subject
            in ref.watch(allSubjectsProvider).value ?? const <Subject>[])
          if (semesters[subject.semesterId] case final semester?)
            for (final at in classOccurrences(
              subject,
              semester,
              from: today,
              to: today,
            ))
              (subject: subject, semester: semester, at: at),
      ];
      return out..sort((a, b) => a.at.slot.start.compareTo(b.at.slot.start));
    });

/// This week's classes (the person's week start), by day and start time:
/// the "Classes this week" section of the Tasks tab (2.0.0).
final weekClassesProvider =
    Provider<List<({Subject subject, Semester semester, ClassOccurrence at})>>((
      ref,
    ) {
      final today = ref.watch(todayProvider);
      final weekStart = ref.watch(
        appSettingsProvider.select((s) => s.weekStart),
      );
      final from = startOfWeek(today, weekStart);
      final to = endOfWeek(today, weekStart);
      final semesters = {
        for (final s
            in ref.watch(semestersProvider).value ?? const <Semester>[])
          s.id: s,
      };
      final out = [
        for (final subject
            in ref.watch(allSubjectsProvider).value ?? const <Subject>[])
          if (semesters[subject.semesterId] case final semester?)
            for (final at in classOccurrences(
              subject,
              semester,
              from: from,
              to: to,
            ))
              (subject: subject, semester: semester, at: at),
      ];
      return out..sort((a, b) {
        final byDate = a.at.date.compareTo(b.at.date);
        return byDate != 0
            ? byDate
            : a.at.slot.start.compareTo(b.at.slot.start);
      });
    });

final categoryRepositoryProvider = Provider(
  (ref) => CategoryRepository(
    ref.watch(databaseProvider),
    deviceId: ref.watch(deviceIdProvider),
    clock: ref.watch(clockProvider),
  ),
);

final reminderRepositoryProvider = Provider(
  (ref) => ReminderRepository(
    ref.watch(databaseProvider),
    deviceId: ref.watch(deviceIdProvider),
    clock: ref.watch(clockProvider),
  ),
);

final placeRepositoryProvider = Provider(
  (ref) => PlaceRepository(
    ref.watch(databaseProvider),
    deviceId: ref.watch(deviceIdProvider),
    clock: ref.watch(clockProvider),
  ),
);

final settingsRepositoryProvider = Provider(
  (ref) => SettingsRepository(
    ref.watch(databaseProvider),
    deviceId: ref.watch(deviceIdProvider),
    clock: ref.watch(clockProvider),
  ),
);

final deviceRepositoryProvider = Provider(
  (ref) => DeviceRepository(
    ref.watch(databaseProvider),
    deviceId: ref.watch(deviceIdProvider),
    clock: ref.watch(clockProvider),
  ),
);

// ------------------------------------------------------------------ settings

final _settingsStreamProvider = StreamProvider<AppSettings>(
  (ref) => ref.watch(settingsRepositoryProvider).watchSettings(),
);

/// Current settings (never loading: falls back to [initialSettingsProvider]).
final appSettingsProvider = Provider<AppSettings>(
  (ref) =>
      ref.watch(_settingsStreamProvider).value ??
      ref.watch(initialSettingsProvider),
);

/// Today's date; refreshes itself at local midnight.
final todayProvider = Provider<LocalDate>((ref) {
  final now = ref.watch(clockProvider)();
  final nextMidnight = DateTime(now.year, now.month, now.day + 1);
  final timer = Timer(nextMidnight.difference(now), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return LocalDate.fromDateTime(now);
});

// --------------------------------------------------------------------- data

final taskEntriesProvider = StreamProvider<List<TaskEntry>>(
  (ref) => ref.watch(taskRepositoryProvider).watchEntries(),
);

/// One task (autoDispose: see listItemsProvider).
final taskProvider = StreamProvider.autoDispose.family<Task?, String>(
  (ref, id) => ref.watch(taskRepositoryProvider).watchTask(id),
);

final subtasksProvider = StreamProvider.autoDispose
    .family<List<Subtask>, String>(
      (ref, taskId) => ref.watch(taskRepositoryProvider).watchSubtasks(taskId),
    );

final taskTagIdsProvider = StreamProvider.autoDispose
    .family<Set<String>, String>(
      (ref, taskId) =>
          ref.watch(taskRepositoryProvider).watchTaskTagIds(taskId),
    );

final categoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(categoryRepositoryProvider).watchCategories(),
);

final tagsProvider = StreamProvider<List<Tag>>(
  (ref) => ref.watch(taskRepositoryProvider).watchTags(),
);

/// Categories by id, for quick lookup while rendering rows.
final categoriesByIdProvider = Provider<Map<String, Category>>(
  (ref) => {
    for (final c in ref.watch(categoriesProvider).value ?? const <Category>[])
      c.id: c,
  },
);

/// Active devices, this one first.
final devicesProvider = StreamProvider<List<Device>>(
  (ref) => ref.watch(deviceRepositoryProvider).watchDevices(),
);

/// Explicit notify-on-device targets per task id (only for tasks whose
/// `notifyAllDevices` flag is false).
final taskTargetsProvider = StreamProvider<Map<String, Set<String>>>(
  (ref) => ref.watch(taskRepositoryProvider).watchAllTaskTargets(),
);

/// Whether a task notifies on this device.
bool notifiesHere(
  Task task,
  Map<String, Set<String>> targets,
  String deviceId,
) => task.notifyAllDevices || (targets[task.id]?.contains(deviceId) ?? false);

// ---------------------------------------------------------------- list view

class TaskFilterNotifier extends Notifier<TaskFilter> {
  @override
  TaskFilter build() => const TaskFilter();

  void setText(String text) => state = state.copyWith(text: text);

  void toggleCategory(String id) =>
      state = state.copyWith(categoryIds: _toggle(state.categoryIds, id));

  void togglePriority(Priority p) =>
      state = state.copyWith(priorities: _toggle(state.priorities, p));

  void toggleTag(String id) =>
      state = state.copyWith(tagIds: _toggle(state.tagIds, id));

  /// Clears the facets but keeps the search text.
  void clearFacets() => state = TaskFilter(text: state.text);

  static Set<T> _toggle<T>(Set<T> set, T value) =>
      set.contains(value) ? ({...set}..remove(value)) : {...set, value};
}

final taskFilterProvider = NotifierProvider<TaskFilterNotifier, TaskFilter>(
  TaskFilterNotifier.new,
);

/// How the list is sorted; remembered on this device.
class TaskSortNotifier extends Notifier<TaskSort> {
  @override
  TaskSort build() => ref.read(appSettingsProvider).taskSort;

  Future<void> set(TaskSort sort) {
    state = sort;
    return ref.read(settingsRepositoryProvider).setTaskSort(sort);
  }
}

final taskSortProvider = NotifierProvider<TaskSortNotifier, TaskSort>(
  TaskSortNotifier.new,
);

/// Tasks just moved in "My order", so the list shows them in their new place
/// before the database has them there: the version of the task that was moved
/// (its `updatedAt`) and its new position. Once the task has a newer version
/// the entry no longer counts.
class MovedTasksNotifier extends Notifier<Map<String, (DateTime, double)>> {
  @override
  Map<String, (DateTime, double)> build() => const {};

  /// Gives [tasks] their new [positions] (see `moveInOrder`).
  Future<void> move(List<Task> tasks, Map<String, double> positions) {
    state = {
      for (final task in tasks)
        if (positions[task.id] case final position?)
          task.id: (task.updatedAt, position),
    };
    return ref.read(taskRepositoryProvider).setPositions(positions);
  }
}

final movedTasksProvider =
    NotifierProvider<MovedTasksNotifier, Map<String, (DateTime, double)>>(
      MovedTasksNotifier.new,
    );

/// Which list sections are collapsed; remembered on this device. Completed
/// starts collapsed.
class CollapsedGroupsNotifier extends Notifier<Set<TaskGroup>> {
  @override
  Set<TaskGroup> build() => ref.read(appSettingsProvider).collapsedGroups;

  Future<void> toggle(TaskGroup group) {
    state = state.contains(group)
        ? ({...state}..remove(group))
        : {...state, group};
    return ref.read(settingsRepositoryProvider).setCollapsedGroups(state);
  }
}

final collapsedGroupsProvider =
    NotifierProvider<CollapsedGroupsNotifier, Set<TaskGroup>>(
      CollapsedGroupsNotifier.new,
    );

/// The list sections after filtering, grouping and sorting.
final taskSectionsProvider = Provider<AsyncValue<List<TaskSection>>>((ref) {
  final filter = ref.watch(taskFilterProvider);
  final sort = ref.watch(taskSortProvider);
  final today = ref.watch(todayProvider);
  final weekStart = ref.watch(appSettingsProvider).weekStart;
  final moved = sort == TaskSort.manual
      ? ref.watch(movedTasksProvider)
      : const <String, (DateTime, double)>{};
  TaskEntry inPlace(TaskEntry entry) => switch (moved[entry.task.id]) {
    (final version, final position) when version == entry.task.updatedAt =>
      TaskEntry(
        task: entry.task.copyWith(position: () => position),
        tagIds: entry.tagIds,
        subtaskCount: entry.subtaskCount,
        subtasksDone: entry.subtasksDone,
        searchText: entry.searchText,
      ),
    _ => entry,
  };
  return ref
      .watch(taskEntriesProvider)
      .whenData(
        (entries) => buildTaskSections(
          moved.isEmpty ? entries : entries.map(inPlace),
          today: today,
          weekStart: weekStart,
          filter: filter,
          sort: sort,
        ),
      );
});

/// Tasks whose subtasks are unfolded under them (list and calendar). In
/// memory only: everything starts folded.
class ExpandedTasksNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void toggle(String id) =>
      state = state.contains(id) ? ({...state}..remove(id)) : {...state, id};

  void expand(String id) {
    if (!state.contains(id)) state = {...state, id};
  }

  void collapse(String id) {
    if (state.contains(id)) state = {...state}..remove(id);
  }
}

final expandedTasksProvider =
    NotifierProvider<ExpandedTasksNotifier, Set<String>>(
      ExpandedTasksNotifier.new,
    );

/// Live subtask counts by task id (only tasks that have subtasks), for
/// views that get bare tasks, such as the calendar.
final subtaskCountsProvider = Provider<Map<String, int>>(
  (ref) => {
    for (final e in ref.watch(taskEntriesProvider).value ?? const <TaskEntry>[])
      if (e.subtaskCount > 0) e.task.id: e.subtaskCount,
  },
);

/// The task open in the side panel (wide layouts).
class SelectedTaskNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? id) => state = id;
}

final selectedTaskIdProvider = NotifierProvider<SelectedTaskNotifier, String?>(
  SelectedTaskNotifier.new,
);

// ----------------------------------------------------------------- calendar

/// An inclusive date range, used as a calendar query key.
typedef DateRange = ({LocalDate from, LocalDate to});

/// What the calendar shows (the device setting `calendarFilter`): tasks,
/// classes and exams, or only some of them. A semester that no longer
/// exists falls back to everything.
typedef CalendarFilter = ({bool tasks, bool lessons, String? semesterId});

final calendarFilterProvider = Provider<CalendarFilter>((ref) {
  final value = ref.watch(appSettingsProvider.select((s) => s.calendarFilter));
  const all = (tasks: true, lessons: true, semesterId: null);
  if (value == 'tasks') return (tasks: true, lessons: false, semesterId: null);
  if (value.startsWith('semester:')) {
    final id = value.substring('semester:'.length);
    final semesters = ref.watch(semestersProvider).value;
    // Until the semesters load, keep the choice rather than flash everything.
    if (semesters == null || semesters.any((s) => s.id == id)) {
      return (tasks: false, lessons: true, semesterId: id);
    }
  }
  return all;
});

/// Calendar items for a date range: real tasks plus projected repeats, and
/// classes and exams, as [calendarFilterProvider] allows.
final calendarItemsProvider = Provider.autoDispose
    .family<AsyncValue<Map<LocalDate, List<CalendarItem>>>, DateRange>((
      ref,
      range,
    ) {
      final filter = ref.watch(calendarFilterProvider);
      final tasks = filter.tasks
          ? ref
                .watch(taskEntriesProvider)
                .whenData(
                  (entries) => calendarItems(
                    entries.map((e) => e.task),
                    from: range.from,
                    to: range.to,
                  ),
                )
          : const AsyncData(<LocalDate, List<CalendarItem>>{});
      if (!filter.lessons) return tasks;
      final semesters = [
        for (final s
            in ref.watch(semestersProvider).value ?? const <Semester>[])
          if (filter.semesterId == null || s.id == filter.semesterId) s,
      ];
      if (semesters.isEmpty) return tasks;
      final lessons = lessonCalendarItems(
        semesters: semesters,
        subjects: ref.watch(allSubjectsProvider).value ?? const <Subject>[],
        marks: ref.watch(allClassMarksProvider).value ?? const <ClassMark>[],
        gradeItems:
            ref.watch(allGradeItemsProvider).value ?? const <GradeItem>[],
        from: range.from,
        to: range.to,
        classTitle: lessonClassTitle,
        examTitle: lessonExamTitle,
      );
      if (lessons.isEmpty) return tasks;
      return tasks.whenData((byDay) {
        final merged = {
          for (final MapEntry(:key, :value) in byDay.entries) key: [...value],
        };
        for (final MapEntry(:key, :value) in lessons.entries) {
          (merged[key] ??= []).addAll(value);
        }
        for (final items in merged.values) {
          items.sort(compareCalendarItems);
        }
        return merged;
      });
    });

/// A class's title in the calendar: "Maths · Room 12". The same in both
/// languages (`lessonsClassTitle`), so it needs no translation here.
String lessonClassTitle(Subject subject, ClassTime slot) =>
    slot.room == null ? subject.name : '${subject.name} · ${slot.room}';

/// An exam's title in the calendar: "Final: Maths" (`lessonsExamTitle`).
String lessonExamTitle(GradeItem item, Subject subject) =>
    '${item.name}: ${subject.name}';

/// What the Today strip of the task list can show.
enum TodayExtraKind { lesson, episode, exam }

/// One row of the Today strip: a class, a new episode or an exam today.
/// [id] is the `list:` id that opens it; [lesson] is set for a class.
typedef TodayExtra = ({
  String id,
  TodayExtraKind kind,
  String title,
  String? detail,
  int? minutes,
  ({Subject subject, ClassOccurrence at})? lesson,
});

/// Today's classes, new episodes and exams, all-day ones first, then by
/// time. Empty while the Today strip is off.
final todayExtrasProvider = Provider<List<TodayExtra>>((ref) {
  if (!ref.watch(appSettingsProvider.select((s) => s.showLessonsInTasks))) {
    return const [];
  }
  final today = ref.watch(todayProvider);
  final subjects = {
    for (final s in ref.watch(allSubjectsProvider).value ?? const <Subject>[])
      s.id: s,
  };
  final out = <TodayExtra>[
    for (final item
        in ref.watch(allListItemsProvider).value ?? const <ListItem>[])
      if (item.schedule case final schedule?
          when !item.deleted &&
              RecurrenceRule.tryParse(schedule.rule)
                      ?.nextAfter(today.addDays(-1)) ==
                  today)
        (
          id: listTaskId(item.id),
          kind: TodayExtraKind.episode,
          title: item.title,
          detail: null,
          minutes: schedule.minutes,
          lesson: null,
        ),
    for (final item
        in ref.watch(allGradeItemsProvider).value ?? const <GradeItem>[])
      if (item.date == today && subjects[item.subjectId] != null)
        (
          id: examTaskId(item.id),
          kind: TodayExtraKind.exam,
          title: lessonExamTitle(item, subjects[item.subjectId]!),
          detail: null,
          minutes: item.timeMinutes,
          lesson: null,
        ),
  ];
  return out..sort((a, b) => (a.minutes ?? -1).compareTo(b.minutes ?? -1));
});

/// The task open in the calendar's side panel (wide layouts). Separate from
/// [selectedTaskIdProvider] so the two tabs don't move each other.
final calendarSelectedTaskIdProvider =
    NotifierProvider<SelectedTaskNotifier, String?>(SelectedTaskNotifier.new);

// ---------------------------------------------------------------- reminders

/// All live time reminders.
final timeRemindersProvider = StreamProvider<List<Reminder>>(
  (ref) => ref.watch(reminderRepositoryProvider).watchTimeReminders(),
);

/// A task's time reminders, in display order.
final taskRemindersProvider = StreamProvider.autoDispose
    .family<List<Reminder>, String>(
      (ref, taskId) =>
          ref.watch(reminderRepositoryProvider).watchForTask(taskId),
    );

/// Ids of tasks that have at least one time reminder (for the 🔔 marker).
final taskIdsWithRemindersProvider = Provider<Set<String>>(
  (ref) => {
    for (final r
        in ref.watch(timeRemindersProvider).value ?? const <Reminder>[])
      r.taskId,
  },
);

/// All live location reminders.
final locationRemindersProvider = StreamProvider<List<Reminder>>(
  (ref) => ref.watch(reminderRepositoryProvider).watchLocationReminders(),
);

/// A task's location reminders.
final taskLocationRemindersProvider = StreamProvider.autoDispose
    .family<List<Reminder>, String>(
      (ref, taskId) =>
          ref.watch(reminderRepositoryProvider).watchLocationForTask(taskId),
    );

/// Ids of tasks that have at least one location reminder (for the 📍 marker).
final taskIdsWithLocationProvider = Provider<Set<String>>(
  (ref) => {
    for (final r
        in ref.watch(locationRemindersProvider).value ?? const <Reminder>[])
      r.taskId,
  },
);

/// Saved places, alphabetically.
final placesProvider = StreamProvider<List<Place>>(
  (ref) => ref.watch(placeRepositoryProvider).watchPlaces(),
);

/// Active snoozes on this device.
final snoozesProvider = StreamProvider<List<Snooze>>(
  (ref) => ref.watch(settingsRepositoryProvider).watchSnoozes(),
);

/// The shell's destinations, in navigation order.
enum ShellTab { tasks, calendar, lists, settings }

/// The destinations this device shows: Lists can be hidden in Settings.
final visibleShellTabsProvider = Provider<List<ShellTab>>((ref) {
  final showLists = ref.watch(
    appSettingsProvider.select((s) => s.showListsTab),
  );
  return [
    for (final tab in ShellTab.values)
      if (tab != ShellTab.lists || showLists) tab,
  ];
});

/// The shell's selected destination. Hiding the tab that is open goes back
/// to Tasks.
class ShellTabNotifier extends Notifier<ShellTab> {
  @override
  ShellTab build() {
    ref.listen(visibleShellTabsProvider, (_, tabs) {
      if (!tabs.contains(state)) state = ShellTab.tasks;
    });
    return ShellTab.tasks;
  }

  void select(ShellTab tab) => state = tab;
}

final shellTabProvider = NotifierProvider<ShellTabNotifier, ShellTab>(
  ShellTabNotifier.new,
);

/// Counts requests to focus the quick-add field (Android's "New task"
/// shortcut). Each design's quick-add field listens and takes the focus.
class QuickAddRequestNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state++;
}

final quickAddRequestProvider = NotifierProvider<QuickAddRequestNotifier, int>(
  QuickAddRequestNotifier.new,
);

/// A task the app was asked to open (from a notification). The shell shows
/// it and clears the request.
class OpenTaskRequestNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void request(String taskId) => state = taskId;

  void clear() => state = null;
}

final openTaskRequestProvider =
    NotifierProvider<OpenTaskRequestNotifier, String?>(
      OpenTaskRequestNotifier.new,
    );

/// False once the user has refused notifications (iOS); null = not asked.
class NotificationPermissionNotifier extends Notifier<bool?> {
  @override
  bool? build() => null;

  void set(bool granted) => state = granted;
}

final notificationPermissionProvider =
    NotifierProvider<NotificationPermissionNotifier, bool?>(
      NotificationPermissionNotifier.new,
    );
