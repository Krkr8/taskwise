import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/repositories/place_repository.dart';
import 'package:taskwise/data/repositories/reminder_repository.dart';
import 'package:taskwise/data/repositories/task_repository.dart';
import 'package:taskwise/notifications/web_push_renewer.dart';
import 'package:taskwise/platform/web_shell.dart';
import 'package:taskwise/state/providers.dart';
import 'package:taskwise/ui/shared/location/iphone_shortcut_guide_page.dart';
import 'package:taskwise/ui/shared/location/location_permission.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../sync/fake_server.dart';
import 'account_test_app.dart';
import 'web_shell_test.dart' show FakeWebShell;

class _FakeRenewer extends WebPushRenewer {
  _FakeRenewer(super.ref, this.status);

  final WebPushStatus status;

  @override
  Future<WebPushStatus> check() async => status;
}

void guideTest(
  String description,
  Future<void> Function(AccountTestApp app) body, {
  WebPushStatus status = WebPushStatus.on,
  FakeSyncServer Function()? makeServer,
}) => accountTest(
  description,
  body,
  signedIn: true,
  web: true,
  makeServer: makeServer,
  overrides: [
    webPushRenewerProvider.overrideWith((ref) => _FakeRenewer(ref, status)),
  ],
);

extension on AccountTestApp {
  String get deviceId => container.read(deviceIdProvider);

  Future<Place> addPlace(String name) async => (await tester.runAsync(
    () => PlaceRepository(
      db,
      deviceId: deviceId,
    ).createPlace(name: name, latitude: 33.3, longitude: 44.4),
  ))!;

  Future<void> remindAt(Place place, LocationTrigger trigger) =>
      tester.runAsync(() async {
        final task = await TaskRepository(
          db,
          deviceId: deviceId,
        ).createTask(title: 'Water the plants');
        await ReminderRepository(db, deviceId: deviceId).addLocation(
          task.id,
          placeId: place.id,
          trigger: trigger,
          radiusMeters: 30,
        );
      });
}

const _linkStart = 'https://my.example/api/v1/place/tw_place';

void main() {
  for (final (status, text) in [
    (
      WebPushStatus.needsHomeScreen,
      'Add Taskwise to your Home Screen first, then turn on notifications '
          'there.',
    ),
    (
      WebPushStatus.signedOut,
      'Sign in to your server first, then turn on notifications here.',
    ),
    (
      WebPushStatus.notConfigured,
      "This server isn't set up for reminders yet.",
    ),
    (
      WebPushStatus.denied,
      "Notifications are blocked for this site. Allow them in the browser's "
          'settings.',
    ),
    (WebPushStatus.off, 'Turn on notifications in this browser'),
  ]) {
    guideTest('notifications come first (${status.name})', (app) async {
      await app.addPlace('Home');
      await app.open(const IphoneShortcutGuidePage());
      expect(find.text(text), findsOneWidget);
      expect(
        find.text('The next steps appear once notifications are on.'),
        findsOneWidget,
      );
      expect(find.text('Make my link'), findsNothing);
    }, status: status);
  }

  guideTest('makes a link, copies it, and shows when it ran', (app) async {
    final home = await app.addPlace('Home');
    String? copied;
    app.tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await app.open(const IphoneShortcutGuidePage());
    expect(find.text('Notifications are on in this browser.'), findsOneWidget);
    // A guide is no place to turn them off.
    expect(find.text('Turn off'), findsNothing);
    expect(find.text('Not run yet'), findsNothing);

    await app.tap('Make my link');
    expect(app.server.placeLinks.keys, ['${app.deviceId}|${home.id}|arrive']);
    expect(find.text('${_linkStart}1'), findsOneWidget);
    await app.tap('Copy link');
    expect(copied, '${_linkStart}1');
    expect(find.text('Not run yet'), findsOneWidget);

    app.server.placeLinks['${app.deviceId}|${home.id}|arrive'] = accountTestNow
        .subtract(const Duration(minutes: 5));
    await app.tap('Check again');
    expect(find.text('Last ran 5 min ago'), findsOneWidget);
    expect(find.text('Not run yet'), findsNothing);
    // The link made here can still be copied.
    expect(find.text('${_linkStart}1'), findsOneWidget);
  });

  guideTest('coming back from the Shortcuts app checks again', (app) async {
    final home = await app.addPlace('Home');
    await app.open(const IphoneShortcutGuidePage());
    await app.tap('Make my link');
    app.server.placeLinks['${app.deviceId}|${home.id}|arrive'] = accountTestNow;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      app.tester.binding.handleAppLifecycleStateChanged(state);
    }
    await app.settle();
    expect(find.text('Last ran just now'), findsOneWidget);
  });

  guideTest('a link from before: a new one replaces it', (app) async {
    final home = await app.addPlace('Home');
    app.server.placeLinks['${app.deviceId}|${home.id}|arrive'] = null;
    await app.open(const IphoneShortcutGuidePage());
    expect(find.textContaining("You've made a link"), findsOneWidget);
    await app.tap('Make a new link');
    expect(find.text('${_linkStart}1'), findsOneWidget);
    expect(find.textContaining("You've made a link"), findsNothing);
  });

  guideTest('each place and direction has its own link', (app) async {
    await app.addPlace('Home');
    final work = await app.addPlace('Work');
    await app.open(const IphoneShortcutGuidePage());
    expect(find.textContaining('choose Arrive'), findsOneWidget);
    await app.tap('Make my link');
    await app.tap('Leave');
    expect(find.text('${_linkStart}1'), findsNothing);
    expect(find.textContaining('choose Leave'), findsOneWidget);
    expect(find.textContaining('choose Arrive'), findsNothing);
    await app.tester.tap(find.byType(DropdownButton<String>));
    await app.settle();
    await app.tester.tap(find.text('Work').last);
    await app.settle();
    expect(find.textContaining('where Work is'), findsOneWidget);
    await app.tap('Make my link');
    expect(app.server.placeLinks.keys.last, '${app.deviceId}|${work.id}|leave');
  });

  guideTest('starts with the place of the newest location reminder', (
    app,
  ) async {
    await app.addPlace('Home');
    final work = await app.addPlace('Work');
    await app.remindAt(work, LocationTrigger.leave);
    await app.open(const IphoneShortcutGuidePage());
    expect(find.textContaining('where Work is'), findsOneWidget);
    expect(find.textContaining('choose Leave'), findsOneWidget);
  });

  guideTest('without a saved place it says how to add one', (app) async {
    await app.open(const IphoneShortcutGuidePage());
    expect(find.textContaining('You have no saved places yet'), findsOneWidget);
    expect(find.text('Make my link'), findsNothing);
  });

  guideTest('a server before 1.7.0', (app) async {
    await app.addPlace('Home');
    await app.open(const IphoneShortcutGuidePage());
    expect(
      find.textContaining('Your server needs Taskwise 1.7.0'),
      findsOneWidget,
    );
    expect(find.text('Make my link'), findsNothing);
  }, makeServer: () => FakeSyncServer()..placesMissing = true);

  guideTest('offline: says so, and tries again', (app) async {
    await app.addPlace('Home');
    await app.open(const IphoneShortcutGuidePage());
    app.server.offline = true;
    await app.tap('Make my link');
    expect(find.textContaining("Couldn't reach the server"), findsOneWidget);
    app.server.offline = false;
    await app.tap('Make my link');
    expect(find.text('${_linkStart}1'), findsOneWidget);
  });

  guideTest('in Arabic, on a narrow iPhone', (app) async {
    app.tester.view.physicalSize = const Size(320, 568);
    await app.addPlace('البيت');
    await app.open(const IphoneShortcutGuidePage(), locale: const Locale('ar'));
    expect(app.tester.takeException(), isNull);
    await app.tester.scrollUntilVisible(
      find.text('إن لم يعمل'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(app.tester.takeException(), isNull);
  });

  group('after adding a location reminder', () {
    Future<void> add(AccountTestApp app) => app.tap('add');

    final page = Scaffold(
      body: Consumer(
        builder: (context, ref, _) => TextButton(
          onPressed: () => ensureLocationPermission(context, ref),
          child: const Text('add'),
        ),
      ),
    );

    accountTest(
      'the iPhone offers the guide, once',
      (app) async {
        await app.open(page);
        await add(app);
        expect(find.text('Location reminders on iPhone'), findsOneWidget);
        await app.tap('Not now');
        await add(app);
        expect(find.text('Location reminders on iPhone'), findsNothing);
      },
      signedIn: true,
      web: true,
      overrides: [
        webShellProvider.overrideWithValue(FakeWebShell(isIos: true)),
      ],
    );

    accountTest(
      'the guide opens from there',
      (app) async {
        await app.open(page);
        await add(app);
        await app.tap('Show me how');
        expect(find.byType(IphoneShortcutGuidePage), findsOneWidget);
      },
      signedIn: true,
      web: true,
      overrides: [
        webShellProvider.overrideWithValue(FakeWebShell(isIos: true)),
      ],
    );

    accountTest(
      'other browsers never offer it',
      (app) async {
        await app.open(page);
        await add(app);
        expect(find.text('Location reminders on iPhone'), findsNothing);
      },
      signedIn: true,
      web: true,
      overrides: [webShellProvider.overrideWithValue(FakeWebShell())],
    );
  });
}
