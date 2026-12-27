import '../models/task.dart';

/// Where [task] stands in "My order": smaller comes first.
///
/// A task that was never moved stands at the moment it was made, so new
/// tasks come last, and moving one task changes only that one.
double orderOf(Task task) =>
    task.position ?? task.createdAt.millisecondsSinceEpoch.toDouble();

/// The positions to write when the task at [from] moves to [to] in [tasks],
/// which are in their order now. [to] is its place once it's there.
///
/// Usually that's the moved task alone, halfway between its new neighbours.
/// Only when there's no room between them (tasks imported in the same
/// millisecond, say) do the others get new positions too.
Map<String, double> moveInOrder(List<Task> tasks, int from, int to) {
  if (from == to) return const {};
  final moved = [...tasks];
  final task = moved.removeAt(from);
  moved.insert(to, task);

  final before = to == 0 ? null : orderOf(moved[to - 1]);
  final after = to == moved.length - 1 ? null : orderOf(moved[to + 1]);
  final position = switch ((before, after)) {
    (final double before, final double after) => (before + after) / 2,
    (final double before, null) => before + _step,
    (null, final double after) => after - _step,
    (null, null) => orderOf(task),
  };
  if ((before == null || before < position) &&
      (after == null || position < after)) {
    return {task.id: position};
  }

  final first = moved.map(orderOf).reduce((a, b) => a < b ? a : b);
  return {
    for (final (i, task) in moved.indexed)
      if (orderOf(task) != first + i * _step) task.id: first + i * _step,
  };
}

/// The room left around a task that has a neighbour on one side only: a
/// second, as if it was made that much earlier or later.
const _step = 1000.0;
