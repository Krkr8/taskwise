// The design tour: fills the app with realistic sample tasks and takes a
// screenshot of every main screen, in every design (lib/ui/designs/) and
// four looks (desktop light, desktop dark, phone light, phone Arabic).
// Screenshots go to <SHOTS>/<design>/<look>/<screen>.png.
//
//   cd app && flutter test integration_test/design_tour_test.dart -d linux \
//     --dart-define=SHOTS=$PWD/../design
//
// Add --dart-define=DESIGNS=brutal,lapis to shoot only some designs.
//
// Navigation goes through the app's providers where it can (tabs, opening a
// task), so a new layout keeps working. Buttons inside screens are found by
// their translated labels; if a redesign renames or moves one, update the
// finder here, but keep the list of screenshots the same.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:taskwise/data/repositories/list_repository.dart';
import 'package:taskwise/data/app_settings.dart';
import 'package:taskwise/l10n/app_localizations.dart';
import 'package:taskwise/state/providers.dart';
import 'package:taskwise/ui/shared/lists/lessons/lesson_item_editors.dart';
import 'package:taskwise/ui/shared/lists/lessons/semester_editor.dart';
import 'package:taskwise/ui/shared/lists/lessons/subject_editor.dart';
import 'package:taskwise/ui/shared/lists/new_title_dialog.dart';
import 'package:taskwise/ui/shared/theme/tokens.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'helpers.dart';

typedef Look = ({
  String name,
  Size size,
  double pixelRatio,
  ThemePreference theme,
  AppLanguage language,
});

const looks = <Look>[
  (
    name: 'desktop-light',
    size: Size(1280, 800),
    pixelRatio: 1,
    theme: ThemePreference.light,
    language: AppLanguage.en,
  ),
  (
    name: 'desktop-dark',
    size: Size(1280, 800),
    pixelRatio: 1,
    theme: ThemePreference.dark,
    language: AppLanguage.en,
  ),
  (
    name: 'phone-light',
    size: Size(390, 844),
    pixelRatio: 2,
    theme: ThemePreference.light,
    language: AppLanguage.en,
  ),
  (
    name: 'phone-arabic',
    size: Size(390, 844),
    pixelRatio: 2,
    theme: ThemePreference.light,
    language: AppLanguage.ar,
  ),
];

const _onlyDesigns = String.fromEnvironment('DESIGNS');

/// The designs to shoot: all, or the DESIGNS dart-define's list.
List<AppDesign> get designs => _onlyDesigns.isEmpty
    ? AppDesign.values
    : [
        for (final name in _onlyDesigns.split(','))
          AppDesign.values.byName(name),
      ];

const richTask = 'Plan the weekend trip to Erbil';
const slidesTask = 'Finish the quarterly slides';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('design tour', (tester) async {
    final db = await startApp(tester);
    final container = containerOf(tester);
    await seed(container);
    await _seedLists(container);
    await _seedLessons(container);
    await settle(tester);

    final richId = (await (db.select(
      db.tasks,
    )..where((t) => t.title.equals(richTask))).getSingle()).id;
    final slidesId = (await (db.select(
      db.tasks,
    )..where((t) => t.title.equals(slidesTask))).getSingle()).id;

    for (final design in designs) {
      await container.read(settingsRepositoryProvider).setDesign(design);
      for (final look in looks) {
        await apply(tester, container, look);
        final l10n = AppLocalizations.of(
          tester.element(find.byType(Scaffold).first),
        );
        final wide = look.size.width >= Breakpoints.listDetail;
        String n(String screen) => '${design.name}/${look.name}/$screen';

        // 1. The task list.
        container.read(shellTabProvider.notifier).select(ShellTab.tasks);
        await settle(tester);
        await shot(tester, n('01-tasks'));

        // 1b. Subtasks unfolded under a task, and Completed open with a done
        // and a skipped task (M13).
        container.read(expandedTasksProvider.notifier).expand(slidesId);
        container
            .read(collapsedGroupsProvider.notifier)
            .toggle(TaskGroup.completed);
        await settle(tester);
        // The list builds lazily: scroll until the task is built.
        final position = tester
            .state<ScrollableState>(
              find
                  .ancestor(
                    of: find.text('Pay the electricity bill').first,
                    matching: find.byType(Scrollable),
                  )
                  .first,
            )
            .position;
        while (find.text(slidesTask).evaluate().isEmpty &&
            position.pixels < position.maxScrollExtent) {
          position.jumpTo(position.pixels + 200);
          await tester.pump();
        }
        final slides = tester.element(find.text(slidesTask).first);
        await Scrollable.ensureVisible(slides, alignment: 0.05);
        await settle(tester);
        await shot(tester, n('01b-tasks-unfolded'));
        position.jumpTo(0);
        container
            .read(collapsedGroupsProvider.notifier)
            .toggle(TaskGroup.completed);
        await settle(tester);

        // 2. A task with everything: notes, subtasks, tags, reminders, repeat.
        container.read(openTaskRequestProvider.notifier).request(richId);
        await settle(tester);
        await shot(tester, n('02-task-detail'));

        // 3. The repeat choices.
        await tester.ensureVisible(labelled(l10n.repeat));
        await settle(tester);
        await tester.tap(labelled(l10n.repeat));
        await settle(tester);
        await shot(tester, n('03-repeat'));
        await popTop(tester);

        // 4. The reminder menu, then 5. the map picker.
        await tester.ensureVisible(labelled(l10n.addReminder));
        await settle(tester);
        await tester.tap(labelled(l10n.addReminder));
        await settle(tester);
        await shot(tester, n('04-reminder-menu'));
        await tester.tap(labelled(l10n.reminderAtLocation));
        await waitForTiles(tester);
        await shot(tester, n('05-location-picker'));
        await popTop(tester);

        // Close the task again.
        if (wide) {
          container.read(selectedTaskIdProvider.notifier).select(null);
        } else {
          await popTop(tester);
        }
        await settle(tester);

        // 6. Calendar week, 7. month.
        container.read(shellTabProvider.notifier).select(ShellTab.calendar);
        await settle(tester);
        await shot(tester, n('06-calendar-week'));
        await tester.tap(labelled(l10n.calendarMonth));
        await settle(tester);
        await shot(tester, n('07-calendar-month'));
        await tester.tap(labelled(l10n.calendarWeek));
        await settle(tester);

        // 6b. Tapping a class in the calendar: mark it there.
        await tester.ensureVisible(_classInCalendar());
        await settle(tester);
        await tester.tap(_classInCalendar());
        await settle(tester);
        await shot(tester, n('06b-calendar-class'));
        await popTop(tester);

        // 8. Settings.
        container.read(shellTabProvider.notifier).select(ShellTab.settings);
        await settle(tester);
        await shot(tester, n('08-settings'));

        // 10. The Lists tab, 11. a Watch later list, 12. a show with its
        // episodes (2.0.0).
        container.read(shellTabProvider.notifier).select(ShellTab.lists);
        await settle(tester);
        await shot(tester, n('10-lists'));
        // 10b. Adding a series.
        unawaited(showNewTitleDialog(top(tester), ListType.series));
        await settle(tester);
        await shot(tester, n('10b-new-title'));
        await popTop(tester);
        await tester.tap(labelled(_laterList));
        await settle(tester);
        await shot(tester, n('11-list'));
        await popTop(tester);
        await tester.tap(labelled(_seriesShow));
        await settle(tester);
        await shot(tester, n('12-list-item'));
        await tester.ensureVisible(find.byKey(const ValueKey('mark-season')));
        await settle(tester);
        await shot(tester, n('12b-episodes'));
        await popTop(tester);
        // The Films chip, so the film's card is near the top on phones.
        await tester.tap(find.byKey(const ValueKey('lists-filter-films')));
        await settle(tester);
        await tester.tap(labelled(_film));
        await settle(tester);
        await tester.ensureVisible(find.byKey(const ValueKey('mark-all')));
        await settle(tester);
        await shot(tester, n('12c-film-parts'));
        await popTop(tester);
        await tester.tap(find.byKey(const ValueKey('lists-filter-all')));
        await settle(tester);

        // 13. Lessons, 14. a semester, 15. a subject (M20).
        await tester.tap(labelled(l10n.lessonsTitle));
        await settle(tester);
        await shot(tester, n('13-lessons'));
        // 13b. A new semester's grades, 13c. the defaults page.
        unawaited(
          showSemesterEditor(
            top(tester),
            today: container.read(todayProvider),
            defaults: const LessonDefaults(),
          ),
        );
        await settle(tester);
        await tester.ensureVisible(find.text(l10n.lessonsResetBands).last);
        await settle(tester);
        await shot(tester, n('13b-semester-editor'));
        await popTop(tester);
        await tester.tap(find.byTooltip(l10n.lessonsDefaults).last);
        await settle(tester);
        await shot(tester, n('13c-lesson-defaults'));
        await popTop(tester);
        await tester.tap(labelled(_semesterName));
        await settle(tester);
        await shot(tester, n('14-semester'));
        await tester.tap(labelled(_subjectName));
        await settle(tester);
        await shot(tester, n('15-subject'));
        // 15b to 15d: the subject's editors.
        unawaited(
          showSubjectEditor(top(tester), defaults: const LessonDefaults()),
        );
        await settle(tester);
        await shot(tester, n('15b-subject-editor'));
        await popTop(tester);
        unawaited(
          showClassTimeEditor(
            top(tester),
            newId: 'tour',
            format: TimeFormat.h12,
          ),
        );
        await settle(tester);
        await shot(tester, n('15c-class-time'));
        await popTop(tester);
        unawaited(
          showGradeItemEditor(
            top(tester),
            today: container.read(todayProvider),
            format: TimeFormat.h12,
          ),
        );
        await settle(tester);
        await shot(tester, n('15d-grade-item'));
        await popTop(tester);
        await popTop(tester);
        await popTop(tester);
        await popTop(tester);

        // 16. Classes this week in the task list.
        container.read(shellTabProvider.notifier).select(ShellTab.tasks);
        await settle(tester);
        final taskScroll = find
            .ancestor(
              of: find.text('Pay the electricity bill').first,
              matching: find.byType(Scrollable),
            )
            .first;
        final taskPosition = tester.state<ScrollableState>(taskScroll).position;
        final classes = find.byKey(const ValueKey('week-classes'));
        while (classes.evaluate().isEmpty &&
            taskPosition.pixels < taskPosition.maxScrollExtent) {
          taskPosition.jumpTo(taskPosition.pixels + 200);
          await tester.pump();
        }
        await Scrollable.ensureVisible(tester.element(classes), alignment: 0.1);
        // Show the section's header too.
        taskPosition.jumpTo(math.max(0, taskPosition.pixels - 120));
        await settle(tester);
        await shot(tester, n('16-tasks-classes'));
        taskPosition.jumpTo(0);
        await settle(tester);
      }
    }

    // 9. An empty task list, in every design and look.
    final tasks = container.read(taskRepositoryProvider);
    for (final t in await db.select(db.tasks).get()) {
      await tasks.deleteTask(t.id);
    }
    for (final design in designs) {
      await container.read(settingsRepositoryProvider).setDesign(design);
      for (final look in looks) {
        await apply(tester, container, look);
        container.read(shellTabProvider.notifier).select(ShellTab.tasks);
        await settle(tester);
        await shot(tester, '${design.name}/${look.name}/09-empty');
      }
    }

    tester.view.reset();
    await tester.pumpWidget(const SizedBox.shrink());
    await db.close();
  });
}

Future<void> apply(
  WidgetTester tester,
  ProviderContainer container,
  Look look,
) async {
  tester.view
    ..devicePixelRatio = look.pixelRatio
    ..physicalSize = look.size * look.pixelRatio;
  final settings = container.read(settingsRepositoryProvider);
  await settings.setTheme(look.theme);
  await settings.setLanguage(look.language);
  await settle(tester);
}

/// A button or text with this label, or with this tooltip (icon buttons).
Finder labelled(String label) {
  final text = find.text(label);
  return text.evaluate().isNotEmpty ? text.last : find.byTooltip(label).last;
}

/// The first Calculus class shown in the calendar, whichever way the design
/// draws its title.
Finder _classInCalendar() => find
    .byWidgetPredicate(
      (w) => switch (w) {
        Semantics(:final properties) =>
          properties.label?.contains(_subjectName) ?? false,
        Text(:final data) => data?.contains(_subjectName) ?? false,
        RichText(:final text) => text.toPlainText().contains(_subjectName),
        _ => false,
      },
    )
    .first;

/// A context inside the page on top, to open a dialog or page from.
BuildContext top(WidgetTester tester) =>
    tester.element(find.byType(Scaffold).last);

/// Closes the top dialog, sheet, menu or page without saving.
Future<void> popTop(WidgetTester tester) async {
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).last);
  navigator.pop();
  await settle(tester);
}

/// Realistic sample data around today.
Future<void> seed(ProviderContainer container) async {
  final tasks = container.read(taskRepositoryProvider);
  final categories = container.read(categoryRepositoryProvider);
  final reminders = container.read(reminderRepositoryProvider);
  final places = container.read(placeRepositoryProvider);
  final today = container.read(todayProvider);

  final home = await categories.createCategory('Home', 0xFF43A047);
  final work = await categories.createCategory('Work', 0xFF1E88E5);
  final personal = await categories.createCategory('Personal', 0xFF8E24AA);
  final market = await places.createPlace(
    name: 'Market',
    latitude: 33.3406,
    longitude: 44.4009,
  );

  Future<Task> add(
    String title, {
    int? inDays,
    int? at,
    Priority priority = Priority.none,
    Category? category,
    String notes = '',
    String? rule,
    List<String> tags = const [],
    List<String> subtasks = const [],
  }) async {
    var task = await tasks.createTask(
      title: title,
      dueDate: inDays == null ? null : today.addDays(inDays),
      dueTimeMinutes: at,
      priority: priority,
      categoryId: category?.id,
    );
    if (notes.isNotEmpty || rule != null) {
      task = task.copyWith(notes: notes, recurrenceRule: () => rule);
      await tasks.saveTask(task);
    }
    final tagIds = <String>{};
    for (final name in tags) {
      tagIds.add((await tasks.findOrCreateTag(name)).id);
    }
    if (tagIds.isNotEmpty) await tasks.setTaskTags(task.id, tagIds);
    for (final s in subtasks) {
      await tasks.addSubtask(task.id, s);
    }
    return task;
  }

  String ymd(LocalDate d) =>
      '${d.year}${'${d.month}'.padLeft(2, '0')}${'${d.day}'.padLeft(2, '0')}';

  await add(
    'Pay the electricity bill',
    inDays: -2,
    priority: Priority.high,
    category: home,
  );
  await add('Reply to Sara about the report', inDays: -1, category: work);
  final rich = await add(
    richTask,
    inDays: 0,
    at: 18 * 60,
    priority: Priority.medium,
    category: personal,
    notes: 'Book the hotel near the citadel. Ask Ali if he can drive.',
    rule: 'DTSTART=${ymd(today)};FREQ=MONTHLY;BYMONTHDAY=${today.day}',
    tags: ['travel', 'family'],
    subtasks: ['Book the hotel', 'Check the car', 'Pack snacks'],
  );
  await reminders.addRelative(rich.id, 60);
  await reminders.addLocation(
    rich.id,
    placeId: market.id,
    radiusMeters: 50,
    trigger: LocationTrigger.arrive,
  );
  final standup = await add(
    'Team stand-up',
    inDays: 0,
    at: 9 * 60 + 30,
    category: work,
    rule: 'DTSTART=${ymd(today)};FREQ=WEEKLY;BYDAY=SU,MO,TU,WE,TH',
  );
  await reminders.addRelative(standup.id, 10);
  await add(
    'Buy bread and milk',
    inDays: 0,
    category: home,
    tags: ['shopping'],
  );
  await add(
    slidesTask,
    inDays: 1,
    at: 14 * 60,
    priority: Priority.high,
    category: work,
    subtasks: ['Sales numbers', 'Charts', 'Rehearse'],
  );
  await add('Call grandma', inDays: 2, category: personal);
  await add('Dentist appointment', inDays: 4, at: 11 * 60, category: personal);
  await add('Renew car insurance', inDays: 9, priority: Priority.low);
  await add('Read "Atomic Habits"', tags: ['reading']);
  await add('Fix the kitchen tap', category: home);
  final done = await add('Send the invoice', inDays: -1, category: work);
  await tasks.setDone(done.id, done: true);
  final skipped = await add('Pick up the dry cleaning', inDays: -1);
  await tasks.setDone(skipped.id, done: true, skipped: true);
  // A daily task left undone: the app keeps it in Overdue and adds today's.
  await add(
    'Water the plants',
    inDays: -2,
    category: home,
    rule: 'DTSTART=${ymd(today.addDays(-2))};FREQ=DAILY',
  );
}

const _laterList = 'Someday';
const _seriesShow = 'Dark';
const _film = 'Dune';

/// A made-up poster (two colours, a sun and a bar) as [itemId]'s photo, kept
/// on this device as if it came from the server.
Future<void> _poster(
  ListRepository lists,
  String itemId,
  int back,
  int fore,
) async {
  final c1 = img.ColorRgb8((back >> 16) & 255, (back >> 8) & 255, back & 255);
  final c2 = img.ColorRgb8((fore >> 16) & 255, (fore >> 8) & 255, fore & 255);
  final poster = img.Image(width: 400, height: 600)..clear(c1);
  img.fillCircle(poster, x: 200, y: 230, radius: 110, color: c2);
  img.fillRect(poster, x1: 60, y1: 430, x2: 340, y2: 470, color: c2);
  img.fillRect(poster, x1: 110, y1: 500, x2: 290, y2: 520, color: c2);
  final id = 'tour-$itemId';
  await lists.photos.store(id, img.encodeJpg(poster), sealedKey: '');
  await lists.setPhoto(itemId, id);
}

/// Sample titles for the Lists screens: series, anime and films as cards
/// (some with seasons and rated episodes), and a Watch later list.
Future<void> _seedLists(ProviderContainer container) async {
  final lists = container.read(listRepositoryProvider);
  final today = container.read(todayProvider);

  Future<ListItem> add(
    ListType type,
    String title, {
    ItemStatus status = ItemStatus.planned,
    int? rating,
    List<int> seasons = const [],
    (int, int)? at,
    bool favourite = false,
    ContinuingSchedule? schedule,
    String collection = '',
    int? part,
  }) async {
    final item = await lists.addTitle(type, title);
    for (final (i, count) in seasons.indexed) {
      await lists.addSeason(item.id, i + 1, episodeCount: count);
    }
    final saved = item.copyWith(
      status: status,
      rating: () => rating,
      favourite: favourite,
      season: () => at?.$1,
      episode: () => at?.$2,
      schedule: () => schedule,
      collection: collection,
      part: () => part,
    );
    await lists.saveItem(saved);
    return saved;
  }

  final weekly = RecurrenceRule(
    frequency: Frequency.weekly,
    start: today.addDays(2),
  ).toString();

  final dark = await add(
    ListType.series,
    _seriesShow,
    status: ItemStatus.watching,
    rating: 9,
    seasons: [10, 8, 8],
    at: (2, 3),
    favourite: true,
  );
  await _poster(lists, dark.id, 0xFF263238, 0xFFFFB300);
  for (final (episode, stars) in [(1, 8), (2, 10), (3, 9)]) {
    await lists.rateEpisode(dark.id, 2, episode, stars);
  }
  await lists.rateEpisode(dark.id, 1, 8, 10);
  final severance = await add(
    ListType.series,
    'Severance',
    status: ItemStatus.watching,
    seasons: [9, 10],
    at: (2, 3),
    rating: 8,
    schedule: ContinuingSchedule(rule: weekly, minutes: 21 * 60, remind: true),
  );
  await _poster(lists, severance.id, 0xFF0D47A1, 0xFFE3F2FD);
  final bear = await add(
    ListType.series,
    'The Bear',
    status: ItemStatus.completed,
    rating: 7,
  );
  await _poster(lists, bear.id, 0xFFB71C1C, 0xFFFFF3E0);

  final frieren = await add(
    ListType.anime,
    'Frieren',
    status: ItemStatus.watching,
    rating: 10,
    seasons: [28],
    at: (1, 12),
  );
  for (var episode = 1; episode <= 12; episode++) {
    await lists.rateEpisode(frieren.id, 1, episode, 8 + episode % 3);
  }
  await add(
    ListType.anime,
    'One Piece',
    status: ItemStatus.watching,
    at: (1, 2),
    schedule: ContinuingSchedule(rule: weekly, minutes: 18 * 60),
  );

  final dune = await add(
    ListType.films,
    _film,
    status: ItemStatus.watching,
    rating: 9,
    seasons: [3],
    at: (1, 2),
  );
  await lists.rateEpisode(dune.id, 1, 1, 8);
  await lists.rateEpisode(dune.id, 1, 2, 10);
  await add(
    ListType.films,
    'Past Lives',
    status: ItemStatus.completed,
    rating: 8,
  );

  final later = await lists.createList(
    _laterList,
    ListType.watchLater,
    0xFFFFB300,
  );
  for (final (title, kind) in [
    ('Perfect Days', ListType.films),
    ('Shōgun', ListType.series),
    ('Mushishi', ListType.anime),
  ]) {
    final item = await lists.addItem(later.id, title);
    await lists.saveItem(item.copyWith(kind: () => kind));
  }
}

const _semesterName = 'Autumn 2026';
const _subjectName = 'Calculus II';

/// A semester for the Lessons screens: three subjects with classes, marks,
/// lectures and grades, one exam coming up, and a class today.
Future<void> _seedLessons(ProviderContainer container) async {
  final lessons = container.read(lessonRepositoryProvider);
  final today = container.read(todayProvider);
  final semester = await lessons.createSemester(
    name: _semesterName,
    colorValue: 0xFF3949AB,
    start: today.addDays(-56),
    end: today.addDays(70),
    totalCredits: 30,
    grading: GradingScale.preset(GradingSystem.semester),
  );
  Future<Subject> subject(
    String name,
    double credits,
    List<ClassTime> times,
  ) async {
    final made = await lessons.addSubject(semester.id, name, credits: credits);
    final withTimes = made.copyWith(classTimes: times);
    await lessons.saveSubject(withTimes);
    return withTimes;
  }

  final calculus = await subject(_subjectName, 6, [
    ClassTime(
      id: 'a',
      weekday: today.weekday,
      start: 10 * 60,
      end: 11 * 60 + 30,
      room: 'B12',
    ),
    ClassTime(
      id: 'b',
      weekday: today.addDays(2).weekday,
      start: 8 * 60 + 30,
      end: 10 * 60,
      room: 'B12',
    ),
  ]);
  final databases = await subject('Databases', 5, [
    ClassTime(
      id: 'c',
      weekday: today.addDays(1).weekday,
      start: 12 * 60,
      end: 13 * 60 + 30,
    ),
  ]);
  await subject('Physics', 4, [
    ClassTime(
      id: 'd',
      weekday: today.addDays(3).weekday,
      start: 9 * 60,
      end: 10 * 60 + 30,
    ),
  ]);

  // Absent twice from Calculus; one class cancelled.
  await lessons.markClass(
    calculus.id,
    today.addDays(-7),
    'a',
    MarkState.absent,
  );
  await lessons.markClass(
    calculus.id,
    today.addDays(-14),
    'a',
    MarkState.absent,
  );
  await lessons.markClass(
    calculus.id,
    today.addDays(-21),
    'a',
    MarkState.cancelled,
  );
  await lessons.markClass(
    calculus.id,
    today.addDays(-28),
    'a',
    MarkState.attended,
  );

  final midterm = await lessons.addGradeItem(
    calculus.id,
    'Midterm',
    kind: GradeKind.midterm,
    fullMark: 30,
  );
  await lessons.saveGradeItem(midterm.copyWith(score: () => 24));
  final quiz = await lessons.addGradeItem(
    calculus.id,
    'Quiz 1',
    kind: GradeKind.quiz,
    fullMark: 10,
  );
  await lessons.saveGradeItem(quiz.copyWith(score: () => 8));
  final finalExam = await lessons.addGradeItem(
    calculus.id,
    'Final',
    kind: GradeKind.finalExam,
    fullMark: 60,
  );
  await lessons.saveGradeItem(
    finalExam.copyWith(
      date: () => today.addDays(5),
      timeMinutes: () => 9 * 60,
      remindMinutes: () => 1440,
    ),
  );
  final project = await lessons.addGradeItem(
    databases.id,
    'Project',
    kind: GradeKind.assignment,
    fullMark: 40,
  );
  await lessons.saveGradeItem(project.copyWith(score: () => 35));
}
