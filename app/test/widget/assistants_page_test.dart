import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/ui/shared/settings/assistants_page.dart';
import 'package:taskwise/ui/shared/settings/sync_section.dart';

import '../sync/fake_server.dart';
import 'account_test_app.dart';

Map<String, Object?> _assistant(
  String id, {
  String app = 'claude',
  bool canWrite = true,
  bool? canReadLists,
  bool? canReadSemesters,
  String? lastUsedAt,
}) => {
  'id': id,
  'app': app,
  'canWrite': canWrite,
  'canReadLists': ?canReadLists,
  'canReadSemesters': ?canReadSemesters,
  'createdAt': '2026-10-01T10:00:00.000Z',
  'lastUsedAt': lastUsedAt,
};

void main() {
  FakeSyncServer none() => FakeSyncServer()..assistants = [];
  FakeSyncServer two() => FakeSyncServer()
    ..assistants = [
      _assistant('g1', lastUsedAt: '2026-11-02T07:00:00.000Z'),
      _assistant('g2', app: 'localAi', canWrite: false),
    ];

  accountTest(
    'Settings → Sync shows it where Claude can be connected',
    signedIn: true,
    makeServer: none,
    (app) async {
      await app.open(const Scaffold(body: SyncSection()));
      await app.tap('Connected assistants');
      expect(find.byType(AssistantsPage), findsOneWidget);
      expect(find.text('Nothing is connected.'), findsOneWidget);
    },
  );

  accountTest('and nowhere else', signedIn: true, (app) async {
    await app.open(const Scaffold(body: SyncSection()));
    expect(find.text('Change password'), findsOneWidget);
    expect(find.text('Connected assistants'), findsNothing);
  });

  accountTest(
    'says what each may do and when it was last used',
    signedIn: true,
    makeServer: two,
    (app) async {
      await app.open(const AssistantsPage());
      expect(find.text('Claude'), findsOneWidget);
      expect(
        find.text('Read and change · Last used 2 hours ago'),
        findsOneWidget,
      );
      expect(find.text('Local AI'), findsOneWidget);
      expect(find.text('Read only · Not used yet'), findsOneWidget);
      // This server doesn't know about the lists.
      expect(find.textContaining('tick the box'), findsNothing);
    },
  );

  accountTest(
    'says which may use the lists and semesters, and how the others can',
    signedIn: true,
    makeServer: () => FakeSyncServer()
      ..assistants = [
        _assistant('g1', canReadLists: true, canReadSemesters: true),
        // From between the two halves of M33.
        _assistant('g2', canReadLists: true, canReadSemesters: false),
        _assistant('g3', canReadLists: false, canReadSemesters: true),
        _assistant(
          'g4',
          app: 'localAi',
          canWrite: false,
          canReadLists: false,
          canReadSemesters: false,
        ),
      ],
    (app) async {
      await app.open(const AssistantsPage());
      for (final text in [
        'Tasks, lists and semesters · Read and change · Not used yet',
        'Tasks and lists · Read and change · Not used yet',
        'Tasks and semesters · Read and change · Not used yet',
        'Only tasks · Read only · Not used yet',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      expect(find.textContaining('tick the box'), findsOneWidget);
    },
  );

  accountTest(
    'has nothing to add when all of them may use everything',
    signedIn: true,
    makeServer: () => FakeSyncServer()
      ..assistants = [
        _assistant('g1', canReadLists: true, canReadSemesters: true),
      ],
    (app) async {
      await app.open(const AssistantsPage());
      expect(find.textContaining('tick the box'), findsNothing);
    },
  );

  accountTest('disconnects one after asking', signedIn: true, makeServer: two, (
    app,
  ) async {
    await app.open(const AssistantsPage());
    Future<void> disconnect(String answer) async {
      await app.tester.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Local AI'),
          matching: find.text('Disconnect'),
        ),
      );
      await app.settle();
      await app.tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(answer),
        ),
      );
      await app.settle();
    }

    await disconnect('Cancel');
    expect(app.server.assistants, hasLength(2));
    await disconnect('Disconnect');
    expect(app.server.assistants!.single['id'], 'g1');
    expect(find.text('Local AI'), findsNothing);
    expect(find.text('Claude'), findsOneWidget);
  });

  accountTest(
    'the address to connect Claude can be copied',
    signedIn: true,
    makeServer: none,
    (app) async {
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
      await app.open(const AssistantsPage());
      await app.tester.tap(find.byTooltip('Copy address'));
      await app.settle();
      expect(copied, 'https://my.example/mcp');
      expect(find.text('Address copied'), findsOneWidget);
    },
  );

  accountTest('a server that has stopped offering it says so', signedIn: true, (
    app,
  ) async {
    await app.open(const AssistantsPage());
    expect(find.text('Try again'), findsOneWidget);
    app.server.assistants = [_assistant('g1')];
    await app.tap('Try again');
    expect(find.text('Claude'), findsOneWidget);
  });

  accountTest('works in Arabic', signedIn: true, makeServer: two, (app) async {
    await app.open(const AssistantsPage(), locale: const Locale('ar'));
    expect(find.text('المساعدات المتصلة'), findsOneWidget);
    expect(find.text('فصل'), findsNWidgets(2));
    expect(app.tester.takeException(), isNull);
  });
}
