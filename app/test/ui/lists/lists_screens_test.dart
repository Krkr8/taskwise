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

  Future<ListItem> makeTitle(ListsTestApp app, ListType type, String title) =>
      app.run(() => app.lists.addTitle(type, title));

  testWidgets('adding an anime puts its card straight on the tab', (
    tester,
  ) async {
    final app = await ListsTestApp.start(tester);
    expect(find.textContaining('Nothing here yet'), findsOneWidget);
    expect(find.byKey(const ValueKey('stat-episodes')), findsNothing);

    await app.tapText('Add');
    await app.tap(find.byKey(const ValueKey('add-anime')));
    await app.type(find.byKey(const ValueKey('title-name')), 'Frieren');
    await app.tapText('Save');
    expect(find.text('Frieren'), findsOneWidget);
    expect(find.textContaining('Nothing here yet'), findsNothing);
    final shown = await app.run(() => app.lists.getLists());
    expect(shown.single.type, ListType.anime);

    await app.tapText('Frieren');
    expect(find.byKey(const ValueKey('item-rating')), findsOneWidget);
  });

  testWidgets('the chips show one kind at a time', (tester) async {
    final app = await ListsTestApp.start(tester);
    await makeTitle(app, ListType.anime, 'Frieren');
    await makeTitle(app, ListType.films, 'Dune');
    await makeList(app, 'From Sara', ListType.watchLater);
    await app.settle();
    expect(find.text('Semesters'), findsOneWidget);
    expect(find.text('Frieren'), findsOneWidget);
    expect(find.text('Dune'), findsOneWidget);
    expect(find.text('From Sara'), findsOneWidget);

    await app.tap(find.byKey(const ValueKey('lists-filter-films')));
    expect(find.text('Dune'), findsOneWidget);
    expect(find.text('Frieren'), findsNothing);
    expect(find.text('From Sara'), findsNothing);
    expect(find.text('Semesters'), findsNothing);

    await app.tap(find.byKey(const ValueKey('lists-filter-watchLater')));
    expect(find.text('From Sara'), findsOneWidget);
    expect(find.text('Dune'), findsNothing);
  });

  testWidgets('an old checklist shows as a Watch later list', (tester) async {
    final app = await ListsTestApp.start(tester);
    final books = await makeList(app, 'Books', ListType.custom);
    await makeItem(app, books, 'Dune');
    await app.settle();
    expect(find.text('Watch later'), findsWidgets);
    await app.tapText('Books');
    expect(find.byType(Checkbox), findsNothing);
    expect(find.byKey(const ValueKey('pick-for-me')), findsOneWidget);
  });

  testWidgets('episodes: tick, a whole season, stars and averages', (
    tester,
  ) async {
    final app = await ListsTestApp.start(tester);
    final show = await makeTitle(app, ListType.series, 'Dark');
    await app.settle();
    await app.tapText('Dark');
    expect(find.byTooltip('+1 episode'), findsNothing);

    await app.tap(find.byKey(const ValueKey('add-season')));
    await app.type(find.byKey(const ValueKey('episode-count-dialog')), '10');
    await app.tapText('Save');
    expect(find.byKey(const ValueKey('episode-1')), findsOneWidget);

    await app.tap(find.byKey(const ValueKey('episode-7-tick')));

    var after = (await item(app, show.id))!;
    expect((after.season, after.episode), (1, 7));
    expect(after.status, ItemStatus.watching);
    // The list scrolled to episode 7; the ones around it show their ticks.
    final ticks = [
      for (var n = 4; n <= 8; n++)
        app.tester
            .widget<Checkbox>(find.byKey(ValueKey('episode-$n-tick')))
            .value,
    ];
    expect(ticks, [true, true, true, true, false]);

    await tapStar(app, find.byKey(const ValueKey('episode-5-rating')), 3);
    await tapStar(app, find.byKey(const ValueKey('episode-6-rating')), 1);
    expect(find.text('Season ★ 3'), findsOneWidget);

    await app.tap(find.byKey(const ValueKey('mark-season')));
    after = (await item(app, show.id))!;
    expect((after.season, after.episode), (1, 10));
    expect(find.text('Season watched'), findsOneWidget);

    // A second season, then back to the first with the arrows.
    await app.tap(find.byKey(const ValueKey('add-season')));
    await app.type(find.byKey(const ValueKey('episode-count-dialog')), '8');
    await app.tapText('Save');
    expect(find.text('Season 2'), findsOneWidget);
    await app.tap(find.byKey(const ValueKey('season-prev')));
    expect(find.text('Season 1'), findsOneWidget);
    expect(find.textContaining('Whole show ★ 3'), findsOneWidget);
  });

  testWidgets('a new series starts with its seasons and episodes, and the '
      'counts can be changed on its page', (tester) async {
    final app = await ListsTestApp.start(tester);
    await app.tapText('Add');
    await app.tap(find.byKey(const ValueKey('add-series')));
    await app.type(find.byKey(const ValueKey('title-name')), 'Dark');
    await app.type(find.byKey(const ValueKey('title-seasons')), '3');
    await app.type(find.byKey(const ValueKey('title-episodes')), '8');
    await app.tapText('Save');
    await app.tapText('Dark');
    expect(find.text('3 seasons'), findsOneWidget);
    expect(find.text('8 episodes'), findsOneWidget);
    expect(find.byKey(const ValueKey('episode-1')), findsOneWidget);

    // This season's episodes.
    await app.tap(find.byKey(const ValueKey('episode-count')));
    await app.type(find.byKey(const ValueKey('episode-count-dialog')), '10');
    await app.tapText('Save');
    expect(find.text('10 episodes'), findsOneWidget);

    // Fewer seasons, then Undo.
    await app.tap(find.byKey(const ValueKey('season-count')));
    await app.type(find.byKey(const ValueKey('season-count-dialog')), '1');
    await app.tapText('Save');
    expect(find.text('1 season'), findsOneWidget);
    expect(find.text('Seasons removed'), findsOneWidget);
    await app.tapText('Undo');
    expect(find.text('3 seasons'), findsOneWidget);
  });

  testWidgets('Completed ticks every episode of every season', (tester) async {
    final app = await ListsTestApp.start(tester);
    final show = await app.run(
      () => app.lists.addTitle(
        ListType.anime,
        'Frieren',
        seasons: 2,
        episodes: 12,
      ),
    );
    await app.settle();
    await app.tapText('Frieren');
    await app.tap(find.byType(DropdownButtonFormField<ItemStatus>));
    await app.tapText('Completed');
    final after = (await item(app, show.id))!;
    expect(after.status, ItemStatus.completed);
    expect((after.season, after.episode), (2, 12));
    expect(find.text('Season watched'), findsOneWidget);
  });

  testWidgets('a film has parts: listed when more than one, ticked and '
      'rated like episodes', (tester) async {
    final app = await ListsTestApp.start(tester);
    await app.tapText('Add');
    await app.tap(find.byKey(const ValueKey('add-films')));
    expect(find.byKey(const ValueKey('title-seasons')), findsNothing);
    await app.type(find.byKey(const ValueKey('title-name')), 'Dune');
    await app.type(find.byKey(const ValueKey('title-parts')), '3');
    await app.tapText('Save');
    await app.tapText('Dune');
    expect(find.text('Parts'), findsOneWidget);
    expect(find.text('3 parts'), findsOneWidget);
    expect(find.byKey(const ValueKey('season-next')), findsNothing);

    await app.tap(find.byKey(const ValueKey('episode-2-tick')));
    await tapStar(app, find.byKey(const ValueKey('episode-1-rating')), 3);
    expect(find.text('★ 4'), findsOneWidget);
    await app.tap(find.byKey(const ValueKey('mark-all')));
    expect(find.text('All watched'), findsOneWidget);

    // One part: nothing to list.
    await app.tap(find.byKey(const ValueKey('part-count')));
    await app.type(find.byKey(const ValueKey('part-count-dialog')), '1');
    await app.tapText('Save');
    expect(find.text('1 part'), findsOneWidget);
    expect(find.byKey(const ValueKey('episode-1')), findsNothing);
  });

  testWidgets('a single film added the old way still shows 1 part', (
    tester,
  ) async {
    final app = await ListsTestApp.start(tester);
    await makeTitle(app, ListType.films, 'Past Lives');
    await app.settle();
    await app.tapText('Past Lives');
    expect(find.text('1 part'), findsOneWidget);
    expect(find.byKey(const ValueKey('mark-all')), findsNothing);
  });

  testWidgets('rate a show', (tester) async {
    final app = await ListsTestApp.start(tester);
    final show = await makeTitle(app, ListType.series, 'Dark');
    await app.settle();
    await app.tapText('Dark');
    await tapStar(app, find.byKey(const ValueKey('item-rating')), 3);
    expect((await item(app, show.id))!.rating, 8);
  });

  testWidgets('a continuing series with a reminder', (tester) async {
    final app = await ListsTestApp.start(tester);
    final show = await makeTitle(app, ListType.anime, 'One Piece');
    await app.settle();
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

  testWidgets('Pick for me is only in a Watch later list', (tester) async {
    final app = await ListsTestApp.start(tester);
    final later = await makeList(app, 'Later', ListType.watchLater);
    await makeItem(app, later, 'Dune');
    await app.settle();
    expect(find.text('Pick for me'), findsNothing);
    await app.tapText('Later');
    await app.tapText('Pick for me');
    expect(find.text('Dune'), findsWidgets);
    expect(find.text('Another'), findsOneWidget);
  });

  testWidgets('Start watching turns an entry into a card', (tester) async {
    final app = await ListsTestApp.start(tester);
    final later = await makeList(app, 'Later', ListType.watchLater);
    final film = await makeItem(app, later, 'Dune');
    await app.settle();
    await app.tapText('Later');
    await app.tapText('Dune');
    await app.tap(find.byKey(const ValueKey('kind-films')));
    expect((await item(app, film.id))!.kind, ListType.films);
    await app.tap(find.byKey(const ValueKey('start-watching')));
    final moved = (await item(app, film.id))!;
    expect(moved.listId, app.lists.shelfId(ListType.films));
    expect(moved.status, ItemStatus.watching);
    await app.tester.pageBack();
    await app.settle();
    await app.tester.pageBack();
    await app.settle();
    expect(find.text('Dune'), findsOneWidget);
  });

  testWidgets('Start watching without a kind asks for one', (tester) async {
    final app = await ListsTestApp.start(tester);
    final later = await makeList(app, 'Later', ListType.watchLater);
    final show = await makeItem(app, later, 'Frieren');
    await app.settle();
    await app.tapText('Later');
    await app.tapText('Frieren');
    await app.tap(find.byKey(const ValueKey('start-watching')));
    await app.tapText('Anime');
    expect((await item(app, show.id))!.kind, ListType.anime);
  });

  testWidgets('search finds titles and entries', (tester) async {
    final app = await ListsTestApp.start(tester);
    final later = await makeList(app, 'Later', ListType.watchLater);
    await makeTitle(app, ListType.anime, 'Frieren');
    await makeItem(app, later, 'Free Solo');
    await makeTitle(app, ListType.films, 'Dune');
    await app.settle();
    await app.type(find.widgetWithText(TextField, 'Search all lists'), 'fr');
    expect(find.text('Frieren'), findsOneWidget);
    expect(find.text('Free Solo'), findsOneWidget);
    expect(find.text('Dune'), findsNothing);
    await app.tapText('Frieren');
    expect(find.byKey(const ValueKey('item-rating')), findsOneWidget);
  });

  testWidgets('deleting a Watch later list can be undone', (tester) async {
    final app = await ListsTestApp.start(tester);
    final later = await makeList(app, 'Later', ListType.watchLater);
    await makeItem(app, later, 'Dune');
    await app.settle();
    await app.tapText('Later');
    await app.tap(find.byTooltip('Delete list'));
    await app.tap(find.widgetWithText(FilledButton, 'Delete'));
    expect(find.text('List deleted'), findsOneWidget);
    expect(await app.run(() => app.lists.getLists()), isEmpty);
    await app.tapText('Undo');
    expect(await app.run(() => app.lists.getLists()), hasLength(1));
    expect(
      await app.run(() => app.lists.watchItems(later.id).first),
      hasLength(1),
    );
  });

  testWidgets('deleting a title can be undone', (tester) async {
    final app = await ListsTestApp.start(tester);
    final film = await makeTitle(app, ListType.films, 'Dune');
    await app.settle();
    await app.tapText('Dune');
    await app.tap(find.byTooltip('Delete'));
    expect(find.text('Removed from the list'), findsOneWidget);
    expect(await item(app, film.id), isNull);
    await app.tapText('Undo');
    expect(await item(app, film.id), isNotNull);
  });

  testWidgets('deleting a season can be undone', (tester) async {
    final app = await ListsTestApp.start(tester);
    final show = await makeTitle(app, ListType.anime, 'Frieren');
    await app.run(() => app.lists.addSeason(show.id, 1, episodeCount: 12));
    await app.run(() => app.lists.rateEpisode(show.id, 1, 2, 8));
    await app.settle();
    await app.tapText('Frieren');
    await app.tap(find.byKey(const ValueKey('season-1-menu')));
    await app.tapText('Delete season');
    expect(find.text('Season deleted'), findsOneWidget);
    expect(await app.run(() => app.lists.watchParts(show.id).first), isEmpty);
    await app.tapText('Undo');
    expect(
      await app.run(() => app.lists.watchParts(show.id).first),
      hasLength(2),
    );
  });

  group('in Arabic, right to left', () {
    testWidgets('the tab, a title and its stars', (tester) async {
      final app = await ListsTestApp.start(tester, locale: 'ar');
      final film = await makeTitle(app, ListType.films, 'الكثيب');
      await app.settle();
      expect(find.text('الكل'), findsOneWidget);
      await app.tapText('الكثيب');
      await tapStar(app, find.byKey(const ValueKey('item-rating')), 2);
      expect((await item(app, film.id))!.rating, 6);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a desktop window shows the same screens', (tester) async {
    final app = await ListsTestApp.start(tester, size: const Size(1280, 800));
    final show = await makeTitle(app, ListType.anime, 'Frieren');
    await app.run(() => app.lists.addSeason(show.id, 1, episodeCount: 28));
    await app.settle();
    await app.tapText('Frieren');
    expect(find.byKey(const ValueKey('item-rating')), findsOneWidget);
    expect(find.byKey(const ValueKey('episode-1')), findsOneWidget);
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
