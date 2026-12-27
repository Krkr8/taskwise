// Checks shared/test/fixtures/lists.json against the rules here. The server
// has its own copy of them for the assistants (server/src/mcp/lists.ts and
// server/src/push/refresh.ts) and checks itself against the same file, so
// the two can't drift apart. Times are what clocks show, in any time zone.
//
// After changing a rule on purpose, write the file again with
//   UPDATE_FIXTURES=1 dart test test/lists_fixtures_test.dart
// The ids in it are the app's: app/test/data/list_ids_fixtures_test.dart.
import 'dart:convert';
import 'dart:io';

import 'package:taskwise_shared/taskwise_shared.dart';
import 'package:test/test.dart';

typedef _Json = Map<String, Object?>;

final _t = DateTime.utc(2026, 10, 1);

void main() {
  final file = File('test/fixtures/lists.json');
  final fixtures = jsonDecode(file.readAsStringSync()) as _Json;
  final update = Platform.environment.containsKey('UPDATE_FIXTURES');
  Iterable<_Json> all(String name) =>
      (fixtures[name]! as List<Object?>).cast<_Json>();

  void check(_Json item, String field, Object? actual) {
    if (update) item[field] = actual;
    expect(actual, item[field], reason: field);
  }

  ListItem itemOf(_Json json, {ContinuingSchedule? schedule}) => ListItem(
    id: 'frieren',
    listId: 'l',
    title: 'Frieren',
    season: json['season'] as int?,
    episode: json['episode'] as int?,
    schedule: schedule,
    createdAt: _t,
    updatedAt: _t,
  );

  test('spelling', () {
    for (final item in all('fold')) {
      check(item, 'folded', foldText(item['text']! as String));
    }
  });

  for (final item in all('progress')) {
    test('progress: ${item['name']}', () {
      final parts = [
        for (final part in (item['parts']! as List<Object?>).cast<_Json>())
          ListPart(
            id: '$part',
            itemId: 'frieren',
            kind: part['episode'] == null ? PartKind.season : PartKind.episode,
            season: part['season']! as int,
            episode: part['episode'] as int?,
            rating: part['rating'] as int?,
            episodeCount: part['episodes'] as int?,
            updatedAt: _t,
          ),
      ];
      final progress = progressAllWatched(itemOf(item), parts);
      check(
        item,
        'all',
        progress == null ? null : [progress.season, progress.episode],
      );
      check(item, 'average', averageEpisodeRating(parts));
      check(item, 'averageOfFirst', averageEpisodeRating(parts, season: 1));
      check(item, 'watched', [
        for (final (season, episode) in [(1, 1), (1, 5), (2, 11), (4, 1)])
          episodeWatched(itemOf(item), season, episode),
      ]);
    });
  }

  for (final item in all('plans')) {
    test('new episodes: ${item['name']}', () {
      final now = DateTime.parse(item['now']! as String);
      final sources = listReminderSources(
        [
          itemOf(
            const {},
            schedule: ContinuingSchedule(
              rule: item['rule']! as String,
              minutes: item['minutes']! as int,
              remind: item['remind']! as bool,
            ),
          ),
        ],
        today: LocalDate.fromDateTime(now),
        title: (item) => item.title,
      );
      final plan = buildPushPlan(
        tasks: sources.tasks,
        reminders: sources.reminders,
        notifiesDevice: (_) => true,
        now: now,
        body: (p) => p.occurrence.toIso(),
      );
      check(item, 'plan', [
        for (final p in plan)
          {
            'key': p.key,
            'taskId': p.taskId,
            'fireAt': p.fireAt.toLocal().toIso8601String().substring(0, 16),
            'occurrence': p.body,
          },
      ]);
    });
  }

  if (update) {
    tearDownAll(() {
      const encoder = JsonEncoder.withIndent('  ');
      file.writeAsStringSync('${encoder.convert(fixtures)}\n');
    });
  }
}
