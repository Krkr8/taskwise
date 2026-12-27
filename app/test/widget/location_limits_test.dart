// Location reminders that ring only once, or only at certain hours, in every
// design's task page and the map picker.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/app_settings.dart';
import 'package:taskwise/state/providers.dart';
import 'package:taskwise/ui/shared/location/location_picker_page.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'app_test.dart' show appTest;

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Picks [hour]:[minute] in the time picker by typing it.
Future<void> _type(
  WidgetTester tester,
  String hour,
  String minute,
  String half,
) async {
  await _tap(tester, find.byTooltip('Switch to text input mode'));
  final fields = find.descendant(
    of: find.byType(TimePickerDialog),
    matching: find.byType(TextField),
  );
  await tester.enterText(fields.at(0), hour);
  await tester.enterText(fields.at(1), minute);
  await _tap(tester, find.text(half));
  await _tap(tester, find.text('OK'));
}

void main() {
  for (final design in AppDesign.values) {
    appTest('${design.name}: a location reminder that rings once, at certain '
        'hours', (tester, repo) async {
      final container = _container(tester);
      final task = await repo.createTask(title: 'Buy bread');
      await container
          .read(placeRepositoryProvider)
          .createPlace(name: 'Home', latitude: 33.31, longitude: 44.36);
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Buy bread'));
      await _tap(tester, find.text('Add reminder'));
      await _tap(tester, find.text('At a location…'));

      await _tap(tester, find.widgetWithText(ChoiceChip, 'Home'));
      await _tap(tester, find.widgetWithText(FilterChip, 'Only once'));
      expect(find.text('From 9:00 AM'), findsNothing);
      await _tap(tester, find.widgetWithText(FilterChip, 'Certain hours'));
      expect(find.text('From 9:00 AM'), findsOneWidget);
      expect(find.text('To 5:00 PM'), findsOneWidget);

      // The same time twice isn't a range.
      await _tap(tester, find.text('To 5:00 PM'));
      await _type(tester, '9', '00', 'AM');
      await _tap(tester, find.text('Save'));
      expect(find.text('Choose two different times.'), findsOneWidget);
      await _tap(tester, find.text('To 9:00 AM'));
      await _type(tester, '7', '30', 'AM');
      expect(find.text('To 7:30 AM the next day'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tap(tester, find.text('Save'));

      expect(find.byType(LocationPickerPage), findsNothing);
      const limits = '9:00 AM – 7:30 AM';
      expect(find.text('Only once · $limits'), findsOneWidget);
      expect(find.text('Arrive at Home · 30 m'), findsOneWidget);
      final reminders = container.read(reminderRepositoryProvider);
      Future<Reminder> stored() async => (await tester.runAsync(
        () async => (await reminders.watchLocationForTask(task.id).first),
      ))!.single;
      final saved = await stored();
      expect(
        (saved.once, saved.fromMinutes, saved.untilMinutes),
        (true, 540, 450),
      );

      // It rang; saving it again makes it ring once more.
      await reminders.markRang(
        saved,
        saved.updatedAt.add(const Duration(hours: 1)),
      );
      await tester.pumpAndSettle();
      final rang = find.text('Has rung · $limits');
      expect(rang, findsOneWidget);
      await _tap(tester, rang);
      expect(find.textContaining('This reminder has rung'), findsOneWidget);
      await _tap(tester, find.text('Save'));
      expect((await stored()).rangAt, isNull);

      // Back to every visit, at any hour.
      await _tap(tester, find.textContaining('Arrive at Home'));
      await _tap(tester, find.widgetWithText(FilterChip, 'Only once'));
      await _tap(tester, find.widgetWithText(FilterChip, 'Certain hours'));
      await _tap(tester, find.text('Save'));
      expect(find.text('Arrive at Home · 30 m'), findsOneWidget);
      expect(find.textContaining('Only once'), findsNothing);
      final plain = await stored();
      expect(
        (plain.once, plain.fromMinutes, plain.untilMinutes),
        (false, null, null),
      );
      expect(tester.takeException(), isNull);
    }, design: design);
  }
}
