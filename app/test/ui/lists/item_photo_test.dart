import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:taskwise/photos/photo_providers.dart';
import 'package:taskwise/photos/photo_service.dart';
import 'package:taskwise/sync/sync_api.dart';
import 'package:taskwise/ui/shared/lists/item_photo.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'lists_test_app.dart';

final _poster = img.encodePng(
  img.Image(width: 120, height: 180)..clear(img.ColorRgb8(200, 30, 60)),
);

const PhotoQuota _space = (
  quotaBytes: 250 * 1024 * 1024,
  usedBytes: 12 * 1024 * 1024,
  maxBytes: 1024 * 1024,
);

void main() {
  /// The Lists tab with a film list holding "Dune"; photos on unless [quota]
  /// is null; the picker gives [picked].
  Future<(ListsTestApp, ListItem)> start(
    WidgetTester tester, {
    PhotoQuota? quota = _space,
    Uint8List? Function()? picked,
    String locale = 'en',
    List<Override> more = const [],
  }) async {
    late ListsTestApp app;
    app = await ListsTestApp.start(
      tester,
      locale: locale,
      overrides: [
        photoQuotaProvider.overrideWith((ref) async => quota),
        photoServiceProvider.overrideWith(
          (ref) => PhotoService(
            lists: app.lists,
            context: () => null,
            autoRun: false,
          ),
        ),
        photoPickerProvider.overrideWithValue(
          () async => (picked ?? () => _poster)(),
        ),
        ...more,
      ],
    );
    // One database call per run: a closure that awaits inside a run
    // continues on the test's fake clock and never finishes.
    final list = await app.run(
      () => app.lists.createList('Films', ListType.films, 1),
    );
    final item = await app.run(() => app.lists.addItem(list.id, 'Dune'));
    await app.settle();
    await app.tapText('Films');
    await app.tapText('Dune');
    return (app, item);
  }

  testWidgets('a server without photos shows no photo button', (tester) async {
    await start(tester, quota: null);
    expect(find.text('Add a photo'), findsNothing);
  });

  testWidgets('add a photo: it shows on the page and in the list', (
    tester,
  ) async {
    final (app, item) = await start(tester);
    expect(find.text('12 MB of 250 MB used'), findsOneWidget);
    await app.tapText('Add a photo');
    await app.waitFor(find.byKey(const ValueKey('item-photo-big')));
    final stored = await app.run(() => app.lists.getItem(item.id));
    expect(stored!.photoId, isNotNull);
    await app.waitFor(find.byType(Image));
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Change photo'), findsOneWidget);
    expect(find.text('Remove photo'), findsOneWidget);

    await app.tester.pageBack();
    await app.settle();
    await app.waitFor(find.byKey(ValueKey('item-photo-${stored.photoId}')));
    expect(
      find.byKey(ValueKey('item-photo-${stored.photoId}')),
      findsOneWidget,
    );
  });

  testWidgets('a row without a photo lines up with the rows that have one', (
    tester,
  ) async {
    final (app, item) = await start(tester);
    await app.run(() => app.lists.addItem(item.listId, 'Arrival'));
    await app.tapText('Add a photo');
    await app.waitFor(find.byKey(const ValueKey('item-photo-big')));
    await app.tester.pageBack();
    await app.settle();
    final dune = app.tester.getTopLeft(find.text('Dune')).dx;
    final arrival = app.tester.getTopLeft(find.text('Arrival')).dx;
    expect(arrival, dune);
  });

  testWidgets('a first small photo doesn\'t read as 0 MB', (tester) async {
    await start(
      tester,
      quota: (quotaBytes: 250 * 1024 * 1024, usedBytes: 18802, maxBytes: 1),
    );
    expect(find.text('0.1 MB of 250 MB used'), findsOneWidget);
  });

  testWidgets('remove the photo', (tester) async {
    final (app, item) = await start(tester);
    await app.tapText('Add a photo');
    await app.waitFor(find.text('Remove photo'));
    await app.tapText('Remove photo');
    expect((await app.run(() => app.lists.getItem(item.id)))!.photoId, isNull);
    expect(find.text('Add a photo'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('a file that isn\'t a picture says so', (tester) async {
    final (app, item) = await start(
      tester,
      picked: () => Uint8List.fromList(List.filled(64, 3)),
    );
    await app.tapText('Add a photo');
    await app.waitFor(find.textContaining('isn\'t a picture'));
    expect(find.textContaining('isn\'t a picture'), findsOneWidget);
    expect((await app.run(() => app.lists.getItem(item.id)))!.photoId, isNull);
  });

  testWidgets('a refused photo says why', (tester) async {
    final (app, _) = await start(tester);
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)))
        .read(photoProblemProvider.notifier)
        .report(PhotoProblem.full);
    await app.settle();
    expect(find.textContaining('photo space is full'), findsOneWidget);
  });

  testWidgets('a photo this device can\'t open shows a lock', (tester) async {
    final (app, item) = await start(
      tester,
      more: [
        photoViewProvider.overrideWith((ref, id) async => const PhotoLocked()),
      ],
    );
    await app.run(() => app.lists.setPhoto(item.id, 'sealed'));
    await app.settle();
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    expect(find.textContaining('This photo is locked'), findsOneWidget);
  });

  testWidgets('a photo that isn\'t here yet shows a placeholder', (
    tester,
  ) async {
    final (app, item) = await start(tester);
    await app.run(() => app.lists.setPhoto(item.id, 'elsewhere'));
    await app.settle();
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);
    expect(find.text('The photo isn\'t here yet.'), findsOneWidget);
  });

  testWidgets('in Arabic', (tester) async {
    await start(tester, locale: 'ar');
    expect(find.text('أضف صورة'), findsOneWidget);
  });
}
