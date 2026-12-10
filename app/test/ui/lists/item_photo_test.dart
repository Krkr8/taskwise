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
  /// The Lists tab with the film "Dune", its page open; photos on unless
  /// [quota] is null; [photo] gives it a photo first (added before 2.0.0).
  Future<(ListsTestApp, ListItem)> start(
    WidgetTester tester, {
    PhotoQuota? quota = _space,
    bool photo = false,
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
        photoPickerProvider.overrideWithValue(() async => _poster),
        ...more,
      ],
    );
    // One database call per run: a closure that awaits inside a run
    // continues on the test's fake clock and never finishes.
    final item = await app.run(
      () => app.lists.addTitle(ListType.films, 'Dune'),
    );
    if (photo) await addPhoto(tester, app, item.id);
    await app.settle();
    await app.tapText('Dune');
    return (app, item);
  }

  testWidgets('there is no way to add a photo any more', (tester) async {
    await start(tester);
    expect(find.text('Add a photo'), findsNothing);
    expect(find.text('Change photo'), findsNothing);
    expect(find.byKey(const ValueKey('item-photo-big')), findsNothing);
  });

  testWidgets('a photo added before shows, and can be removed', (tester) async {
    final (app, item) = await start(tester, photo: true);
    await app.waitFor(find.byType(Image));
    expect(find.byKey(const ValueKey('item-photo-big')), findsOneWidget);
    expect(find.text('Change photo'), findsNothing);
    await app.tapText('Remove photo');
    expect((await app.run(() => app.lists.getItem(item.id)))!.photoId, isNull);
    expect(find.byKey(const ValueKey('item-photo-big')), findsNothing);
  });

  testWidgets('in a Watch later list, a row without a photo lines up', (
    tester,
  ) async {
    final app = await ListsTestApp.start(
      tester,
      overrides: [photoQuotaProvider.overrideWith((ref) async => _space)],
    );
    final list = await app.run(
      () => app.lists.createList('Later', ListType.watchLater, 1),
    );
    final dune = await app.run(() => app.lists.addItem(list.id, 'Dune'));
    await app.run(() => app.lists.addItem(list.id, 'Arrival'));
    await app.run(() => app.lists.setPhoto(dune.id, 'elsewhere'));
    await app.settle();
    await app.tapText('Later');
    final duneX = app.tester.getTopLeft(find.text('Dune')).dx;
    final arrivalX = app.tester.getTopLeft(find.text('Arrival')).dx;
    expect(arrivalX, duneX);
  });

  testWidgets('a refused photo says why', (tester) async {
    final (app, _) = await start(tester, photo: true);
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
    final (app, item) = await start(tester, locale: 'ar');
    await app.run(() => app.lists.setPhoto(item.id, 'elsewhere'));
    await app.settle();
    expect(find.text('احذف الصورة'), findsOneWidget);
  });
}

/// Adds a photo the way 1.11 did (the service still can).
Future<void> addPhoto(
  WidgetTester tester,
  ListsTestApp app,
  String itemId,
) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(MaterialApp)),
  );
  await app.run(
    () => container.read(photoServiceProvider).addPhoto(itemId, _poster),
  );
}
