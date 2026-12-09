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
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:taskwise/data/repositories/list_repository.dart';
import 'package:taskwise/data/app_settings.dart';
import 'package:taskwise/l10n/app_localizations.dart';
import 'package:taskwise/state/providers.dart';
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

        // 8. Settings.
        container.read(shellTabProvider.notifier).select(ShellTab.settings);
        await settle(tester);
        await shot(tester, n('08-settings'));

        // 10. The Lists tab, 11. a list, 12. one of its shows (M19).
        container.read(shellTabProvider.notifier).select(ShellTab.lists);
        await settle(tester);
        await shot(tester, n('10-lists'));
        await tester.tap(labelled(_seriesList));
        await settle(tester);
        await shot(tester, n('11-list'));
        await tester.tap(labelled(_seriesShow));
        await settle(tester);
        await shot(tester, n('12-list-item'));
        await popTop(tester);
        await popTop(tester);

        // 13. Lessons, 14. a semester, 15. a subject (M20).
        await tester.tap(labelled(l10n.lessonsTitle));
        await settle(tester);
        await shot(tester, n('13-lessons'));
        await tester.tap(labelled(_semesterName));
        await settle(tester);
        await shot(tester, n('14-semester'));
        await tester.tap(labelled(_subjectName));
        await settle(tester);
        await shot(tester, n('15-subject'));
        await popTop(tester);
        await popTop(tester);
        await popTop(tester);

        // 16. The task list with the Today strip on.
        await container
            .read(settingsRepositoryProvider)
            .setShowLessonsInTasks(true);
        container.read(shellTabProvider.notifier).select(ShellTab.tasks);
        await settle(tester);
        await shot(tester, n('16-tasks-today-strip'));
        await container
            .read(settingsRepositoryProvider)
            .setShowLessonsInTasks(false);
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

const _seriesList = 'TV nights';
const _seriesShow = 'Dark';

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

/// Sample lists for the Lists screens: a few of every type, some watched.
Future<void> _seedLists(ProviderContainer container) async {
  final lists = container.read(listRepositoryProvider);
  final today = container.read(todayProvider);

  Future<ListItem> add(
    TaskList list,
    String title, {
    ItemStatus status = ItemStatus.planned,
    int? rating,
    int episodes = 0,
    bool favourite = false,
    bool done = false,
    ContinuingSchedule? schedule,
    String collection = '',
    int? part,
  }) async {
    final item = await lists.addItem(list.id, title, status: status);
    for (var i = 0; i < episodes; i++) {
      await lists.addEpisode(item.id);
    }
    final now = (await lists.getItem(item.id))!;
    final saved = now.copyWith(
      status: status,
      rating: () => rating,
      favourite: favourite,
      done: done,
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

  final tv = await lists.createList(_seriesList, ListType.series, 0xFF3949AB);
  final dark = await add(
    tv,
    _seriesShow,
    status: ItemStatus.watching,
    rating: 9,
    episodes: 5,
    favourite: true,
  );
  await _poster(lists, dark.id, 0xFF263238, 0xFFFFB300);
  await lists.savePart(dark.id, season: 1, rating: () => 10);
  await lists.savePart(dark.id, season: 1, episode: 8, rating: () => 10);
  await lists.savePart(dark.id, season: 2, rating: () => 8);
  final severance = await add(
    tv,
    'Severance',
    status: ItemStatus.watching,
    episodes: 3,
    rating: 8,
    schedule: ContinuingSchedule(rule: weekly, minutes: 21 * 60, remind: true),
  );
  await _poster(lists, severance.id, 0xFF0D47A1, 0xFFE3F2FD);
  final bear = await add(
    tv,
    'The Bear',
    status: ItemStatus.completed,
    rating: 7,
  );
  await _poster(lists, bear.id, 0xFFB71C1C, 0xFFFFF3E0);
  await add(tv, 'Slow Horses');

  final anime = await lists.createList(
    'Anime club',
    ListType.anime,
    0xFFD81B60,
  );
  await add(
    anime,
    'Frieren',
    status: ItemStatus.watching,
    rating: 10,
    episodes: 12,
  );
  await add(
    anime,
    'One Piece',
    status: ItemStatus.watching,
    episodes: 2,
    schedule: ContinuingSchedule(rule: weekly, minutes: 18 * 60),
  );

  final films = await lists.createList(
    'Film diary',
    ListType.films,
    0xFFF4511E,
  );
  await add(
    films,
    'Dune: Part Two',
    status: ItemStatus.completed,
    rating: 9,
    collection: 'Dune',
    part: 2,
  );
  await add(films, 'Past Lives', status: ItemStatus.completed, rating: 8);

  final later = await lists.createList(
    'Someday',
    ListType.watchLater,
    0xFFFFB300,
  );
  await add(later, 'Perfect Days');
  await add(later, 'Shōgun');

  final books = await lists.createList('Books', ListType.custom, 0xFF43A047);
  await add(books, 'Piranesi', done: true);
  await add(books, 'The Left Hand of Darkness');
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

  for (final (title, status) in [
    ('Limits and continuity', LectureStatus.revised),
    ('Derivatives', LectureStatus.studied),
    ('Integration by parts', LectureStatus.attended),
    ('Series', LectureStatus.none),
  ]) {
    final lecture = await lessons.addLecture(calculus.id, title);
    await lessons.saveLecture(lecture.copyWith(status: status));
  }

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
