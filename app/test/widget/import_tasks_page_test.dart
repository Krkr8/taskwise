import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/state/providers.dart';
import 'package:taskwise/ui/shared/settings/backup_section.dart';
import 'package:taskwise/ui/shared/settings/import_tasks_page.dart';

import 'account_test_app.dart';

PickedFile _file(String name, String text) =>
    (name: name, bytes: utf8.encode(text));

final _todoist = _file('Home.csv', '''
TYPE,CONTENT,DESCRIPTION,PRIORITY,INDENT,DATE
task,Pay rent @bills,,1,1,2026-11-05 17:00
task,Clean,,4,1,every monday
task,Windows,,4,2,
task,Call Sam,,4,1,irgendwann
''');

final _google = _file(
  'Tasks.json',
  jsonEncode({
    'kind': 'tasks#taskLists',
    'items': [
      {
        'title': 'My Tasks',
        'items': [
          {'id': '1', 'title': 'Buy milk', 'status': 'needsAction'},
          {'id': '2', 'title': 'Old one', 'status': 'completed'},
        ],
      },
    ],
  }),
);

void main() {
  Future<void> open(AccountTestApp app, List<PickedFile> files) async {
    // On top of a page, which it goes back to.
    await app.open(
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ImportTasksPage(pickFiles: () async => files),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await app.tap('open');
    await app.tap('Choose files');
  }

  Future<List<String>> titles(AccountTestApp app) async =>
      (await app.tester.runAsync(() async {
        final repo = app.container.read(taskRepositoryProvider);
        return [for (final e in await repo.watchEntries().first) e.task.title]
          ..sort();
      }))!;

  accountTest('Settings → Backup opens it', (app) async {
    await app.open(const Scaffold(body: BackupSection()));
    await app.tap('Import from another app');
    expect(find.byType(ImportTasksPage), findsOneWidget);
    await app.tap('Todoist');
    expect(find.textContaining('Export as CSV'), findsOneWidget);
  });

  accountTest('shows what is in the files, adds it, and Undo takes it back', (
    app,
  ) async {
    await open(app, [_todoist, _google]);
    expect(find.text('4 tasks'), findsOneWidget);
    expect(find.text('Thu, Nov 5, 5:00 PM · Home'), findsOneWidget);
    expect(find.textContaining('1 subtask'), findsOneWidget);
    expect(find.textContaining("1 date or repeat couldn't"), findsOneWidget);
    expect(find.text('Old one'), findsNothing);
    expect(await titles(app), isEmpty);

    await app.tap('Also add 1 finished task');
    expect(find.text('Old one'), findsOneWidget);
    await app.tap('Also add 1 finished task');
    await app.tap('Add 4 tasks');
    expect(find.byType(ImportTasksPage), findsNothing);
    expect(find.text('Added 4 tasks.'), findsOneWidget);
    expect(await titles(app), ['Buy milk', 'Call Sam', 'Clean', 'Pay rent']);

    await app.tap('Undo');
    expect(await titles(app), isEmpty);
  });

  accountTest('the same file again adds nothing', (app) async {
    await open(app, [_todoist]);
    await app.tap('Add 3 tasks');
    await app.tap('open');
    await app.tap('Choose files');
    await app.tap('Add 3 tasks');
    expect(
      find.text('Nothing new to add. 3 were already here.'),
      findsOneWidget,
    );
    expect(find.text('Undo'), findsNothing);
    expect(await titles(app), hasLength(3));
  });

  accountTest('says which file it cannot read', (app) async {
    await open(app, [_file('notes.csv', 'a,b\n1,2')]);
    expect(
      find.text("notes.csv isn't from Todoist, Google Tasks or a calendar."),
      findsOneWidget,
    );
    expect(find.text('Choose files'), findsOneWidget);
  });
}
