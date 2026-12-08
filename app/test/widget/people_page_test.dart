import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/ui/shared/settings/people_page.dart';
import 'package:taskwise/ui/shared/settings/sync_section.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../sync/fake_server.dart';
import 'account_test_app.dart';

Map<String, Object?> _person(
  int id,
  String name, {
  int devices = 1,
  String? pausedAt,
  String? deleteAt,
}) => {
  'id': id,
  'username': name,
  'owner': false,
  'createdAt': '2026-10-01T10:00:00.000Z',
  'lastSeenAt': '2026-11-02T07:00:00.000Z',
  'devices': devices,
  'pausedAt': pausedAt,
  'deleteAt': deleteAt,
};

void main() {
  FakeSyncServer withSam() => FakeSyncServer()..people.add(_person(2, 'Sam'));

  Future<void> choose(AccountTestApp app, String choice) async {
    await app.tester.tap(find.byTooltip('Show menu'));
    await app.settle();
    await app.tap(choice);
  }

  Future<void> enterPassword(AccountTestApp app, String password) async {
    await app.type('Your password', password);
    await app.tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(FilledButton),
      ),
    );
    await app.settle();
  }

  group('Settings → Sync shows People', () {
    accountTest('to the owner', signedIn: true, (app) async {
      await app.open(const Scaffold(body: SyncSection()));
      await app.tap('People');
      expect(find.byType(PeoplePage), findsOneWidget);
    });

    accountTest(
      'and to nobody else',
      signedIn: true,
      makeServer: () => FakeSyncServer()..owner = false,
      (app) async {
        await app.open(const Scaffold(body: SyncSection()));
        expect(find.text('Change password'), findsOneWidget);
        expect(find.text('People'), findsNothing);
      },
    );

    accountTest(
      'not with a server from before accounts',
      signedIn: true,
      makeServer: () => FakeSyncServer()..beforeAccounts = true,
      (app) async {
        await app.open(const Scaffold(body: SyncSection()));
        expect(find.text('People'), findsNothing);
      },
    );
  });

  accountTest(
    'lists everyone and the open invites',
    signedIn: true,
    makeServer: () => FakeSyncServer()
      ..people.addAll([
        _person(2, 'Sam', devices: 2),
        _person(3, 'Alex', pausedAt: '2026-11-01T10:00:00.000Z'),
        _person(4, 'Kim', devices: 0, deleteAt: '2026-12-01T10:00:00.000Z'),
      ])
      ..invites.add({
        'id': 9,
        'label': 'Robin',
        'expiresAt': '2026-11-07T10:00:00.000Z',
      }),
    (app) async {
      await app.open(const PeoplePage());
      expect(find.text('owner'), findsOneWidget);
      expect(find.textContaining('You'), findsWidgets);
      expect(find.text('Sam'), findsOneWidget);
      expect(find.textContaining('2 devices'), findsOneWidget);
      expect(find.textContaining('2 hours ago'), findsWidgets);
      expect(find.textContaining('Paused'), findsOneWidget);
      expect(find.textContaining('Dec 1'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
      expect(find.textContaining('Robin'), findsOneWidget);
      expect(find.textContaining('Nov 7'), findsOneWidget);
      // A menu for Sam and Alex; none for the owner, the removed or invites.
      expect(find.byTooltip('Show menu'), findsNWidgets(2));
    },
  );

  accountTest('an invite is a link to copy', signedIn: true, (app) async {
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
    await app.open(const PeoplePage());
    await app.tap('Invite someone');
    await app.type('Who is it for?', 'Robin');
    await app.tap('Make a link');
    await app.tap('Copy link');
    final link = AccountLink.tryParse(copied!)!;
    expect(link.isInvite, isTrue);
    expect(link.server, 'https://my.example');
    expect(app.server.links, contains(link.token));
    await app.tap('Close');
    expect(find.textContaining('Robin'), findsOneWidget);

    await app.tap('Cancel invite');
    await app.tap('Cancel the invite');
    expect(app.server.invites, isEmpty);
    expect(find.textContaining('Robin'), findsNothing);
  });

  accountTest('a label isn’t needed', signedIn: true, (app) async {
    await app.open(const PeoplePage());
    await app.tap('Invite someone');
    await app.tap('Make a link');
    expect(find.text('Copy link'), findsOneWidget);
    expect(app.server.invites.single['label'], '');
  });

  accountTest(
    'a reset link, with the owner’s password',
    signedIn: true,
    makeServer: withSam,
    (app) async {
      await app.open(const PeoplePage());
      await choose(app, 'Password reset link');
      await enterPassword(app, 'wrong');
      expect(find.text('Wrong password.'), findsOneWidget);
      expect(find.text('Copy link'), findsNothing);

      await choose(app, 'Password reset link');
      await enterPassword(app, app.server.password);
      expect(find.text('Copy link'), findsOneWidget);
      expect(app.server.links.values, ['reset']);
    },
  );

  accountTest('pause and resume', signedIn: true, makeServer: withSam, (
    app,
  ) async {
    await app.open(const PeoplePage());
    await choose(app, 'Pause');
    await app.tap('Pause Sam');
    expect(find.textContaining('Paused'), findsOneWidget);
    await choose(app, 'Resume');
    expect(find.textContaining('Paused'), findsNothing);
    expect(app.server.people.single['pausedAt'], isNull);
  });

  accountTest('remove and undo', signedIn: true, makeServer: withSam, (
    app,
  ) async {
    await app.open(const PeoplePage());
    await choose(app, 'Remove');
    expect(find.textContaining('30 days'), findsOneWidget);
    await enterPassword(app, app.server.password);
    expect(find.textContaining('Dec 2'), findsOneWidget);
    await app.tap('Undo');
    expect(find.textContaining('Dec 2'), findsNothing);
    expect(app.server.people.single['deleteAt'], isNull);
  });

  accountTest('offline', signedIn: true, makeServer: withSam, (app) async {
    app.server.offline = true;
    await app.open(const PeoplePage());
    expect(find.textContaining("Couldn't reach the server"), findsOneWidget);
    app.server.offline = false;
    await app.tap('Try again');
    expect(find.text('Sam'), findsOneWidget);

    app.server.offline = true;
    await choose(app, 'Pause');
    await app.tap('Pause Sam');
    expect(find.textContaining("Couldn't reach the server"), findsOneWidget);
    expect(find.text('Sam'), findsOneWidget);
  });

  accountTest(
    'fits a phone in Arabic',
    signedIn: true,
    makeServer: () => withSam()
      ..people.add(
        _person(4, 'Kim', devices: 0, deleteAt: '2026-12-01T10:00:00.000Z'),
      ),
    (app) async {
      app.tester.view.physicalSize = const Size(360, 700);
      await app.open(const PeoplePage(), locale: const Locale('ar'));
      expect(find.text('Sam'), findsOneWidget);
      expect(app.tester.takeException(), isNull);
    },
  );
}
