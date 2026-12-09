import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/background/background_sync.dart';
import 'package:taskwise/data/app_settings.dart';
import 'package:taskwise/data/repositories/list_repository.dart';
import 'package:taskwise/data/repositories/settings_repository.dart';
import 'package:taskwise/location/location_platform.dart';
import 'package:taskwise/location/location_reminder_sync.dart';
import 'package:taskwise/notifications/notifier.dart';
import 'package:taskwise/notifications/reminder_scheduler.dart';
import 'package:taskwise/state/providers.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../data/test_db.dart';

/// Writes each notification's text, as the phone's notifier does when it
/// schedules them.
class _TextNotifier extends NoopNotifier {
  final bodies = <String>[];

  @override
  Future<void> apply(
    List<PlannedNotification> plan,
    NotificationTexts texts, {
    void Function(DateTime checkedUpTo)? onShown,
  }) async {
    bodies
      ..clear()
      ..addAll(plan.map(texts.body));
    await super.apply(plan, texts, onShown: onShown);
  }
}

// The phone's background run has no app on screen, so nothing has loaded
// the date names (the app's MaterialApp does that). Without them, writing
// "Fri, Dec 11, 8:00 PM" fails and the run stops half-way.
//
// Each test file runs in its own isolate, so nothing else in this file may
// load them first.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final language in [AppLanguage.en, AppLanguage.ar]) {
    test(
      'the background run writes reminder texts in ${language.name}',
      () async {
        final now = DateTime(2026, 12, 9, 12); // A Wednesday.
        final db = openTestDatabase();
        await SettingsRepository(db, deviceId: 'phone').setLanguage(language);
        final notifier = _TextNotifier();
        final container = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            deviceIdProvider.overrideWithValue('phone'),
            clockProvider.overrideWithValue(() => now),
            reminderNotifierProvider.overrideWithValue(notifier),
            locationPlatformProvider.overrideWithValue(FakeLocationPlatform()),
          ],
        );
        addTearDown(() async {
          container.dispose();
          await db.close();
        });
        final lists = ListRepository(db, deviceId: 'phone', clock: () => now);
        final anime = await lists.createList('Anime', ListType.anime, 1);
        final item = await lists.addItem(anime.id, 'Frieren');
        await lists.saveItem(
          item.copyWith(
            schedule: () => const ContinuingSchedule(
              rule: 'DTSTART=20261204;FREQ=WEEKLY;INTERVAL=1;BYDAY=FR',
              minutes: 20 * 60,
              remind: true,
            ),
          ),
        );

        await prepareBackgroundRun();
        await refreshReminders(container);

        expect(notifier.bodies, isNotEmpty);
        expect(
          notifier.bodies.first,
          contains(language == AppLanguage.en ? '8:00 PM' : '8:00'),
        );
      },
    );
  }
}
