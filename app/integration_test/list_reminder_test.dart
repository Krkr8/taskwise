// A continuing series' reminder on the laptop, with the real desktop
// notifier: run it on Linux and watch the notification appear.
//
//   cd app && flutter test integration_test/list_reminder_test.dart -d linux
//
// It sets a series to two minutes from now, waits until the Linux
// notification plugin has shown "New episode: …", then sends what a click on
// it sends and checks that the show opens. Takes about three minutes.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:taskwise/notifications/desktop_notifier.dart';
import 'package:taskwise/notifications/notifier.dart';
import 'package:taskwise/notifications/reminder_scheduler.dart';
import 'package:taskwise/state/providers.dart';
import 'package:taskwise/ui/shared/lists/item_page.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a continuing series reminds on time and opens the show', (
    tester,
  ) async {
    final now = DateTime.now();
    final fireAt = now.add(const Duration(minutes: 2));
    if (fireAt.day != now.day) {
      markTestSkipped('Too close to midnight; run it again in a moment.');
      return;
    }
    await startApp(tester, notifier: DesktopNotifier());
    final container = containerOf(tester);
    final lists = container.read(listRepositoryProvider);
    late ListItem item;
    await tester.runAsync(() async {
      final list = await lists.createList(
        'Reminder check',
        ListType.series,
        0xFF3F51B5,
      );
      item = await lists.addItem(list.id, 'Probe show');
      final today = LocalDate.fromDateTime(now);
      final start =
          '${today.year}${'${today.month}'.padLeft(2, '0')}${'${today.day}'.padLeft(2, '0')}';
      await lists.saveItem(
        item.copyWith(
          status: ItemStatus.watching,
          schedule: () => ContinuingSchedule(
            rule: 'DTSTART=$start;FREQ=DAILY;INTERVAL=1',
            minutes: fireAt.hour * 60 + fireAt.minute,
            remind: true,
          ),
        ),
      );
    });

    // The Linux plugin keeps what it showed (with the payload a click
    // reports) in its runtime folder.
    final cache = File(
      '${Platform.environment['XDG_RUNTIME_DIR']}/'
      '${File('/proc/self/exe').resolveSymbolicLinksSync().split('/').last}/'
      'notification_plugin_cache.json',
    );
    String? payload;
    final deadline = fireAt.add(const Duration(minutes: 2));
    while (payload == null && DateTime.now().isBefore(deadline)) {
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 2)),
      );
      if (!cache.existsSync()) continue;
      final shown = jsonDecode(cache.readAsStringSync());
      for (final entry in (shown as List).cast<Map<String, Object?>>()) {
        final p = entry['payload'] as String?;
        if (p != null && p.contains('list:${item.id}')) payload = p;
      }
    }
    expect(payload, isNotNull, reason: 'no notification for the series');
    final firedAt = DateTime.now();
    // ignore: avoid_print
    print('Shown at $firedAt (planned $fireAt)');
    expect(
      firedAt
          .difference(
            DateTime(
              fireAt.year,
              fireAt.month,
              fireAt.day,
              fireAt.hour,
              fireAt.minute,
            ),
          )
          .inSeconds,
      lessThan(30),
    );

    // A click: the plugin reports the default action with that payload.
    final action = ActionIds.parse(null, payload);
    expect(action, isA<OpenTaskAction>());
    await container.read(reminderSchedulerProvider).handleAction(action!);
    await settle(tester);
    expect(find.byType(ItemPage), findsOneWidget);
    expect(find.text('Probe show'), findsWidgets);
  }, timeout: const Timeout(Duration(minutes: 6)));
}
