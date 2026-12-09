// The list remembers its sort order and its collapsed sections.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/app_settings.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/settings_repository.dart';
import 'package:taskwise/state/providers.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../data/test_db.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = openTestDatabase());
  tearDown(() => db.close());

  /// The app as it starts: with the settings loaded first.
  Future<ProviderContainer> start() async {
    final settings = await SettingsRepository(db, deviceId: 'd').loadSettings();
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        deviceIdProvider.overrideWithValue('d'),
        initialSettingsProvider.overrideWithValue(settings),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('a first start sorts by due date, with Completed collapsed', () async {
    final app = await start();
    expect(app.read(taskSortProvider), TaskSort.dueDate);
    expect(app.read(collapsedGroupsProvider), {TaskGroup.completed});
  });

  test('a restart keeps the sort order and the collapsed sections', () async {
    var app = await start();
    await app.read(taskSortProvider.notifier).set(TaskSort.priority);
    await app.read(collapsedGroupsProvider.notifier).toggle(TaskGroup.later);
    await app
        .read(collapsedGroupsProvider.notifier)
        .toggle(TaskGroup.completed);
    expect(app.read(taskSortProvider), TaskSort.priority);

    app = await start();
    expect(app.read(taskSortProvider), TaskSort.priority);
    expect(app.read(collapsedGroupsProvider), {TaskGroup.later});

    // None collapsed is remembered too.
    await app.read(collapsedGroupsProvider.notifier).toggle(TaskGroup.later);
    app = await start();
    expect(app.read(collapsedGroupsProvider), isEmpty);
  });

  test('they stay on this device', () async {
    final app = await start();
    await app.read(taskSortProvider.notifier).set(TaskSort.title);
    await app.read(collapsedGroupsProvider.notifier).toggle(TaskGroup.today);
    final rows = await db.select(db.settings).get();
    expect(rows, hasLength(2));
    expect(rows.any((row) => row.synced), isFalse);
  });

  test('unknown values from another version are ignored', () async {
    const settings = AppSettings();
    expect(settings.taskSort, TaskSort.dueDate);
    for (final key in [SettingKeys.taskSort, SettingKeys.collapsedGroups]) {
      await db
          .into(db.settings)
          .insert(
            SettingsCompanion.insert(
              id: key,
              value: 'nonsense',
              updatedAt: DateTime.utc(2026),
            ),
          );
    }
    final app = await start();
    expect(app.read(taskSortProvider), TaskSort.dueDate);
    expect(app.read(collapsedGroupsProvider), isEmpty);
  });
}
