import 'package:taskwise_shared/taskwise_shared.dart';
import 'package:test/test.dart';

final _t = DateTime.utc(2026, 12, 9, 10);

TaskList _list(String id, ListType type) => TaskList(
  id: id,
  name: 'L',
  type: type,
  colorValue: 0xFF000000,
  sortOrder: 0,
  updatedAt: _t,
);

ListItem _item(
  String id, {
  String listId = 'l1',
  ContinuingSchedule? schedule,
  int? rating,
  int? lengthMinutes,
  ItemStatus status = ItemStatus.planned,
  LocalDate? watchedOn,
  int rewatchCount = 0,
  bool deleted = false,
}) => ListItem(
  id: id,
  listId: listId,
  title: 'Show $id',
  schedule: schedule,
  rating: rating,
  lengthMinutes: lengthMinutes,
  status: status,
  watchedOn: watchedOn,
  rewatchCount: rewatchCount,
  createdAt: _t,
  updatedAt: _t,
  deleted: deleted,
);

void main() {
  group('models', () {
    test('a list item keeps every field through JSON', () {
      final item = ListItem(
        id: 'i1',
        listId: 'l1',
        title: 'Frieren',
        notes: 'Great',
        status: ItemStatus.watching,
        rating: 9,
        season: 2,
        episode: 5,
        lengthMinutes: 24,
        whereToWatch: 'Crunchyroll',
        recommendedBy: 'A friend',
        rewatchCount: 1,
        watchedOn: LocalDate(2026, 12, 1),
        favourite: true,
        priority: Priority.high,
        collection: 'Dune',
        part: 2,
        done: true,
        sortOrder: 3,
        schedule: const ContinuingSchedule(
          rule: 'DTSTART=20261211;FREQ=WEEKLY;INTERVAL=1;BYDAY=FR',
          minutes: 20 * 60,
          remind: true,
        ),
        photoId: 'p1',
        createdAt: _t,
        updatedAt: _t,
        updatedByDevice: 'd1',
      );
      expect(ListItem.fromJson(item.toJson()), item);
      expect(ListItem.fromJson(item.toJson()).toJson(), item.toJson());
    });

    test('a list item from an empty-ish record gets the defaults', () {
      final item = ListItem.fromJson({
        'id': 'i1',
        'listId': 'l1',
        'title': 'X',
        'createdAt': '2026-12-09T10:00:00.000Z',
        'updatedAt': '2026-12-09T10:00:00.000Z',
        'deleted': false,
        'updatedByDevice': null,
      });
      expect(item.status, ItemStatus.planned);
      expect(item.notes, '');
      expect(item.rating, isNull);
      expect(item.schedule, isNull);
      expect(item.priority, Priority.none);
      expect(item.done, isFalse);
      expect(item.photoId, isNull);
    });

    test('a photo can be taken off an item', () {
      final item = ListItem(
        id: 'i1',
        listId: 'l1',
        title: 'X',
        photoId: 'p1',
        createdAt: _t,
        updatedAt: _t,
      );
      expect(item.copyWith(photoId: () => null).photoId, isNull);
      expect(item.copyWith(title: 'Y').photoId, 'p1');
      expect(item.toJson()['photoId'], 'p1');
    });

    test('lists, parts and watch logs keep every field through JSON', () {
      final list = TaskList(
        id: 'l1',
        name: 'Anime',
        type: ListType.anime,
        colorValue: 0xFF2E7D32,
        sortOrder: 1,
        updatedAt: _t,
      );
      expect(TaskList.fromJson(list.toJson()), list);
      final part = ListPart(
        id: 'p1',
        itemId: 'i1',
        kind: PartKind.episode,
        season: 1,
        episode: 3,
        title: 'Pilot',
        rating: 7,
        notes: 'n',
        episodeCount: null,
        updatedAt: _t,
      );
      expect(ListPart.fromJson(part.toJson()), part);
      final log = WatchLog(
        id: 'w1',
        itemId: 'i1',
        day: LocalDate(2026, 12, 9),
        episodes: 3,
        updatedAt: _t,
      );
      expect(WatchLog.fromJson(log.toJson()), log);
    });

    test('an unknown list type or status from a newer app falls back', () {
      final list = TaskList.fromJson({
        ...TaskList(
          id: 'l1',
          name: 'X',
          type: ListType.films,
          colorValue: 1,
          sortOrder: 0,
          updatedAt: _t,
        ).toJson(),
        'type': 'podcasts',
      });
      expect(list.type, ListType.custom);
      final item = ListItem.fromJson({..._item('i').toJson(), 'status': 'x'});
      expect(item.status, ItemStatus.planned);
    });

    test('ratings stay between 1 and 10', () {
      expect(() => _item('i', rating: 0), throwsA(isA<AssertionError>()));
      expect(() => _item('i', rating: 11), throwsA(isA<AssertionError>()));
    });
  });

  group('list task ids', () {
    test('mark and read back the item', () {
      expect(listTaskId('abc'), 'list:abc');
      expect(isListTaskId('list:abc'), isTrue);
      expect(isListTaskId('abc'), isFalse);
      expect(listItemIdOf('list:abc'), 'abc');
      expect(listItemIdOf('abc'), isNull);
    });
  });

  group('listReminderSources', () {
    const fridays = ContinuingSchedule(
      rule: 'DTSTART=20261204;FREQ=WEEKLY;INTERVAL=1;BYDAY=FR',
      minutes: 20 * 60,
      remind: true,
    );
    final today = LocalDate(2026, 12, 9); // A Wednesday.

    test('a continuing item with the reminder on becomes a task', () {
      final sources = listReminderSources(
        [_item('i1', schedule: fridays)],
        today: today,
        title: (item) => 'New episode: ${item.title}',
      );
      expect(sources.tasks, hasLength(1));
      final task = sources.tasks.single;
      expect(task.id, 'list:i1');
      expect(task.title, 'New episode: Show i1');
      expect(task.dueDate, LocalDate(2026, 12, 11));
      expect(task.dueTimeMinutes, 20 * 60);
      expect(task.recurrenceRule, fridays.rule);
      expect(task.notifyAllDevices, isTrue);
      final reminder = sources.reminders.single;
      expect(reminder.taskId, 'list:i1');
      expect(reminder.kind, ReminderKind.time);
      expect(reminder.minutesBeforeDue, 0);
    });

    test('today counts when the schedule falls on it', () {
      final sources = listReminderSources(
        [_item('i1', schedule: fridays)],
        today: LocalDate(2026, 12, 11),
        title: (item) => item.title,
      );
      expect(sources.tasks.single.dueDate, LocalDate(2026, 12, 11));
    });

    test(
      'nothing when the reminder is off, the item deleted or no schedule',
      () {
        final sources = listReminderSources(
          [
            _item('off', schedule: fridays.copyWith(remind: false)),
            _item('gone', schedule: fridays, deleted: true),
            _item('plain'),
            _item(
              'bad',
              schedule: const ContinuingSchedule(
                rule: 'nonsense',
                minutes: 60,
                remind: true,
              ),
            ),
          ],
          today: today,
          title: (item) => item.title,
        );
        expect(sources.tasks, isEmpty);
        expect(sources.reminders, isEmpty);
      },
    );

    test('a schedule that has ended plans nothing', () {
      final sources = listReminderSources(
        [
          _item(
            'i1',
            schedule: const ContinuingSchedule(
              rule: 'DTSTART=20261101;FREQ=DAILY;INTERVAL=1;COUNT=3',
              minutes: 60,
              remind: true,
            ),
          ),
        ],
        today: today,
        title: (item) => item.title,
      );
      expect(sources.tasks, isEmpty);
    });

    test(
      'the planner fires them every Friday at 20:00, with no Done button',
      () {
        final sources = listReminderSources(
          [_item('i1', schedule: fridays)],
          today: today,
          title: (item) => item.title,
        );
        final plan = planNotifications(
          tasks: sources.tasks,
          reminders: sources.reminders,
          now: DateTime(2026, 12, 9, 12),
        );
        expect(plan.map((p) => p.fireAt), [
          DateTime(2026, 12, 11, 20),
          DateTime(2026, 12, 18, 20),
        ]);
        expect(plan.every((p) => p.projected), isTrue);
      },
    );

    test('daily and monthly schedules', () {
      final sources = listReminderSources(
        [
          _item(
            'd',
            schedule: const ContinuingSchedule(
              rule: 'DTSTART=20261201;FREQ=DAILY;INTERVAL=1',
              minutes: 8 * 60,
              remind: true,
            ),
          ),
          _item(
            'm',
            schedule: const ContinuingSchedule(
              rule: 'DTSTART=20261115;FREQ=MONTHLY;INTERVAL=1',
              minutes: 8 * 60,
              remind: true,
            ),
          ),
        ],
        today: today,
        title: (item) => item.title,
      );
      final byId = {for (final t in sources.tasks) t.id: t};
      expect(byId['list:d']!.dueDate, today);
      expect(byId['list:m']!.dueDate, LocalDate(2026, 12, 15));
    });
  });

  group('statsFor', () {
    test('episodes this month, hours and average rating', () {
      final lists = [
        _list('anime', ListType.anime),
        _list('films', ListType.films),
      ];
      final items = [
        _item('a', listId: 'anime', rating: 8),
        _item('b', listId: 'anime', lengthMinutes: 30, rating: 6),
        _item(
          'f',
          listId: 'films',
          status: ItemStatus.completed,
          rewatchCount: 1,
          rating: 10,
        ),
        _item('f2', listId: 'films', lengthMinutes: 90),
        _item('gone', listId: 'anime', rating: 1, deleted: true),
      ];
      final logs = [
        WatchLog(
          id: 'w1',
          itemId: 'a',
          day: LocalDate(2026, 12, 2),
          episodes: 3,
          updatedAt: _t,
        ),
        WatchLog(
          id: 'w2',
          itemId: 'b',
          day: LocalDate(2026, 11, 30),
          episodes: 2,
          updatedAt: _t,
        ),
      ];
      final stats = statsFor(
        lists: lists,
        items: items,
        logs: logs,
        month: LocalDate(2026, 12, 1),
      );
      expect(stats.episodesThisMonth, 3);
      // a: 3 × 24 (anime default), b: 2 × 30, f: 120 × 2 (watched twice),
      // f2 isn't watched yet.
      expect(stats.minutesWatched, 72 + 60 + 240);
      expect(stats.averageRating, 8);
      expect(stats.rated, 3);
    });

    test('nothing rated gives no average', () {
      final stats = statsFor(
        lists: const [],
        items: const [],
        logs: const [],
        month: LocalDate(2026, 12, 1),
      );
      expect(stats.averageRating, isNull);
      expect(stats.minutesWatched, 0);
    });

    test('default lengths per type', () {
      expect(defaultLengthMinutes(ListType.anime), 24);
      expect(defaultLengthMinutes(ListType.series), 45);
      expect(defaultLengthMinutes(ListType.films), 120);
      expect(defaultLengthMinutes(ListType.custom), 0);
    });
  });
}
