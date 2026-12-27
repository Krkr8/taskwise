import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/ui/shared/settings/request_invite_page.dart';
import 'package:taskwise/ui/shared/settings/sign_in_page.dart';

import '../sync/fake_server.dart';
import 'account_test_app.dart';

const _page = RequestInvitePage(server: 'https://my.example');

Future<void> _send(AccountTestApp app) async {
  await app.type('Your name', ' Sam ');
  await app.type('Your email address', 'sam@example.org');
  await app.tap('Send request');
}

void main() {
  accountTest('sends the name and address, then says what comes next', (
    app,
  ) async {
    await app.open(_page);
    await _send(app);
    expect(app.server.inviteRequests, [
      {'name': 'Sam', 'email': 'sam@example.org'},
    ]);
    expect(find.text('Your request is on its way'), findsOneWidget);
    expect(find.textContaining('sam@example.org'), findsOneWidget);
    expect(find.text('Send request'), findsNothing);
    await app.tap('Close');
    expect(find.text('open'), findsOneWidget);
  });

  accountTest('the sign-in page opens it with the address typed there', (
    app,
  ) async {
    await app.open(const SignInPage());
    await app.type('Server address', 'my.example');
    await app.tap('Ask for an invite');
    expect(find.byType(RequestInvitePage), findsOneWidget);
    expect(find.text('my.example'), findsOneWidget);
    await _send(app);
    expect(app.server.inviteRequests, hasLength(1));
    await app.tap('Close');
    expect(find.byType(SignInPage), findsOneWidget);
    expect(app.sync.connected, isFalse);
  });

  accountTest('checks the fields first', (app) async {
    await app.open(const RequestInvitePage());
    await app.tap('Send request');
    expect(find.text('Required'), findsNWidgets(3));
    await app.type('Server address', 'my.example');
    await app.type('Your name', 'Sam');
    for (final email in ['sam', 'sam@example', 'a@b.org, c@d.org']) {
      await app.type('Your email address', email);
      await app.tap('Send request');
      expect(
        find.text("That doesn't look like an email address."),
        findsOneWidget,
        reason: email,
      );
    }
    expect(app.server.requests, isNot(contains('POST /auth/invite-request')));
  });

  for (final (name, takes) in [
    ('without the mail settings', false),
    ('from before invite requests', null),
  ]) {
    accountTest(
      'a server $name: ask for a link instead',
      makeServer: () => FakeSyncServer()..takesInviteRequests = takes,
      (app) async {
        await app.open(_page);
        await _send(app);
        expect(
          find.textContaining("This server doesn't take requests"),
          findsOneWidget,
        );
      },
    );
  }

  for (final (error, text) in [
    ((429, 'rate_limited'), 'too many requests'),
    ((502, 'email_failed'), "couldn't send your request"),
  ]) {
    accountTest(
      '${error.$2}: says so and keeps what was typed',
      makeServer: () => FakeSyncServer()..inviteRequestError = error,
      (app) async {
        await app.open(_page);
        await _send(app);
        expect(find.textContaining(text), findsOneWidget);
        app.server.inviteRequestError = null;
        await app.tap('Send request');
        expect(find.text('Your request is on its way'), findsOneWidget);
      },
    );
  }

  accountTest('offline: says so', (app) async {
    app.server.offline = true;
    await app.open(_page);
    await _send(app);
    expect(find.textContaining("Can't reach the server"), findsOneWidget);
  });

  accountTest('fits a narrow phone with large text, in Arabic', (app) async {
    app.tester.view.physicalSize = const Size(320, 640);
    app.tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(app.tester.platformDispatcher.clearTextScaleFactorTestValue);
    await app.open(_page, locale: const Locale('ar'));
    expect(find.text('اطلب دعوة'), findsOneWidget);
    expect(app.tester.takeException(), isNull);
  });
}
