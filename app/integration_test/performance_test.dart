// The performance check (SPEC M8): fills the app with 2,000 tasks and times
// the main screens of every design, on a desktop and a phone-sized window.
// See docs/performance.md for the results and what they mean.
//
// In a profile build (like the real app; the numbers to go by):
//
//   cd app && flutter drive --profile -d linux \
//     --driver=test_driver/integration_test.dart \
//     --target=integration_test/performance_test.dart
//
// Or as a normal debug test (slower, for a quick check):
//
//   cd app && flutter test integration_test/performance_test.dart -d linux
//
// Add --dart-define=DESIGNS=brutal,lapis to time only some designs, and
// --dart-define=TASKS=<n> for another number of tasks. The results are
// printed as a table at the end.
//
// What is timed, in milliseconds of wall-clock time until the screen shows
// the result, with the slowest frame's build time meanwhile:
// - design→list: switching to the design until the task list shows (a cold
//   build of the design's screens);
// - tab→list: from the Calendar tab back to the task list;
// - scroll: frame build times while flinging the list down and up again
//   (p50 / p90 / worst, and how many frames took over 16 ms);
// - open task: tapping a task until its details show;
// - tick done: tapping a task's check box until it leaves the open list
//   (includes the check's own short animation before the row moves);
// - search: typing "garden" one letter per frame, then clearing it;
// - month view: switching the calendar to the month view; next month:
//   going to the next month;
// - lists tab: from the Calendar to the Lists tab's cards (400 titles);
//   lists search: typing "show 01" there, then clearing it; card scroll:
//   flinging the cards; open 300-item list: a Watch later list of 300.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show FrameTiming;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:taskwise/data/app_settings.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/reminder_repository.dart';
import 'package:taskwise/data/repositories/task_repository.dart';
import 'package:taskwise/l10n/app_localizations.dart';
import 'package:taskwise/state/providers.dart';
import 'package:taskwise/ui/shared/theme/tokens.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'helpers.dart';

/// How many tasks to seed: 2,000, or `--dart-define=TASKS=<n>`.
const taskCount = int.fromEnvironment('TASKS', defaultValue: 2000);
const _onlyDesigns = String.fromEnvironment('DESIGNS');

List<AppDesign> get designs => _onlyDesigns.isEmpty
    ? AppDesign.values
    : [
        for (final name in _onlyDesigns.split(','))
          AppDesign.values.byName(name),
      ];

typedef Look = ({String name, Size size, double pixelRatio});

const looks = <Look>[
  (name: 'desktop', size: Size(1280, 800), pixelRatio: 1),
  (name: 'phone', size: Size(390, 844), pixelRatio: 2),
];

/// One row of the results table.
class Result {
  Result(this.design, this.look);

  final String design;
  final String look;
  late Timed designSwitch;
  late Timed tab;
  late FrameStats scroll;
  late Timed open;
  late Timed tick;
  late Timed search;
  late Timed month;
  late Timed nextMonth;
  late Timed listsTab;
  late Timed listsSearch;
  late FrameStats cardScroll;
  late Timed openList;
  late FrameStats listScroll;
}

/// How long an action took until the screen showed its result, and the
/// frames drawn meanwhile.
typedef Timed = ({int ms, FrameStats frames});

/// Build times (build, layout and paint on the UI thread) of a run of
/// frames. The Linux engine reports no separate raster time.
class FrameStats {
  FrameStats(List<FrameTiming> timings)
    : frames = timings.length,
      build = [for (final t in timings) t.buildDuration.inMicroseconds / 1000]
        ..sort(),
      slow = timings
          .where((t) => t.buildDuration.inMicroseconds > 16000)
          .length;

  final int frames;
  final List<double> build;
  final int slow;

  static double _pct(List<double> sorted, double p) => sorted.isEmpty
      ? 0
      : sorted[math.min(sorted.length - 1, (sorted.length * p).floor())];

  static String _ms(double v) => v.toStringAsFixed(1);

  String _three(List<double> s) =>
      '${_ms(_pct(s, .5))}/${_ms(_pct(s, .9))}/${_ms(s.isEmpty ? 0 : s.last)}';

  String get buildText => _three(build);

  /// The slowest frame's build time.
  String get worstText => _ms(build.isEmpty ? 0 : build.last);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('performance with $taskCount tasks', (tester) async {
    // A database file on a background isolate, as in the real app.
    final dir = await Directory.systemTemp.createTemp('taskwise-perf');
    final db = await startApp(
      tester,
      database: AppDatabase(
        NativeDatabase.createInBackground(File('${dir.path}/perf.sqlite')),
      ),
    );
    final container = containerOf(tester);
    final seedWatch = Stopwatch()..start();
    await seed(db, container.read(todayProvider));
    // Wait for the first list of entries after the seed.
    await waitUntil(
      tester,
      () =>
          (container.read(taskEntriesProvider).value?.length ?? 0) >= taskCount,
      what: 'the seeded tasks',
    );
    seedWatch.stop();
    // ignore: avoid_print
    print('Seeded $taskCount tasks in ${seedWatch.elapsedMilliseconds} ms');
    await seedLists(container);
    await seedLessons(container, container.read(todayProvider));
    await settle(tester);

    // Show every design once first, so loading its fonts the first time
    // doesn't count against it.
    for (final design in designs) {
      await container.read(settingsRepositoryProvider).setDesign(design);
      await settle(tester);
      container.read(shellTabProvider.notifier).select(ShellTab.calendar);
      await settle(tester);
      container.read(shellTabProvider.notifier).select(ShellTab.tasks);
      await settle(tester);
    }

    final results = <Result>[];
    for (final design in designs) {
      for (final look in looks) {
        final r = Result(design.name, look.name);
        results.add(r);
        await measure(tester, binding, container, design, look, r);
      }
    }

    // ignore: avoid_print
    print(table(results));

    tester.view.reset();
    await tester.pumpWidget(const SizedBox.shrink());
    await db.close();
    await dir.delete(recursive: true);
  }, timeout: const Timeout(Duration(minutes: 30)));
}

Future<void> measure(
  WidgetTester tester,
  IntegrationTestWidgetsFlutterBinding binding,
  ProviderContainer container,
  AppDesign design,
  Look look,
  Result r,
) async {
  Future<Timed> time(Future<void> Function() action, bool Function() done) =>
      timeUntil(tester, action, done);

  // Start each run on another design and on Settings, so switching the
  // design builds the task list from scratch.
  final settings = container.read(settingsRepositoryProvider);
  container.read(shellTabProvider.notifier).select(ShellTab.settings);
  container.read(selectedTaskIdProvider.notifier).select(null);
  tester.view
    ..devicePixelRatio = look.pixelRatio
    ..physicalSize = look.size * look.pixelRatio;
  await settle(tester);
  await settings.setDesign(
    design == AppDesign.classic ? AppDesign.slate : AppDesign.classic,
  );
  await settle(tester);
  container.read(shellTabProvider.notifier).select(ShellTab.tasks);
  await settle(tester);
  final wide = look.size.width >= Breakpoints.listDetail;
  bool listShown() => _taskTitles().evaluate().isNotEmpty;

  // 1. Design switch → list.
  r.designSwitch = await time(() => settings.setDesign(design), listShown);
  await settle(tester);
  final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold).first));

  // 2. Calendar → tasks.
  container.read(shellTabProvider.notifier).select(ShellTab.calendar);
  await settle(tester);
  r.tab = await time(
    () async =>
        container.read(shellTabProvider.notifier).select(ShellTab.tasks),
    listShown,
  );
  await settle(tester);

  // 3. Scrolling: fling down three times and back up three times, with
  // frames drawn at the screen's rate (not only when the test pumps).
  final list = find
      .ancestor(of: _taskTitles().first, matching: find.byType(Scrollable))
      .first;
  final policy = binding.framePolicy;
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  r.scroll = await frameStats(() async {
    for (final dy in const <double>[-1500, -1500, -1500, 1500, 1500, 1500]) {
      await tester.fling(list, Offset(0, dy), 2500);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
    }
  });
  binding.framePolicy = policy;
  await settle(tester);
  tester.state<ScrollableState>(list).position.jumpTo(0);
  await settle(tester);

  // 4. Open a task.
  final title = (tester.widget<Text>(_taskTitles().first)).data!;
  r.open = await time(
    () => tester.tap(find.text(title).first),
    () => find
        .byWidgetPredicate(
          (w) => w is EditableText && w.controller.text == title,
        )
        .evaluate()
        .isNotEmpty,
  );
  await settle(tester);
  if (wide) {
    container.read(selectedTaskIdProvider.notifier).select(null);
  } else {
    tester.state<NavigatorState>(find.byType(Navigator).last).pop();
  }
  await settle(tester);

  // 5. Tick it done (it moves to the collapsed Completed section), then
  // undo through the repository.
  r.tick = await time(
    () => tester.tap(find.byTooltip(l10n.markDone(title)).first),
    () => find.text(title).evaluate().isEmpty,
  );
  await settle(tester);
  final ticked = container
      .read(taskEntriesProvider)
      .value!
      .firstWhere((e) => e.task.title == title);
  await container
      .read(taskRepositoryProvider)
      .setDone(ticked.task.id, done: false);
  await settle(tester);

  // 6. Search, one letter per frame.
  final search = find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.hintText == l10n.searchHint,
  );
  await tester.tap(search.first);
  await settle(tester);
  // Types as the keyboard would (enterText doesn't reach the field in a
  // profile build).
  void type(String text) => tester
      .state<EditableTextState>(
        find.descendant(of: search.first, matching: find.byType(EditableText)),
      )
      .userUpdateTextEditingValue(
        TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        ),
        SelectionChangedCause.keyboard,
      );
  const word = 'garden';
  int shown() => [
    for (final s in container.read(taskSectionsProvider).value!) ...s.entries,
  ].length;
  r.search = await time(() async {
    for (var i = 1; i <= word.length; i++) {
      type(word.substring(0, i));
      await tester.pump();
    }
    expect(shown(), lessThan(taskCount ~/ 4));
    // And clear it again: the whole list comes back.
    type('');
    await tester.pump();
  }, () => shown() > taskCount ~/ 2);
  FocusManager.instance.primaryFocus?.unfocus();
  await settle(tester);

  // 7. Calendar month view, then the next month.
  container.read(shellTabProvider.notifier).select(ShellTab.calendar);
  await settle(tester);
  final monthView = find.byWidgetPredicate(
    (w) => w.runtimeType.toString() == 'MonthView',
  );
  r.month = await time(
    () => tester.tap(_labelled(l10n.calendarMonth)),
    () => monthView.evaluate().isNotEmpty,
  );
  await settle(tester);
  final shownMonth = tester.widget(monthView.first);
  r.nextMonth = await time(
    () => tester.tap(_labelled(l10n.nextMonth)),
    () =>
        monthView.evaluate().isNotEmpty &&
        !identical(tester.widget(monthView.first), shownMonth),
  );
  await settle(tester);
  await tester.tap(_labelled(l10n.calendarWeek));
  await settle(tester);

  // 8. The Lists tab (300 series, 50 anime, 50 films as cards), 9. a
  // search there, 10. scrolling the cards, 11. opening the 300-item Watch
  // later list, 12. scrolling it.
  bool cardsShown() => find.text(_firstCard).evaluate().isNotEmpty;
  r.listsTab = await time(
    () async =>
        container.read(shellTabProvider.notifier).select(ShellTab.lists),
    cardsShown,
  );
  await settle(tester);
  final listsSearch = find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.labelText == l10n.listsSearchHint,
  );
  await tester.tap(listsSearch.first);
  await settle(tester);
  void typeIn(Finder field, String text) => tester
      .state<EditableTextState>(
        find.descendant(of: field.first, matching: find.byType(EditableText)),
      )
      .userUpdateTextEditingValue(
        TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        ),
        SelectionChangedCause.keyboard,
      );
  const query = 'show 01';
  r.listsSearch = await time(() async {
    for (var i = 1; i <= query.length; i++) {
      typeIn(listsSearch, query.substring(0, i));
      await tester.pump();
    }
    // Until the results show (without the settle of waitUntil, which
    // would add a second to the time).
    final watch = Stopwatch()..start();
    while (find.text('Show 010').evaluate().isEmpty || cardsShown()) {
      if (watch.elapsed > const Duration(seconds: 30)) fail('No results');
      await tester.pump();
    }
    typeIn(listsSearch, '');
    await tester.pump();
  }, cardsShown);
  FocusManager.instance.primaryFocus?.unfocus();
  await settle(tester);
  final cardsFrom = tester
      .getRect(
        find
            .ancestor(
              of: find.text(_firstCard),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .center;
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  r.cardScroll = await frameStats(() async {
    for (final dy in const <double>[-1500, -1500, -1500, 1500, 1500, 1500]) {
      await tester.flingFrom(cardsFrom, Offset(0, dy), 2500);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
    }
  });
  binding.framePolicy = policy;
  await settle(tester);
  final cards = tester.state<ScrollableState>(
    find
        .ancestor(of: find.text(_firstCard), matching: find.byType(Scrollable))
        .first,
  );
  cards.position.jumpTo(0);
  await settle(tester);
  bool itemsShown() => find.text(_bigListFirst).evaluate().isNotEmpty;
  r.openList = await time(
    () => tester.tap(find.text(_bigList).last),
    itemsShown,
  );
  await settle(tester);
  // The first item scrolls away: fling from where the list is.
  final from = tester
      .getRect(
        find
            .ancestor(
              of: find.text(_bigListFirst),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .center;
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  r.listScroll = await frameStats(() async {
    for (final dy in const <double>[-1500, -1500, -1500, 1500, 1500, 1500]) {
      await tester.flingFrom(from, Offset(0, dy), 2500);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
    }
  });
  binding.framePolicy = policy;
  await settle(tester);
  tester.state<NavigatorState>(find.byType(Navigator).last).pop();
  await settle(tester);
  // ignore: avoid_print
  print('${r.design}/${r.look} done');
}

/// Runs [action], then pumps frames until [done]. Returns the time that
/// took and the frames drawn meanwhile.
Future<Timed> timeUntil(
  WidgetTester tester,
  Future<void> Function() action,
  bool Function() done,
) async {
  late int ms;
  final frames = await frameStats(() async {
    final watch = Stopwatch()..start();
    await action();
    await tester.pump();
    while (!done()) {
      if (watch.elapsed > const Duration(seconds: 30)) fail('Timed out');
      await tester.pump();
    }
    ms = watch.elapsedMilliseconds;
  });
  return (ms: ms, frames: frames);
}

/// The engine's timings of the frames drawn while [action] runs.
Future<FrameStats> frameStats(Future<void> Function() action) async {
  final timings = <FrameTiming>[];
  void collect(List<FrameTiming> t) => timings.addAll(t);
  SchedulerBinding.instance.addTimingsCallback(collect);
  try {
    await action();
    // Timings arrive in batches, about once a second.
    await Future<void>.delayed(const Duration(milliseconds: 1200));
  } finally {
    SchedulerBinding.instance.removeTimingsCallback(collect);
  }
  return FrameStats(timings);
}

/// Task titles in the list (every seeded title starts with "Perf").
Finder _taskTitles() => find.byWidgetPredicate(
  (w) => w is Text && (w.data?.startsWith('Perf task') ?? false),
);

Finder _labelled(String label) {
  final text = find.text(label);
  return text.evaluate().isNotEmpty ? text.last : find.byTooltip(label).last;
}

String table(List<Result> results) {
  String t(Timed x) => '${x.ms} (${x.frames.worstText})';
  final b = StringBuffer()
    ..writeln()
    ..writeln('Performance with $taskCount tasks. Times in ms; in brackets')
    ..writeln("the slowest frame's build time meanwhile.")
    ..writeln()
    ..writeln(
      '| design | look | design→list | tab→list | scroll frame p50/p90/max '
      '| scroll frames >16ms | open task '
      '| tick done | search (6 letters, clear) | month view | next month '
      '| lists tab | lists search (7 letters, clear) '
      '| card scroll p50/p90/max | card frames >16ms '
      '| open 300-item list | list scroll p50/p90/max | list frames >16ms |',
    )
    ..writeln(
      '|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|',
    );
  for (final r in results) {
    final s = r.scroll;
    b.writeln(
      '| ${r.design} | ${r.look} | ${t(r.designSwitch)} | ${t(r.tab)} '
      '| ${s.buildText} | ${s.slow}/${s.frames} '
      '| ${t(r.open)} | ${t(r.tick)} | ${t(r.search)} '
      '| ${t(r.month)} | ${t(r.nextMonth)} '
      '| ${t(r.listsTab)} | ${t(r.listsSearch)} '
      '| ${r.cardScroll.buildText} | ${r.cardScroll.slow}/${r.cardScroll.frames} '
      '| ${t(r.openList)} '
      '| ${r.listScroll.buildText} | ${r.listScroll.slow}/${r.listScroll.frames} |',
    );
  }
  return b.toString();
}

/// 2,000 tasks over ±60 days and without a date: about a fifth with
/// subtasks, a third with tags, some with reminders, some repeating and
/// some done. Written in one batch, so the list loads once.
Future<void> seed(AppDatabase db, LocalDate today) async {
  final random = math.Random(42);
  final now = DateTime.now().toUtc();
  var n = 0;
  String id(String kind) => 'perf-$kind-${n++}';

  final categories = [
    for (final (name, color) in [
      ('Home', 0xFF43A047),
      ('Work', 0xFF1E88E5),
      ('Personal', 0xFF8E24AA),
      ('Errands', 0xFFF4511E),
    ])
      CategoriesCompanion.insert(
        id: id('category'),
        name: name,
        colorValue: color,
        updatedAt: now,
      ),
  ];
  final tags = [
    for (final name in ['travel', 'family', 'shopping', 'reading', 'q4', 'car'])
      TagsCompanion.insert(id: id('tag'), name: name, updatedAt: now),
  ];
  String ymd(LocalDate d) =>
      '${d.year}${'${d.month}'.padLeft(2, '0')}${'${d.day}'.padLeft(2, '0')}';

  final taskRows = <TasksCompanion>[];
  final subtaskRows = <SubtasksCompanion>[];
  final tagRows = <TaskTagsCompanion>[];
  final reminderRows = <RemindersCompanion>[];
  for (var i = 0; i < taskCount; i++) {
    final dated = random.nextDouble() < 0.85;
    final due = dated ? today.addDays(random.nextInt(121) - 60) : null;
    final repeats = dated && i % 40 == 0;
    final done = !repeats && random.nextDouble() < 0.12;
    final category = random.nextDouble() < 0.7
        ? categories[random.nextInt(categories.length)].id.value
        : null;
    final taskId = id('task');
    final task = Task(
      id: taskId,
      title: repeats
          ? 'Perf repeat ${i.toString().padLeft(4, '0')}'
          : 'Perf task ${i.toString().padLeft(4, '0')} '
                '${_words[random.nextInt(_words.length)]}',
      notes: random.nextDouble() < 0.25 ? 'Some notes about task $i.' : '',
      dueDate: due,
      dueTimeMinutes: dated && random.nextBool()
          ? (random.nextInt(24 * 4)) * 15
          : null,
      priority: Priority.values[random.nextInt(Priority.values.length)],
      categoryId: category,
      done: done,
      completedAt: done ? now.subtract(Duration(hours: i % 200)) : null,
      recurrenceRule: repeats
          ? (i % 120 == 0
                ? 'DTSTART=${ymd(due!)};FREQ=DAILY'
                : 'DTSTART=${ymd(due!)};FREQ=WEEKLY')
          : null,
      createdAt: now,
      updatedAt: now,
    );
    taskRows.add(TaskRepository.toCompanion(task));
    if (random.nextDouble() < 0.2) {
      final count = 2 + random.nextInt(4);
      for (var s = 0; s < count; s++) {
        subtaskRows.add(
          SubtasksCompanion.insert(
            id: id('subtask'),
            taskId: taskId,
            title: 'Step ${s + 1}',
            done: Value(s < count ~/ 2),
            sortOrder: s,
            updatedAt: now,
          ),
        );
      }
    }
    if (random.nextDouble() < 0.3) {
      final picked = {
        for (var t = 0; t < 1 + random.nextInt(2); t++)
          tags[random.nextInt(tags.length)].id.value,
      };
      for (final tagId in picked) {
        tagRows.add(
          TaskTagsCompanion.insert(
            id: id('tasktag'),
            taskId: taskId,
            tagId: tagId,
            updatedAt: now,
          ),
        );
      }
    }
    if (dated && random.nextDouble() < 0.15) {
      reminderRows.add(
        ReminderRepository.toCompanion(
          Reminder(
            id: id('reminder'),
            taskId: taskId,
            kind: ReminderKind.time,
            minutesBeforeDue: 30,
            updatedAt: now,
          ),
        ),
      );
    }
    if (dated && random.nextDouble() < 0.02) {
      reminderRows.add(
        ReminderRepository.toCompanion(
          Reminder(
            id: id('reminder'),
            taskId: taskId,
            kind: ReminderKind.location,
            latitude: 33.34,
            longitude: 44.40,
            radiusMeters: 100,
            trigger: LocationTrigger.arrive,
            label: 'Market',
            updatedAt: now,
          ),
        ),
      );
    }
  }
  await db.batch((b) {
    b
      ..insertAll(db.categories, categories)
      ..insertAll(db.tags, tags)
      ..insertAll(db.tasks, taskRows)
      ..insertAll(db.subtasks, subtaskRows)
      ..insertAll(db.taskTags, tagRows)
      ..insertAll(db.reminders, reminderRows);
  });
}

const _words = [
  'groceries',
  'report',
  'call back',
  'invoice',
  'garden',
  'car service',
  'slides',
  'birthday gift',
  'library books',
  'tax forms',
];

const _bigList = 'Perf later';
const _bigListFirst = 'Later 000';
const _firstCard = 'Show 000';

/// 700 titles and list items: 300 series (a third being watched, rated,
/// with progress), 50 anime and 50 films as cards on the Lists tab, and a
/// 300-item Watch later list.
Future<void> seedLists(ProviderContainer container) async {
  final lists = container.read(listRepositoryProvider);
  final random = math.Random(7);
  for (var i = 0; i < 300; i++) {
    final item = await lists.addTitle(
      ListType.series,
      'Show ${i.toString().padLeft(3, '0')}',
      seasons: 1 + i % 3,
      episodes: 12,
    );
    if (i % 3 == 0) {
      await lists.saveItem(
        item.copyWith(
          rating: () => 1 + random.nextInt(10),
          season: () => 1,
          episode: () => random.nextInt(12),
          status: ItemStatus.watching,
        ),
      );
    }
  }
  for (var i = 0; i < 50; i++) {
    await lists.addTitle(ListType.anime, 'Anime $i', seasons: 1, episodes: 24);
    await lists.addTitle(ListType.films, 'Film $i', seasons: 1, episodes: 1);
  }
  final later = await lists.createList(
    _bigList,
    ListType.watchLater,
    0xFFD81B60,
  );
  for (var i = 0; i < 300; i++) {
    final item = await lists.addItem(
      later.id,
      'Later ${i.toString().padLeft(3, '0')}',
    );
    await lists.saveItem(
      item.copyWith(
        kind: () =>
            const [ListType.series, ListType.anime, ListType.films][i % 3],
      ),
    );
  }
}

/// Two semesters of 8 subjects, each with two classes a week, some marks
/// and an exam, so the calendar and Today carry a student's timetable.
Future<void> seedLessons(ProviderContainer container, LocalDate today) async {
  final lessons = container.read(lessonRepositoryProvider);
  for (var s = 0; s < 2; s++) {
    final semester = await lessons.createSemester(
      name: 'Perf semester $s',
      colorValue: 0xFF00897B,
      start: today.addDays(-60 - s * 30),
      end: today.addDays(90 + s * 30),
      totalCredits: 30,
      grading: GradingScale.preset(GradingSystem.semester),
    );
    for (var i = 0; i < 8; i++) {
      final subject = await lessons.addSubject(
        semester.id,
        'Perf subject $s$i',
        credits: 4,
        remindMinutes: 15,
      );
      await lessons.saveSubject(
        subject.copyWith(
          classTimes: [
            ClassTime(
              id: 'a',
              weekday: 1 + i % 5,
              start: 480 + (i + s * 4) * 45,
              end: 570 + (i + s * 4) * 45,
              room: 'R$i',
            ),
            ClassTime(
              id: 'b',
              weekday: 1 + (i + 2) % 5,
              start: 600 + i * 30,
              end: 690 + i * 30,
            ),
          ],
        ),
      );
      for (var w = 1; w <= 4; w++) {
        await lessons.markClass(
          subject.id,
          today.addDays(-7 * w),
          'a',
          w == 2 ? MarkState.absent : MarkState.attended,
        );
      }
      final exam = await lessons.addGradeItem(
        subject.id,
        'Final',
        kind: GradeKind.finalExam,
        fullMark: 60,
      );
      await lessons.saveGradeItem(
        exam.copyWith(
          date: () => today.addDays(10 + i),
          timeMinutes: () => 540,
          remindMinutes: () => 60,
        ),
      );
    }
  }
}
