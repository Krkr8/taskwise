import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../state/providers.dart';
import '../theme/tokens.dart';
import 'task_rows.dart';

/// The task list's rows, built as they scroll into view. In "My order" a
/// task can be dragged by its [OrderHandle] to another place in its section.
class TaskRowList extends ConsumerWidget {
  const TaskRowList({
    super.key,
    required this.rows,
    required this.padding,
    required this.itemBuilder,
  });

  final TaskListRows rows;
  final EdgeInsets padding;

  /// Draws row [index]; the widget needs the row's key.
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(taskSortProvider) != TaskSort.manual) {
      return ListView.builder(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: padding,
        itemCount: rows.length,
        findChildIndexCallback: rows.indexOf,
        itemBuilder: itemBuilder,
      );
    }
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: padding,
          sliver: SliverReorderableList(
            itemCount: rows.length,
            findChildIndexCallback: rows.indexOf,
            itemBuilder: itemBuilder,
            proxyDecorator: (child, _, _) =>
                Material(type: MaterialType.transparency, child: child),
            onReorderItem: (from, to) => moveRow(ref, rows, from, to),
          ),
        ),
      ],
    );
  }
}

/// Moves the task in row [from] to where row [to] is, as far as its own
/// section goes: a task dropped outside it lands at the section's edge.
void moveRow(WidgetRef ref, TaskListRows rows, int from, int to) {
  final row = rows[from];
  if (!row.movable) return;
  final tasks = [for (final entry in row.section.entries) entry.task];
  final place = (row.index + to - from).clamp(0, tasks.length - 1);
  final positions = moveInOrder(tasks, row.index, place);
  if (positions.isEmpty) return;
  ref.read(movedTasksProvider.notifier).move(tasks, positions);
}

/// A task in the list with a handle to drag it by, in "My order". Otherwise
/// just [child].
class OrderHandle extends ConsumerWidget {
  const OrderHandle({
    super.key,
    required this.rows,
    required this.index,
    required this.child,
  });

  final TaskListRows rows;
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final row = rows[index];
    if (ref.watch(taskSortProvider) != TaskSort.manual || !row.movable) {
      return child;
    }
    final l10n = WidgetsLocalizations.of(context);
    return Row(
      children: [
        Expanded(child: child),
        // Screen readers can't drag: they get the moves as actions.
        Semantics(
          label: row.entry.task.title,
          customSemanticsActions: {
            if (!row.first)
              CustomSemanticsAction(label: l10n.reorderItemUp): () =>
                  moveRow(ref, rows, index, index - 1),
            if (!row.last)
              CustomSemanticsAction(label: l10n.reorderItemDown): () =>
                  moveRow(ref, rows, index, index + 1),
          },
          child: ReorderableDragStartListener(
            index: index,
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.sm,
                  vertical: Spacing.md,
                ),
                child: Icon(
                  Icons.drag_indicator,
                  size: 20,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
