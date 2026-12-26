import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/repositories/settings_repository.dart';
import 'package:taskwise/data/repositories/task_repository.dart';
import 'package:taskwise/platform/web_launch_params.dart';
import 'package:taskwise/platform/web_shell.dart';
import 'package:taskwise/state/providers.dart';
import 'package:taskwise/sync/sync_controller.dart';
import 'package:taskwise/ui/shared/common/qr_code.dart';
import 'package:taskwise/ui/shared/settings/account_link_page.dart';
import 'package:taskwise/ui/shared/settings/add_device_page.dart';
import 'package:taskwise/ui/shared/settings/devices_page.dart';
import 'package:taskwise/ui/shared/settings/join_account_page.dart';
import 'package:taskwise/ui/shared/settings/sign_in_page.dart';
import 'package:taskwise/ui/shared/web/add_to_home_screen_page.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../sync/fake_server.dart';
import 'account_test_app.dart';
import 'web_shell_test.dart' show FakeWebShell;

const _token = 'tw_device_link_0123456789_0';
const _link = AccountLink.device(
  'https://my.example',
  _token,
  username: 'owner',
);

/// A server where another device, signed in as "owner", made [_link].
FakeSyncServer _linked() =>
    FakeSyncServer(username: 'owner')
      ..deviceLink = {'id': 9, 'token': _token, 'madeBy': 'the-pc'};

/// The next look at the server.
Future<void> _wait(AccountTestApp app) async {
  await app.tester.pump(deviceLinkPollInterval);
  await app.settle();
}

String? _copied;

void _watchClipboard(WidgetTester tester) {
  _copied = null;
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      _copied = (call.arguments as Map)['text'] as String;
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
}

void main() {
  group('the device that is signed in', () {
    accountTest('shows a link, asks, and lets the new one in', signedIn: true, (
      app,
    ) async {
      _watchClipboard(app.tester);
      await app.open(const DevicesPage());
      await app.tap('Add a device');
      expect(find.byType(QrCodeView), findsOneWidget);
      await app.tap('Copy link');
      final link = AccountLink.tryParse(_copied!)!;
      expect(link.kind, AccountLinkKind.device);
      expect(link.server, 'https://my.example');
      expect(link.token, app.server.deviceLink!['token']);
      expect(link.username, app.sync.username);
      expect(
        app.tester.widget<QrCodeView>(find.byType(QrCodeView)).data,
        _copied,
      );

      await _wait(app);
      expect(find.text('Let this device in?'), findsNothing);
      app.server.askWithDeviceLink();
      await _wait(app);
      expect(find.text('Let this device in?'), findsOneWidget);
      expect(find.text('Pixel'), findsOneWidget);
      expect(find.text('0427'), findsOneWidget);
      expect(app.server.devices, isNot(contains('new-one')));

      await app.tap('Let it in');
      expect(find.text('Pixel is signed in.'), findsOneWidget);
      expect(find.textContaining('encryption key'), findsNothing);
      expect(app.server.devices, contains('new-one'));
      await app.tap('Close');
      // Listed at once.
      expect(find.text('Pixel'), findsOneWidget);
      // The link was used: there is nothing to take back.
      expect(app.server.deviceLink!['approved'], isTrue);
    });

    accountTest(
      'No: nobody gets in, and a new link can be made',
      signedIn: true,
      (app) async {
        await app.open(const AddDevicePage());
        app.server.askWithDeviceLink();
        await _wait(app);
        await app.tap('No');
        expect(app.server.deviceLink, isNull);
        expect(app.server.devices, isNot(contains('new-one')));
        expect(find.textContaining('No device got in'), findsOneWidget);
        await app.tap('Make a new link');
        expect(find.byType(QrCodeView), findsOneWidget);
        expect(app.server.deviceLink, isNotNull);
      },
    );

    accountTest('leaving the page takes the link back', signedIn: true, (
      app,
    ) async {
      await app.open(const AddDevicePage());
      app.server.askWithDeviceLink();
      await app.tester.pageBack();
      await app.settle();
      expect(app.server.deviceLink, isNull);
    });

    accountTest('a link that is too old says so', signedIn: true, (app) async {
      await app.open(const AddDevicePage());
      app.server.deviceLink = null;
      await _wait(app);
      expect(find.textContaining("doesn't work any more"), findsOneWidget);
      expect(find.byType(QrCodeView), findsNothing);
    });

    accountTest('offline for a moment: goes on', signedIn: true, (app) async {
      await app.open(const AddDevicePage());
      app.server.offline = true;
      await _wait(app);
      expect(find.byType(QrCodeView), findsOneWidget);
      app.server
        ..offline = false
        ..askWithDeviceLink();
      await _wait(app);
      app.server.offline = true;
      await app.tap('Let it in');
      expect(find.textContaining("Can't reach the server"), findsOneWidget);
      app.server.offline = false;
      await app.tap('Let it in');
      expect(find.text('Pixel is signed in.'), findsOneWidget);
    });

    accountTest('a yes whose answer got lost still counts', signedIn: true, (
      app,
    ) async {
      await app.open(const AddDevicePage());
      app.server
        ..askWithDeviceLink()
        ..approveDeviceLink();
      await _wait(app);
      expect(find.text('Pixel is signed in.'), findsOneWidget);
    });

    accountTest(
      'a server from before this feature',
      signedIn: true,
      makeServer: () => FakeSyncServer()..deviceLinksMissing = true,
      (app) async {
        await app.open(const AddDevicePage());
        expect(find.textContaining('too old for this'), findsOneWidget);
        app.server.deviceLinksMissing = false;
        await app.tap('Try again');
        expect(find.byType(QrCodeView), findsOneWidget);
      },
    );
  });

  group('the new device', () {
    accountTest('asks, waits and is signed in', makeServer: _linked, (
      app,
    ) async {
      await app.open(const JoinAccountPage(link: _link));
      expect(find.textContaining('as owner on my.example'), findsOneWidget);
      expect(find.text('My PC'), findsOneWidget);
      await app.tap('Continue');
      expect(find.text('Look at your other device'), findsOneWidget);
      expect(find.text('0427'), findsOneWidget);
      await _wait(app);
      expect(app.sync.connected, isFalse);

      app.server.approveDeviceLink();
      await _wait(app);
      expect(app.popped, isTrue);
      expect(app.sync.connected, isTrue);
      expect(app.sync.username, 'owner');
      expect(app.sync.phase, SyncPhase.idle);
      expect(app.server.requests, isNot(contains('POST /auth/login')));
    });

    accountTest('its tasks go up, like after a sign-in', makeServer: _linked, (
      app,
    ) async {
      final id = app.container.read(deviceIdProvider);
      final task = await app.tester.runAsync(
        () => TaskRepository(app.db, deviceId: id).createTask(title: 'Mine'),
      );
      await app.open(const JoinAccountPage(link: _link));
      await app.tap('Continue');
      app.server.approveDeviceLink();
      await _wait(app);
      expect(app.server.records, contains(('task', task!.id)));
    });

    accountTest('refused: says so', makeServer: _linked, (app) async {
      await app.open(const JoinAccountPage(link: _link));
      await app.tap('Continue');
      app.server.deviceLink = null;
      await _wait(app);
      expect(find.textContaining("doesn't work any more"), findsOneWidget);
      await app.tap('Close');
      expect(app.popped, isFalse);
      expect(app.sync.connected, isFalse);
    });

    accountTest('Cancel stops asking', makeServer: _linked, (app) async {
      await app.open(const JoinAccountPage(link: _link));
      await app.tap('Continue');
      await app.tap('Cancel');
      expect(app.popped, isFalse);
      expect(app.server.deviceLink, isNull);
      expect(app.sync.connected, isFalse);
    });

    accountTest('offline for a moment: goes on waiting', makeServer: _linked, (
      app,
    ) async {
      await app.open(const JoinAccountPage(link: _link));
      app.server.offline = true;
      await app.tap('Continue');
      expect(find.textContaining("Can't reach the server"), findsOneWidget);
      app.server.offline = false;
      await app.tap('Continue');
      app.server.offline = true;
      await _wait(app);
      expect(find.text('0427'), findsOneWidget);
      app.server
        ..offline = false
        ..approveDeviceLink();
      await _wait(app);
      expect(app.sync.connected, isTrue);
    });

    accountTest('a used link', makeServer: _linked, (app) async {
      app.server.askWithDeviceLink();
      await app.open(const JoinAccountPage(link: _link));
      await app.tap('Continue');
      expect(find.textContaining("doesn't work any more"), findsOneWidget);
    });

    accountTest('someone else’s tasks are on it: asks, and Cancel ends it', (
      app,
    ) async {
      final id = app.container.read(deviceIdProvider);
      await app.tester.runAsync(() async {
        await TaskRepository(app.db, deviceId: id).createTask(title: 'Theirs');
        await SettingsRepository(
          app.db,
          deviceId: id,
        ).setSyncDataOwner('https://my.example|kim');
      });
      await app.open(const JoinAccountPage(link: _link));
      await app.tap('Continue');
      app.server.approveDeviceLink();
      await _wait(app);
      expect(find.textContaining('Someone else signed in'), findsOneWidget);
      // The dialog's, not the page's.
      await app.tester.tap(find.text('Cancel').last);
      await app.settle();
      expect(app.popped, isFalse);
      expect(app.sync.connected, isFalse);
      expect(app.server.records, isEmpty);
      expect(app.server.devices[id]!['deleted'], isTrue);
    }, makeServer: _linked);

    accountTest('signed in already: says as whom', signedIn: true, (app) async {
      await app.open(const JoinAccountPage(link: _link));
      expect(find.textContaining('already signed in as'), findsOneWidget);
      expect(find.text('Continue'), findsNothing);
      await app.tap('Close');
      expect(app.sync.connected, isTrue);
    });

    accountTest('an encrypted account still needs its key', (app) async {
      await app.open(const JoinAccountPage(link: _link));
      await app.tap('Continue');
      app.server.approveDeviceLink();
      await _wait(app);
      expect(app.sync.phase, SyncPhase.locked);
      expect(app.server.records, isEmpty);
    }, makeServer: () => _linked()..keyId = 'f' * 32);

    accountTest('"I have a link" on the sign-in page takes it', (app) async {
      await app.open(const SignInPage());
      await app.tap('I have a link');
      await app.type('Your link', _link.toUrl());
      await app.tap('Continue');
      expect(find.byType(JoinAccountPage), findsOneWidget);
    }, makeServer: _linked);
  });

  group('in the browser', () {
    setUp(() => addTearDown(() => debugLaunchAccountLink = null));
    const gate = AddToHomeScreenGate(
      child: AccountLinkListener(child: Text('the tasks')),
    );

    accountTest(
      'the link opens the page, and can be copied for the app',
      web: true,
      makeServer: _linked,
      overrides: [
        webShellProvider.overrideWithValue(
          FakeWebShell(isIosBrowserTab: false),
        ),
      ],
      (app) async {
        _watchClipboard(app.tester);
        debugLaunchAccountLink = () => _link;
        await app.open(gate);
        await app.tap('Copy the link for the app');
        expect(AccountLink.tryParse(_copied!), _link);
        expect(app.server.deviceLink!['asked'], isNull);
      },
    );

    accountTest(
      'iPhone Safari: copy it for the Home Screen app',
      web: true,
      makeServer: _linked,
      overrides: [
        webShellProvider.overrideWithValue(FakeWebShell(isIosBrowserTab: true)),
      ],
      (app) async {
        _watchClipboard(app.tester);
        debugLaunchAccountLink = () => _link;
        await app.open(gate);
        expect(find.textContaining('within 10 minutes'), findsOneWidget);
        await app.tap('Copy link');
        expect(AccountLink.tryParse(_copied!), _link);
        await app.tap('Continue in the browser anyway');
        expect(find.byType(JoinAccountPage), findsOneWidget);
      },
    );
  });

  accountTest('fits a narrow phone in Arabic', signedIn: true, (app) async {
    app.tester.view.physicalSize = const Size(320, 640);
    app.tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(app.tester.platformDispatcher.clearTextScaleFactorTestValue);
    await app.open(const AddDevicePage(), locale: const Locale('ar'));
    expect(find.byType(QrCodeView), findsOneWidget);
    expect(app.tester.takeException(), isNull);
    app.server.askWithDeviceLink();
    await _wait(app);
    await app.tester.scrollUntilVisible(find.text('اسمح له'), 100);
    expect(app.tester.takeException(), isNull);
  });
}
