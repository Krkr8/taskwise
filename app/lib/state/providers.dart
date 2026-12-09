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

final listItemsProvider = StreamProvider.family<List<ListItem>, String>(
  (ref, listId) => ref.watch(listRepositoryProvider).watchItems(listId),
);

final allListItemsProvider = StreamProvider<List<ListItem>>(
  (ref) => ref.watch(listRepositoryProvider).watchAllItems(),
);

final listItemProvider = StreamProvider.family<ListItem?, String>(
  (ref, id) => ref.watch(listRepositoryProvider).watchItem(id),
);

final listPartsProvider = StreamProvider.family<List<ListPart>, String>(
  (ref, itemId) => ref.watch(listRepositoryProvider).watchParts(itemId),
);

final listStatsProvider = StreamProvider<ListStats>(
  (ref) => ref.watch(listRepositoryProvider).watchStats(),
);

final listSearchProvider = StreamProvider.family<List<ListItem>, String>(
  (ref, query) => ref.watch(listRepositoryProvider).search(query),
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

final semesterProvider = StreamProvider.family<Semester?, String>(
  (ref, id) => ref.watch(lessonRepositoryProvider).watchSemester(id),
);

/// Live subjects of live semesters.
final allSubjectsProvider = StreamProvider<List<Subject>>(
  (ref) => ref.watch(lessonRepositoryProvider).watchSubjects(),
);

final subjectsProvider = StreamProvider.family<List<Subject>, String>(
  (ref, semesterId) =>
      ref.watch(lessonRepositoryProvider).watchSubjects(semesterId),
);

final subjectProvider = StreamProvider.family<Subject?, String>(
  (ref, id) => ref.watch(lessonRepositoryProvider).watchSubject(id),
);

/// Every live class mark (of live subjects).
final allClassMarksProvider = StreamProvider<List<ClassMark>>(
  (ref) => ref.watch(lessonRepositoryProvider).watchMarks(),
);

final classMarksProvider = StreamProvider.family<List<ClassMark>, String>(
  (ref, subjectId) => ref.watch(lessonRepositoryProvider).watchMarks(subjectId),
);

final lecturesProvider = StreamProvider.family<List<Lecture>, String>(
  (ref, subjectId) =>
      ref.watch(lessonRepositoryProvider).watchLectures(subjectId),
);

final allLecturesProvider = StreamProvider<List<Lecture>>(
  (ref) => ref.watch(lessonRepositoryProvider).watchAllLectures(),
);

/// Every live grade item (of live subjects).
final allGradeItemsProvider = StreamProvider<List<GradeItem>>(
  (ref) => ref.watch(lessonRepositoryProvider).watchGradeItems(),
);

final gradeItemsProvider = StreamProvider.family<List<GradeItem>, String>(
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

final taskProvider = StreamProvider.family<Task?, String>(
  (ref, id) => ref.watch(taskRepositoryProvider).watchTask(id),
);

final subtasksProvider = StreamProvider.family<List<Subtask>, String>(
  (ref, taskId) => ref.watch(taskRepositoryProvider).watchSubtasks(taskId),
);

final taskTagIdsProvider = StreamProvider.family<Set<String>, String>(
  (ref, taskId) => ref.watch(taskRepositoryProvider).watchTaskTagIds(taskId),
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
  return ref
      .watch(taskEntriesProvider)
      .whenData(
        (entries) => buildTaskSections(
          entries,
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

/// Calendar items (real tasks plus projected repeats) for a date range.
final calendarItemsProvider =
    Provider.family<AsyncValue<Map<LocalDate, List<CalendarItem>>>, DateRange>(
      (ref, range) => ref
          .watch(taskEntriesProvider)
          .whenData(
            (entries) => calendarItems(
              entries.map((e) => e.task),
              from: range.from,
              to: range.to,
            ),
          ),
    );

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
final taskRemindersProvider = StreamProvider.family<List<Reminder>, String>(
  (ref, taskId) => ref.watch(reminderRepositoryProvider).watchForTask(taskId),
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
final taskLocationRemindersProvider =
    StreamProvider.family<List<Reminder>, String>(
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
