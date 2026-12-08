import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/platform/web_launch_params.dart';
import 'package:taskwise/platform/web_shell.dart';
import 'package:taskwise/sync/sync_controller.dart';
import 'package:taskwise/ui/shared/settings/account_link_page.dart';
import 'package:taskwise/ui/shared/settings/change_password_page.dart';
import 'package:taskwise/ui/shared/settings/sign_in_page.dart';
import 'package:taskwise/ui/shared/settings/sync_section.dart';
import 'package:taskwise/ui/shared/web/add_to_home_screen_page.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../sync/fake_server.dart';
import 'account_test_app.dart';
import 'web_shell_test.dart' show FakeWebShell;

const _token = 'tw_0123456789_0123456789_0123456789';
const _invite = AccountLink.invite('https://my.example', _token);
const _reset = AccountLink.reset('https://my.example', _token);
const _password = 'a good long password';

/// What was copied, when the test's clipboard is on.
String? _copied;

void _watchClipboard(WidgetTester tester) {
  _copied = null;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        _copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
}

void main() {
  FakeSyncServer invited() => FakeSyncServer()..links[_token] = 'invite';
  FakeSyncServer resetting() =>
      FakeSyncServer(username: 'sam')..links[_token] = 'reset';

  group('an invite', () {
    accountTest('makes an account and signs in', makeServer: invited, (
      app,
    ) async {
      await app.open(const AccountLinkPage(link: _invite));
      expect(find.text('Welcome to Taskwise'), findsOneWidget);
      expect(find.textContaining('my.example'), findsOneWidget);
      // The device's name is filled in.
      expect(find.text('My PC'), findsOneWidget);
      await app.type('Username', 'Sam');
      await app.type('Password', _password);
      await app.tap('Create my account');

      expect(app.popped, isTrue);
      expect(app.sync.connected, isTrue);
      expect(app.sync.username, 'Sam');
      expect(app.server.password, _password);
    });

    accountTest('checks the fields first', makeServer: invited, (app) async {
      await app.open(const AccountLinkPage(link: _invite));
      await app.type('Password', 'short');
      await app.tap('Create my account');
      expect(find.text('Required'), findsOneWidget);
      expect(find.text('At least 10 characters'), findsOneWidget);
      expect(app.server.requests, isNot(contains('POST /auth/invite')));
    });

    accountTest(
      'a taken name can be changed',
      makeServer: () => invited()..takenNames.add('Sam'),
      (app) async {
        await app.open(const AccountLinkPage(link: _invite));
        await app.type('Username', 'Sam');
        await app.type('Password', _password);
        await app.tap('Create my account');
        expect(find.textContaining('username is taken'), findsOneWidget);
        await app.type('Username', 'Sam2');
        await app.tap('Create my account');
        expect(app.sync.username, 'Sam2');
      },
    );

    accountTest('an old or used one says so', (app) async {
      await app.open(const AccountLinkPage(link: _invite));
      expect(find.textContaining("doesn't work any more"), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      await app.tap('Close');
      expect(app.popped, isFalse);
    });

    accountTest(
      'offline: try again',
      makeServer: () => invited()..offline = true,
      (app) async {
        await app.open(const AccountLinkPage(link: _invite));
        expect(find.textContaining("Can't reach the server"), findsOneWidget);
        app.server.offline = false;
        await app.tap('Try again');
        expect(find.text('Create my account'), findsOneWidget);
      },
    );

    accountTest(
      'the account was made but signing in failed: only that is retried',
      makeServer: invited,
      (app) async {
        await app.open(const AccountLinkPage(link: _invite));
        await app.type('Username', 'Sam');
        await app.type('Password', _password);
        app.server.failNextLogin = true;
        await app.tap('Create my account');
        expect(find.textContaining('Your account is ready'), findsOneWidget);
        await app.tap('Sign in');
        expect(app.sync.username, 'Sam');
        expect(
          app.server.requests.where((r) => r == 'POST /auth/invite'),
          hasLength(1),
        );
      },
    );

    accountTest(
      'already signed in: says as whom, and signs out',
      makeServer: invited,
      signedIn: true,
      (app) async {
        await app.open(const AccountLinkPage(link: _invite));
        expect(find.textContaining('signed in as owner'), findsOneWidget);
        expect(find.text('Create my account'), findsNothing);
        await app.tap('Sign out');
        expect(find.text('Create my account'), findsOneWidget);
      },
    );

    accountTest('can be copied for the app', makeServer: invited, web: true, (
      app,
    ) async {
      _watchClipboard(app.tester);
      await app.open(const AccountLinkPage(link: _invite));
      await app.tap('Copy the invite for the app');
      expect(AccountLink.tryParse(_copied!), _invite);
    });
  });

  group('a reset link', () {
    accountTest('sets the password, then leads to sign-in', (app) async {
      await app.open(const AccountLinkPage(link: _reset));
      expect(find.textContaining('for sam on my.example'), findsOneWidget);
      await app.type('New password', _password);
      await app.tap('Set password');
      expect(find.textContaining('password is changed'), findsOneWidget);
      expect(app.server.password, _password);

      await app.tap('Sign in');
      expect(find.byType(SignInPage), findsOneWidget);
      expect(find.text('https://my.example'), findsOneWidget);
      expect(find.text('sam'), findsOneWidget);
    }, makeServer: resetting);

    accountTest(
      'can sign out the devices',
      makeServer: resetting,
      signedIn: true,
      (app) async {
        await app.open(const AccountLinkPage(link: _reset));
        await app.type('New password', _password);
        await app.tap('Sign out all my devices');
        await app.tap('Set password');
        expect(app.server.devices.values.single['deleted'], isTrue);
      },
    );
  });

  group('the sign-in page', () {
    accountTest('"I have a link" opens a pasted link', makeServer: invited, (
      app,
    ) async {
      await app.open(const SignInPage());
      await app.tap('I have a link');
      await app.type('Invite or password link', 'nonsense');
      await app.tap('Continue');
      expect(find.textContaining("isn't an invite"), findsOneWidget);

      await app.type('Invite or password link', 'Join! ${_invite.toUrl()}');
      await app.tap('Continue');
      await app.type('Username', 'Sam');
      await app.type('Password', _password);
      await app.tap('Create my account');
      // Both pages are gone.
      expect(app.popped, isTrue);
      expect(find.text('open'), findsOneWidget);
    });

    accountTest('"Forgot your password?" sets the owner a new one', (
      app,
    ) async {
      await app.open(const SignInPage());
      await app.type('Server address', 'my.example');
      await app.tap('Forgot your password?');
      expect(find.textContaining('person who invited you'), findsOneWidget);
      await app.tap("It's my server");
      expect(find.widgetWithText(TextField, 'Username'), findsNothing);
      await app.type('Setup secret', 'wrong');
      await app.type('New password', _password);
      await app.tap('Set password and sign in');
      expect(find.text('Wrong setup secret.'), findsOneWidget);

      await app.type('Setup secret', app.server.setupSecret);
      await app.tap('Set password and sign in');
      expect(app.popped, isTrue);
      expect(app.sync.username, 'owner');
    });
  });

  group('changing the password', () {
    accountTest('with the current one', signedIn: true, (app) async {
      await app.open(const ChangePasswordPage());
      await app.type('Current password', 'not it');
      await app.type('New password', _password);
      final button = find.widgetWithText(FilledButton, 'Change password');
      await app.tester.tap(button);
      await app.settle();
      expect(find.text("That isn't your current password."), findsOneWidget);
      expect(app.sync.phase, isNot(SyncPhase.signedOut));

      await app.type('Current password', app.server.password);
      await app.tester.tap(button);
      await app.settle();
      expect(app.server.password, _password);
      expect(find.byType(ChangePasswordPage), findsNothing);
    });

    accountTest('is in Settings → Sync', signedIn: true, (app) async {
      await app.open(const Scaffold(body: SyncSection()));
      expect(find.text('Change password'), findsOneWidget);
    });

    accountTest(
      'not with a server from before accounts',
      signedIn: true,
      makeServer: () => FakeSyncServer()..beforeAccounts = true,
      (app) async {
        await app.open(const Scaffold(body: SyncSection()));
        expect(find.text('Devices'), findsOneWidget);
        expect(find.text('Change password'), findsNothing);
      },
    );
  });

  group('a link the web app was opened with', () {
    setUp(() => addTearDown(() => debugLaunchAccountLink = null));
    const shell = Text('the tasks');
    const gate = AddToHomeScreenGate(child: AccountLinkListener(child: shell));
    List<Object> browser(bool ios) => [
      webShellProvider.overrideWithValue(FakeWebShell(isIosBrowserTab: ios)),
    ];

    accountTest(
      'opens, once',
      web: true,
      makeServer: invited,
      overrides: browser(false),
      (app) async {
        debugLaunchAccountLink = () => _invite;
        await app.open(gate);
        expect(find.text('Create my account'), findsOneWidget);
        await app.tester.pageBack();
        await app.settle();
        expect(find.text('the tasks'), findsOneWidget);
        app.tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await app.settle();
        await app.open(gate);
        expect(find.text('Create my account'), findsNothing);
      },
    );

    accountTest(
      'an invite in iPhone Safari: copy it, for the Home Screen app',
      web: true,
      makeServer: invited,
      overrides: browser(true),
      (app) async {
        debugLaunchAccountLink = () => _invite;
        _watchClipboard(app.tester);
        await app.open(gate);
        expect(find.byType(AccountLinkPage), findsNothing);
        expect(find.textContaining('paste your invite'), findsOneWidget);
        await app.tap('Copy my invite');
        expect(AccountLink.tryParse(_copied!), _invite);

        await app.tap('Continue in the browser anyway');
        expect(find.text('Create my account'), findsOneWidget);
      },
    );

    accountTest(
      'a reset in iPhone Safari works right there',
      web: true,
      makeServer: resetting,
      overrides: browser(true),
      (app) async {
        debugLaunchAccountLink = () => _reset;
        await app.open(gate);
        expect(find.text('Set password'), findsOneWidget);
      },
    );

    accountTest(
      'no link: the iPhone guide has no invite step',
      web: true,
      overrides: browser(true),
      (app) async {
        debugLaunchAccountLink = () => null;
        await app.open(gate);
        expect(find.text('Copy my invite'), findsNothing);
        expect(find.textContaining('sign in there'), findsOneWidget);
      },
    );
  });
}
