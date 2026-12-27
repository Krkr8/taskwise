import 'package:taskwise_shared/taskwise_shared.dart';
import 'package:test/test.dart';

final _at = DateTime.utc(2026, 12, 9);

Task task(String id, {bool done = false, bool deleted = false}) => Task(
  id: id,
  title: 'Task $id',
  done: done,
  deleted: deleted,
  createdAt: _at,
  updatedAt: _at,
);

Reminder at(
  String taskId, {
  String? placeId = 'home',
  LocationTrigger? trigger = LocationTrigger.arrive,
  String? id,
  bool deleted = false,
  bool once = false,
  DateTime? rangAt,
}) => Reminder(
  id: id ?? 'r-$taskId',
  taskId: taskId,
  kind: ReminderKind.location,
  placeId: placeId,
  latitude: placeId == null ? 33.3 : null,
  longitude: placeId == null ? 44.4 : null,
  trigger: trigger,
  once: once,
  rangAt: rangAt,
  deleted: deleted,
  updatedAt: _at,
);

Place place(String id, {bool deleted = false}) => Place(
  id: id,
  name: 'Place $id',
  latitude: 33.3,
  longitude: 44.4,
  deleted: deleted,
  updatedAt: _at,
);

List<PlacePlanItem> plan(
  List<Task> tasks,
  List<Reminder> reminders, {
  List<Place>? places,
  bool Function(Task)? notifies,
}) => buildPlacePlan(
  tasks: tasks,
  reminders: reminders,
  places: places ?? [place('home'), place('work')],
  notifiesDevice: notifies ?? (_) => true,
  body: (place, trigger) => '${trigger.name} ${place.name}',
);

void main() {
  test('an open task at a saved place', () {
    expect(plan([task('a')], [at('a')]).single.toJson(), {
      'placeId': 'home',
      'trigger': 'arrive',
      'taskId': 'a',
      'title': 'Task a',
      'body': 'arrive Place home',
    });
  });

  test('a reminder that rings once is left out after it rang', () {
    expect(plan([task('a')], [at('a', once: true)]), hasLength(1));
    expect(plan([task('a')], [at('a', once: true, rangAt: _at)]), isEmpty);
  });

  test('a reminder without a trigger is for arriving', () {
    final item = plan([task('a')], [at('a', trigger: null)]).single;
    expect(item.trigger, LocationTrigger.arrive);
  });

  test('done and deleted tasks, spots without a saved place, deleted places '
      'and reminders, and tasks for other devices are left out', () {
    expect(
      plan(
        [
          task('done', done: true),
          task('deleted', deleted: true),
          task('spot'),
          task('lostPlace'),
          task('unknownPlace'),
          task('noReminder'),
          task('elsewhere'),
          task('kept'),
        ],
        [
          at('done'),
          at('deleted'),
          at('spot', placeId: null),
          at('lostPlace', placeId: 'old'),
          at('unknownPlace', placeId: 'nowhere'),
          at('noReminder', deleted: true),
          at('elsewhere'),
          at('kept'),
        ],
        places: [place('home'), place('old', deleted: true)],
        notifies: (t) => t.id != 'elsewhere',
      ).map((i) => i.taskId),
      ['kept'],
    );
  });

  test('time reminders are left out', () {
    final time = Reminder(
      id: 'r',
      taskId: 'a',
      kind: ReminderKind.time,
      minutesBeforeDue: 10,
      placeId: 'home',
      updatedAt: _at,
    );
    expect(plan([task('a')], [time]), isEmpty);
  });

  test('the same task twice at a place is one reminder; arriving and leaving '
      'are two', () {
    final items = plan(
      [task('a')],
      [
        at('a', id: '1'),
        at('a', id: '2'),
        at('a', id: '3', trigger: LocationTrigger.leave),
      ],
    );
    expect(items.map((i) => i.trigger), [
      LocationTrigger.arrive,
      LocationTrigger.leave,
    ]);
  });

  test('at most 200', () {
    final tasks = [for (var i = 0; i < 250; i++) task('$i')];
    expect(plan(tasks, [for (final t in tasks) at(t.id)]), hasLength(200));
  });

  test('the hash changes with the plan, not with the order of the data', () {
    final a = plan([task('a'), task('b')], [at('a'), at('b')]);
    final b = plan([task('b'), task('a')], [at('b'), at('a')]);
    expect(placePlanHash(a), placePlanHash(b));
    expect(placePlanHash(a), isNot(placePlanHash(a.take(1).toList())));
    expect(
      placePlanHash(plan([task('a')], [at('a')])),
      isNot(
        placePlanHash(
          plan([task('a')], [at('a', trigger: LocationTrigger.leave)]),
        ),
      ),
    );
    expect(placePlanHash(const []), isNotEmpty);
  });
}
