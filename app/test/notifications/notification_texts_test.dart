import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:taskwise/data/app_settings.dart';
import 'package:taskwise/l10n/app_localizations.dart';
import 'package:taskwise/notifications/notifier.dart';
import 'package:taskwise/notifications/reminder_scheduler.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

void main() {
  setUpAll(initializeDateFormatting);

  final planned = PlannedNotification(
    id: 1,
    taskId: 'task-1',
    occurrence: LocalDate(2026, 12, 9),
    fireAt: DateTime(2026, 12, 9, 9),
    title: 'خبز "and" {milk}',
    projected: false,
  );

  group('a Windows notification gives a button back as one text', () {
    // Exactly what the plugin reports: what the button carries, twice.
    NotificationAction? press(String text) => ActionIds.parseWindows(text);
    final payload = NotificationPayload.of(planned);

    test('done', () {
      final action = press(ActionIds.forWindows(ActionIds.done, payload));
      expect(action, isA<DoneAction>());
      expect((action! as DoneAction).taskId, 'task-1');
    });

    test('snooze', () {
      final action = press(ActionIds.forWindows(ActionIds.snooze(15), payload));
      expect(action, isA<SnoozeAction>());
      expect((action! as SnoozeAction).taskId, 'task-1');
      expect((action as SnoozeAction).minutes, 15);
    });

    test('the notification itself opens the task', () {
      expect(press(payload.encode()), isA<OpenTaskAction>());
    });

    test('anything else is ignored', () {
      for (final text in ['', 'done', 'done {', '{}']) {
        expect(press(text), isNull);
      }
      expect(ActionIds.parseWindows(null), isNull);
    });

    test('a button leaves out the title, which can be long', () {
      // Windows refuses notifications over 5 KB.
      expect(
        ActionIds.forWindows(ActionIds.done, payload).length,
        lessThan(120),
      );
    });
  });

  group('the text under the title', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final stamp = DateTime.utc(2026, 12);
    String body({LocalDate? due}) => notificationBody(l10n, planned, [
      TaskEntry(
        task: Task(
          id: 'task-1',
          title: 'Buy bread',
          dueDate: due,
          createdAt: stamp,
          updatedAt: stamp,
          updatedByDevice: 'me',
        ),
      ),
    ], TimeFormat.h24);

    test('says when the task is due', () {
      expect(body(due: LocalDate(2026, 12, 9)), 'Due: Today');
    });

    test('never makes up a due date', () {
      expect(body(), 'Reminder');
    });

    test('a new episode says when it comes out', () {
      final episode = PlannedNotification(
        id: 2,
        taskId: 'list:item-1',
        occurrence: LocalDate(2026, 12, 9),
        fireAt: DateTime(2026, 12, 9, 20),
        title: 'New episode: Frieren',
        projected: true,
      );
      final show = Task(
        id: 'list:item-1',
        title: 'New episode: Frieren',
        dueDate: LocalDate(2026, 12, 9),
        dueTimeMinutes: 20 * 60,
        createdAt: stamp,
        updatedAt: stamp,
        updatedByDevice: 'me',
      );
      String text(AppLocalizations l10n) => notificationBody(
        l10n,
        episode,
        const [],
        TimeFormat.h12,
        extra: [show],
      );
      expect(text(l10n), 'Comes out: Today, 8:00 PM');
      final ar = text(lookupAppLocalizations(const Locale('ar')));
      expect(ar, startsWith('موعد الحلقة: '));
    });

    test('a class and an exam say what they are', () {
      String text(String taskId) => notificationBody(
        l10n,
        PlannedNotification(
          id: 3,
          taskId: taskId,
          occurrence: LocalDate(2026, 12, 9),
          fireAt: DateTime(2026, 12, 9, 9, 50),
          title: 'Maths',
          projected: true,
        ),
        const [],
        TimeFormat.h12,
        extra: [
          Task(
            id: taskId,
            title: 'Maths',
            dueDate: LocalDate(2026, 12, 9),
            dueTimeMinutes: 10 * 60,
            createdAt: stamp,
            updatedAt: stamp,
          ),
        ],
      );
      expect(text(classTaskId('s', 'th')), 'Class: Today, 10:00 AM');
      expect(text(examTaskId('g')), 'Exam: Today, 10:00 AM');
    });
  });

  test('snooze buttons are short enough for Windows', () {
    final en = lookupAppLocalizations(const Locale('en'));
    expect(snoozeLabel(en, 5), 'Snooze 5 min');
    expect(snoozeLabel(en, 60), 'Snooze 1 hour');
    final ar = lookupAppLocalizations(const Locale('ar'));
    expect(snoozeLabel(ar, 15), 'تأجيل 15 دقيقة');
  });
}
