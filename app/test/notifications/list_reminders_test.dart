import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/background/background_sync.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/lesson_repository.dart';
import 'package:taskwise/data/repositories/list_repository.dart';
import 'package:taskwise/location/location_platform.dart';
import 'package:taskwise/location/location_reminder_sync.dart';
import 'package:taskwise/notifications/notifier.dart';
import 'package:taskwise/notifications/reminder_scheduler.dart';
import 'package:taskwise/state/providers.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../data/test_db.dart';

// Continuing series: their reminders go through the same planner as tasks,
// under the id `list:<item id>`, and never become tasks.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late NoopNotifier notifier;
  late ProviderContainer container;
  late ListRepository lists;
  late ListItem item;
  final now = DateTime(2026, 12, 9, 12); // A Wednesday.

  const fridays = ContinuingSchedule(
    rule: 'DTSTART=20261204;FREQ=WEEKLY;INTERVAL=1;BYDAY=FR',
    minutes: 20 * 60,
    remind: true,
  );

  setUp(() async {
    db = openTestDatabase();
    notifier = NoopNotifier();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        deviceIdProvider.overrideWithValue('phone'),
        clockProvider.overrideWithValue(() => now),
        reminderNotifierProvider.overrideWithValue(notifier),
        locationPlatformProvider.overrideWithValue(FakeLocationPlatform()),
      ],
    );
    lists = ListRepository(db, deviceId: 'phone', clock: () => now);
    final anime = await lists.createList('Anime', ListType.anime, 1);
    item = await lists.addItem(anime.id, 'Frieren');
    await lists.saveItem(item.copyWith(schedule: () => fridays));
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test('a continuing series with its reminder on is planned', () async {
    await refreshReminders(container);
    final plan = notifier.lastPlan;
    expect(plan.map((p) => p.taskId).toSet(), {'list:${item.id}'});
    expect(plan.first.title, 'New episode: Frieren');
    expect(plan.first.fireAt, DateTime(2026, 12, 11, 20));
    expect(plan.every((p) => p.projected), isTrue, reason: 'no Done button');
    // No task was made for it.
    expect(await db.select(db.tasks).get(), isEmpty);
  });

  test('turning the reminder off removes it', () async {
    await lists.saveItem(
      (await lists.getItem(item.id))!
          .copyWith(schedule: () => fridays.copyWith(remind: false)),
    );
    await refreshReminders(container);
    expect(notifier.lastPlan, isEmpty);
  });

  test('a deleted item is not planned', () async {
    await lists.deleteItem(item.id);
    await refreshReminders(container);
    expect(notifier.lastPlan, isEmpty);
  });

  test('Snooze brings it back later', () async {
    // As in the app, where the scheduler keeps listening.
    container
      ..listen(reminderSchedulerProvider, (_, _) {})
      ..listen(snoozesProvider, (_, _) {});
    await refreshReminders(container);
    final scheduler = container.read(reminderSchedulerProvider);
    await scheduler.handleAction(
      SnoozeAction('list:${item.id}', LocalDate(2026, 12, 11), 10),
    );
    while ((await container.read(snoozesProvider.future)).isEmpty) {
      await Future<void>.delayed(Duration.zero);
    }
    await refreshReminders(container);
    expect(
      notifier.lastPlan.where((p) => p.snoozed).single.fireAt,
      now.add(const Duration(minutes: 10)),
    );
  });

  test('Done or a tap opens the item and touches no task', () async {
    await refreshReminders(container);
    final scheduler = container.read(reminderSchedulerProvider);
    await scheduler.handleAction(
      DoneAction('list:${item.id}', LocalDate(2026, 12, 11)),
    );
    expect(container.read(openTaskRequestProvider), 'list:${item.id}');
    container.read(openTaskRequestProvider.notifier).clear();
    await scheduler.handleAction(
      OpenTaskAction('list:${item.id}', LocalDate(2026, 12, 11)),
    );
    expect(container.read(openTaskRequestProvider), 'list:${item.id}');
    expect(await db.select(db.tasks).get(), isEmpty);
  });

  group('lessons', () {
    late LessonRepository lessons;
    late Subject subject;
    // Wednesday 9 December: Thursday classes at 10:00, room 12.
    const thursdays = ClassTime(
      id: 'th',
      weekday: 4,
      start: 600,
      end: 690,
      room: '12',
    );

    setUp(() async {
      lessons = LessonRepository(db, deviceId: 'phone', clock: () => now);
      final semester = await lessons.createSemester(
        name: 'Autumn',
        colorValue: 1,
        start: LocalDate(2026, 10, 1),
        end: LocalDate(2026, 12, 24),
        grading: GradingScale.preset(GradingSystem.semester),
      );
      subject = await lessons.addSubject(
        semester.id,
        'Maths',
        remindMinutes: 10,
      );
      await lessons.saveSubject(subject.copyWith(classTimes: [thursdays]));
    });

    List<PlannedNotification> classes() => [
      for (final p in notifier.lastPlan)
        if (p.taskId == classTaskId(subject.id, 'th')) p,
    ];

    test('a class rings before it starts, every week (14 days ahead '
        'here)', () async {
      await refreshReminders(container);
      expect(classes().map((p) => p.fireAt), [
        DateTime(2026, 12, 10, 9, 50),
        DateTime(2026, 12, 17, 9, 50),
      ]);
      expect(classes().first.title, 'Maths · 12');
      expect(classes().every((p) => p.projected), isTrue);
    });

    test('a cancelled class does not ring', () async {
      await lessons.markClass(
        subject.id,
        LocalDate(2026, 12, 17),
        'th',
        MarkState.cancelled,
      );
      await refreshReminders(container);
      expect(classes().map((p) => p.occurrence), [LocalDate(2026, 12, 10)]);
    });

    test('an exam rings, and its text says so', () async {
      final exam = await lessons.addGradeItem(
        subject.id,
        'Midterm',
        kind: GradeKind.midterm,
        fullMark: 30,
      );
      await lessons.saveGradeItem(
        exam.copyWith(
          date: () => LocalDate(2026, 12, 11),
          timeMinutes: () => 9 * 60,
          remindMinutes: () => 24 * 60,
        ),
      );
      await refreshReminders(container);
      final planned = notifier.lastPlan.singleWhere(
        (p) => p.taskId == examTaskId(exam.id),
      );
      expect(planned.title, 'Midterm: Maths');
      expect(planned.fireAt, DateTime(2026, 12, 10, 9));
    });

    test('Done or a tap on a class opens it and touches no task', () async {
      await refreshReminders(container);
      final scheduler = container.read(reminderSchedulerProvider);
      final id = classTaskId(subject.id, 'th');
      await scheduler.handleAction(DoneAction(id, LocalDate(2026, 12, 10)));
      expect(container.read(openTaskRequestProvider), id);
      expect(await db.select(db.tasks).get(), isEmpty);
    });

    test('no reminder when it is off, or the subject is deleted', () async {
      await lessons.saveSubject(
        (await lessons.getSubject(subject.id))!
            .copyWith(remindMinutes: () => null),
      );
      await refreshReminders(container);
      expect(classes(), isEmpty);
      await lessons.saveSubject(
        (await lessons.getSubject(subject.id))!
            .copyWith(remindMinutes: () => 10),
      );
      await lessons.deleteSubject(subject.id);
      await refreshReminders(container);
      expect(classes(), isEmpty);
    });
  });
}
