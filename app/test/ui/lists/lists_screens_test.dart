import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/ui/shared/lists/rating_stars.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'lists_test_app.dart';

void main() {
  Future<TaskList> makeList(ListsTestApp app, String name, ListType type) =>
      app.run(() => app.lists.createList(name, type, 0xFF1E88E5));

  Future<ListItem> makeItem(ListsTestApp app, TaskList list, String title) =>
      app.run(() => app.lists.addItem(list.id, title));

  Future<ListItem?> item(ListsTestApp app, String id) =>
      app.run(() => app.lists.getItem(id));

  /// Taps star [index] (0 to 4) on its far half: a full star.
  Future<void> tapStar(ListsTestApp app, Finder stars, int index) async {
    final star = find.descendant(
      of: stars,
      matching: find.byKey(ValueKey('star-$index')),
    );
    await app.tester.ensureVisible(star);
    await app.tester.pumpAndSettle();
    final box = app.tester.getRect(star);
    final rtl =
        Directionality.of(app.tester.element(star)) == TextDirection.rtl;
    await app.tester.tapAt(
      Offset(rtl ? box.left + 3 : box.right - 3, box.center.dy),
    );
    await app.settle();
  }

  testWidgets('add a list, then an item to it', (tester) async {
    final app = await ListsTestApp.start(tester);
    expect(find.textContaining('No lists yet'), findsOneWidget);

    await app.tapText('New list');
    await app.type(find.widgetWithText(TextField, 'Name'), 'My anime');
    await app.tapText('Anime');
    await app.tapText('Save');
    expect(find.text('My anime'), findsOneWidget);
    expect(find.textContaining('Empty'), findsOneWidget);

    await app.tapText('My anime');
    await app.type(
      find.widgetWithText(TextField, 'Add to this list'),
      'Frieren',
      submit: true,
    );
    expect(find.text('Frieren'), findsOneWidget);
    final lists = await app.run(() => app.lists.getLists());
    expect(lists.single.type, ListType.anime);
  });

  testWidgets('+1 moves the progress and the month\'s stats', (tester) async {
    final app = await ListsTestApp.start(tester);
    final anime = await makeList(app, 'Anime', ListType.anime);
    final show = await makeItem(app, anime, 'Frieren');
    await app.settle();
    await app.tapText('Anime');
    await app.tap(find.byTooltip('+1 episode'));
    expect(find.text('S1 · E1'), findsOneWidget);
    expect((await item(app, show.id))!.status, ItemStatus.watching);

    await app.tester.pageBack();
    await app.settle();
    final stat = find.byKey(const ValueKey('stat-episodes'));
    expect(find.descendant(of: stat, matching: find.text('1')), findsOneWidget);
  });

  testWidgets('rate a show, a season and an episode', (tester) async {
    final app = await ListsTestApp.start(tester);
    final series = await makeList(app, 'Series', ListType.series);
    final show = await makeItem(app, series, 'Dark');
    await app.settle();
    await app.tapText('Series');
    await app.tapText('Dark');

    await tapStar(app, find.byKey(const ValueKey('item-rating')), 3);
    expect((await item(app, show.id))!.rating, 8);

    await app.tapText('Add a season');
    await tapStar(app, find.byKey(const ValueKey('season-1-rating')), 4);
    await app.tapText('Rate an episode');
    await app.type(find.widgetWithText(TextField, 'Episode number'), '3');
    await tapStar(app, find.byKey(const ValueKey('episode-dialog-rating')), 1);
    await app.tapText('Save');
    final parts = await app.run(() => app.lists.watchParts(show.id).first);
    expect(
      {for (final p in parts) (p.season, p.episode): p.rating},
      {(1, null): 10, (1, 3): 4},
    );
    expect(find.text('Episode 3'), findsOneWidget);
  });

  testWidgets('a continuing series with a reminder', (tester) async {
    final app = await ListsTestApp.start(tester);
    final anime = await makeList(app, 'Anime', ListType.anime);
    final show = await makeItem(app, anime, 'One Piece');
    await app.settle();
    await app.tapText('Anime');
    await app.tapText('One Piece');

    await app.tap(find.widgetWithText(SwitchListTile, 'Continuing series'));
    final schedule = (await item(app, show.id))!.schedule;
    expect(schedule, isNotNull);
    expect(schedule!.remind, isFalse, reason: 'only when asked');
    expect(RecurrenceRule.tryParse(schedule.rule), isNotNull);

    await app.tap(find.widgetWithText(SwitchListTile, 'Remind me'));
    expect((await item(app, show.id))!.schedule!.remind, isTrue);

    await app.tap(find.widgetWithText(SwitchListTile, 'Continuing series'));
    expect((await item(app, show.id))!.schedule, isNull);
  });

  testWidgets('Pick something for me shows something not started', (
    tester,
  ) async {
    final app = await ListsTestApp.start(tester);
    final later = await makeList(app, 'Later', ListType.watchLater);
    await makeItem(app, later, 'Dune');
    await app.settle();
    await app.tapText('Pick something for me');
    expect(find.text('Dune'), findsWidgets);
    expect(find.text('Another'), findsOneWidget);
  });

  testWidgets('Start watching moves a watch-later item', (tester) async {
    final app = await ListsTestApp.start(tester);
    final later = await makeList(app, 'Later', ListType.watchLater);
    final films = await makeList(app, 'Films', ListType.films);
    final film = await makeItem(app, later, 'Dune');
    await app.settle();
    await app.tapText('Later');
    await app.tapText('Dune');
    await app.tapText('Start watching');
    await app.tapText('Films');
    final moved = (await item(app, film.id))!;
    expect(moved.listId, films.id);
    expect(moved.status, ItemStatus.watching);
  });

  testWidgets('search finds items in every list', (tester) async {
    final app = await ListsTestApp.start(tester);
    final anime = await makeList(app, 'Anime', ListType.anime);
    final films = await makeList(app, 'Films', ListType.films);
    await makeItem(app, anime, 'Frieren');
    await makeItem(app, films, 'Free Solo');
    await makeItem(app, films, 'Dune');
    await app.settle();
    await app.type(find.widgetWithText(TextField, 'Search all lists'), 'fr');
    expect(find.text('Frieren'), findsOneWidget);
    expect(find.text('Free Solo'), findsOneWidget);
    expect(find.text('Dune'), findsNothing);
    await app.tapText('Frieren');
    expect(find.byKey(const ValueKey('item-rating')), findsOneWidget);
  });

  testWidgets('a checklist ticks items off', (tester) async {
    final app = await ListsTestApp.start(tester);
    final books = await makeList(app, 'Books', ListType.custom);
    final book = await makeItem(app, books, 'Dune');
    await app.settle();
    await app.tapText('Books');
    await app.tap(find.byType(Checkbox));
    expect((await item(app, book.id))!.done, isTrue);
  });

  testWidgets('deleting a list can be undone', (tester) async {
    final app = await ListsTestApp.start(tester);
    final films = await makeList(app, 'Films', ListType.films);
    await makeItem(app, films, 'Dune');
    await app.settle();
    await app.tapText('Films');
    await app.tap(find.byTooltip('Delete list'));
    await app.tap(find.widgetWithText(FilledButton, 'Delete'));
    expect(find.text('List deleted'), findsOneWidget);
    expect(await app.run(() => app.lists.getLists()), isEmpty);
    await app.tapText('Undo');
    expect(await app.run(() => app.lists.getLists()), hasLength(1));
    expect(
      await app.run(() => app.lists.watchItems(films.id).first),
      hasLength(1),
    );
  });

  testWidgets('deleting an item can be undone', (tester) async {
    final app = await ListsTestApp.start(tester);
    final films = await makeList(app, 'Films', ListType.films);
    final film = await makeItem(app, films, 'Dune');
    await app.settle();
    await app.tapText('Films');
    await app.tapText('Dune');
    await app.tap(find.byTooltip('Delete'));
    expect(find.text('Removed from the list'), findsOneWidget);
    expect(await item(app, film.id), isNull);
    await app.tapText('Undo');
    expect(await item(app, film.id), isNotNull);
  });

  group('in Arabic, right to left', () {
    testWidgets('the tab, a list and its stars', (tester) async {
      final app = await ListsTestApp.start(tester, locale: 'ar');
      final films = await makeList(app, 'أفلام', ListType.films);
      final film = await makeItem(app, films, 'الكثيب');
      await app.settle();
      expect(find.text('اختر لي شيئًا'), findsOneWidget);
      await app.tapText('أفلام');
      await app.tapText('الكثيب');
      await tapStar(app, find.byKey(const ValueKey('item-rating')), 2);
      expect((await item(app, film.id))!.rating, 6);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a desktop window shows the same screens', (tester) async {
    final app = await ListsTestApp.start(tester, size: const Size(1280, 800));
    final anime = await makeList(app, 'Anime', ListType.anime);
    await makeItem(app, anime, 'Frieren');
    await app.settle();
    await app.tapText('Anime');
    await app.tapText('Frieren');
    expect(find.byKey(const ValueKey('item-rating')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rating stars: half stars, clearing, and what a screen reader '
      'says', (tester) async {
    int? value = 2;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => RatingStars(
              value: value,
              semanticLabel: 'Rating',
              valueLabel: (stars) => '$stars of 5 stars',
              onChanged: (v) => setState(() => value = v),
            ),
          ),
        ),
      ),
    );
    final star = tester.getRect(find.byKey(const ValueKey('star-1')));
    await tester.tapAt(Offset(star.left + 3, star.center.dy));
    expect(value, 3, reason: 'the near half of the second star');
    await tester.pump();
    await tester.tapAt(Offset(star.left + 3, star.center.dy));
    await tester.pump();
    expect(value, isNull);
    await tester.tapAt(Offset(star.right - 3, star.center.dy));
    await tester.pump();
    expect(value, 4);
    expect(
      tester.getSemantics(find.byType(RatingStars)),
      matchesSemantics(
        label: 'Rating',
        value: '2 of 5 stars',
        hasIncreaseAction: true,
        hasDecreaseAction: true,
      ),
    );
  });
}
