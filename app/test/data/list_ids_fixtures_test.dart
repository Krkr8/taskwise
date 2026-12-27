// The ids that every device, and the server for the assistants, derive for
// the hidden lists, seasons, episodes and class marks
// (shared/test/fixtures/lists.json and lessons.json; see the tests of those
// names in shared/test/). They must never change.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/repositories/lesson_repository.dart';
import 'package:taskwise/data/repositories/list_repository.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'test_db.dart';

void main() {
  test('derived ids of lists, seasons and episodes', () async {
    final file = File('../shared/test/fixtures/lists.json');
    final fixtures =
        jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    final db = openTestDatabase();
    addTearDown(db.close);
    final lists = ListRepository(db, deviceId: 'dev', clock: DateTime.now);
    for (final item
        in (fixtures['ids']! as List).cast<Map<String, Object?>>()) {
      final id = item['shelf'] == null
          ? lists.partId(
              item['item']! as String,
              item['season']! as int,
              item['episode'] as int?,
            )
          : lists.shelfId(ListType.parse(item['shelf']));
      expect(id, item['id'], reason: '$item');
    }
  });

  test('derived ids of class marks', () async {
    final file = File('../shared/test/fixtures/lessons.json');
    final fixtures =
        jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    final db = openTestDatabase();
    addTearDown(db.close);
    final lessons = LessonRepository(db, deviceId: 'dev', clock: DateTime.now);
    for (final item
        in (fixtures['ids']! as List).cast<Map<String, Object?>>()) {
      final id = lessons.markId(
        item['subject']! as String,
        LocalDate.parse(item['date']! as String),
        item['slot']! as String,
      );
      expect(id, item['id'], reason: '$item');
    }
  });
}
