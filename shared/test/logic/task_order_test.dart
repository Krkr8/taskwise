import 'package:taskwise_shared/taskwise_shared.dart';
import 'package:test/test.dart';

void main() {
  final made = DateTime.utc(2026, 12, 1);

  Task task(String id, {int second = 0, double? position}) => Task(
    id: id,
    title: id,
    position: position,
    createdAt: made.add(Duration(seconds: second)),
    updatedAt: made,
  );

  /// The ids in "My order" once [positions] are written.
  String order(List<Task> tasks, [Map<String, double> positions = const {}]) {
    final entries = [
      for (final t in tasks)
        TaskEntry(
          task: positions.containsKey(t.id)
              ? t.copyWith(position: () => positions[t.id])
              : t,
        ),
    ]..sort((a, b) => compareEntries(a, b, TaskSort.manual));
    return entries.map((e) => e.task.id).join();
  }

  final abcd = [
    for (final (i, id) in ['a', 'b', 'c', 'd'].indexed) task(id, second: i),
  ];

  test('tasks nobody moved are in the order they were made', () {
    expect(order(abcd.reversed.toList()), 'abcd');
  });

  test('a move changes only the moved task', () {
    for (final (from, to, expected) in [
      (0, 3, 'bcda'),
      (3, 0, 'dabc'),
      (0, 1, 'bacd'),
      (2, 1, 'acbd'),
      (1, 2, 'acbd'),
    ]) {
      final positions = moveInOrder(abcd, from, to);
      expect(positions.keys, [abcd[from].id]);
      expect(order(abcd, positions), expected);
    }
    expect(moveInOrder(abcd, 2, 2), isEmpty);
  });

  test('a new task comes last, also after moves', () {
    final positions = moveInOrder(abcd, 3, 0);
    expect(order([...abcd, task('e', second: 9)], positions), 'dabce');
  });

  test('tasks made in the same moment can be moved too', () {
    final same = [
      for (final id in ['a', 'b', 'c', 'd']) task(id),
    ];
    expect(order(same), 'abcd');
    for (final (from, to, expected) in [
      (0, 2, 'bcad'),
      (3, 1, 'adbc'),
      (0, 3, 'bcda'),
      (3, 0, 'dabc'),
    ]) {
      expect(order(same, moveInOrder(same, from, to)), expected);
    }
  });

  test('moving into the same gap again and again keeps working', () {
    var tasks = abcd;
    var expected = 'abcd';
    for (var i = 0; i < 200; i++) {
      final positions = moveInOrder(tasks, 3, 1);
      tasks = [
        for (final t in tasks)
          positions.containsKey(t.id)
              ? t.copyWith(position: () => positions[t.id])
              : t,
      ]..sort((a, b) => orderOf(a).compareTo(orderOf(b)));
      expected = expected[0] + expected[3] + expected.substring(1, 3);
      expect(tasks.map((t) => t.id).join(), expected);
    }
  });
}
