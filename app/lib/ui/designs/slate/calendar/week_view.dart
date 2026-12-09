import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../../state/providers.dart';
import '../../../shared/calendar/day_drop_target.dart';
import '../../../shared/tasks/labels.dart';
import '../../../shared/tasks/subtask_tree.dart';
import '../../../shared/tasks/task_actions.dart';
import '../tasks/subtask_tree_style.dart';
import '../theme/tokens.dart';
import 'calendar_widgets.dart';

/// Seven day columns, each a list of that day's tasks: all-day tasks first,
/// then timed ones in time order (the order [calendarItems] returns).
///
/// Columns follow the week-start setting, and a [Row] puts them right to
/// left in Arabic. Today's column is outlined in the accent colour.
/// Tapping a day header or the empty part of a column adds a task that day.
class WeekView extends ConsumerWidget {
  const WeekView({
    super.key,
    required this.days,
    required this.onOpenItem,
    required this.onAdd,
  });

  /// The 7 dates shown, in order.
  final List<LocalDate> days;
  final ValueChanged<CalendarItem> onOpenItem;

  /// Add an all-day task on a date.
  final ValueChanged<LocalDate> onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final today = ref.watch(todayProvider);
    final items =
        ref
            .watch(calendarItemsProvider((from: days.first, to: days.last)))
            .value ??
        const <LocalDate, List<CalendarItem>>{};
    final grid = scheme.outlineVariant.withValues(alpha: 0.6);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, day) in days.indexed)
          Expanded(
            child: DayDropTarget(
              day: day,
              child: _DayColumn(
                day: day,
                items: items[day] ?? const <CalendarItem>[],
                isToday: day == today,
                gridColor: grid,
                border: BorderDirectional(
                  start: BorderSide(color: grid),
                  end: i == 6 ? BorderSide(color: grid) : BorderSide.none,
                ),
                addLabel: l10n.addTaskOn(l10n.relativeDate(day, today)),
                onOpenItem: onOpenItem,
                onAdd: () => onAdd(day),
              ),
            ),
          ),
      ],
    );
  }
}

class _DayColumn extends ConsumerWidget {
  const _DayColumn({
    required this.day,
    required this.items,
    required this.isToday,
    required this.gridColor,
    required this.border,
    required this.addLabel,
    required this.onOpenItem,
    required this.onAdd,
  });

  final LocalDate day;
  final List<CalendarItem> items;
  final bool isToday;
  final Color gridColor;
  final BorderDirectional border;
  final String addLabel;
  final ValueChanged<CalendarItem> onOpenItem;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final subtaskCounts = ref.watch(subtaskCountsProvider);
    final expandedIds = ref.watch(expandedTasksProvider);

    final header = Semantics(
      label: addLabel,
      button: true,
      excludeSemantics: true,
      child: InkWell(
        onTap: onAdd,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
          child: Column(
            children: [
              Text(
                l10n.weekdayName(day.weekday, short: true),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: isToday ? scheme.primary : scheme.onSurfaceVariant,
                  fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.clip,
              ),
              const SizedBox(height: Spacing.xxs),
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: isToday
                    ? BoxDecoration(
                        color: scheme.primary,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: scheme.primary.withValues(alpha: 0.3),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      )
                    : null,
                child: Text(
                  DateFormat.d(l10n.localeName).format(day.atLocalTime()),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: isToday ? scheme.onPrimary : scheme.onSurface,
                    fontWeight: isToday ? FontWeight.w700 : FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: isToday ? scheme.primaryContainer.withValues(alpha: 0.12) : null,
        border: isToday ? Border.all(color: scheme.primary, width: 2) : border,
        borderRadius: isToday ? BorderRadius.circular(Radii.md) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Divider(height: 1, color: gridColor),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onAdd,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(3, 6, 3, 72),
                children: [
                  for (final item in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _chip(
                        context,
                        ref,
                        item,
                        subtaskCounts,
                        expandedIds,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// A chip; a real task with subtasks unfolds them under itself.
  Widget _chip(
    BuildContext context,
    WidgetRef ref,
    CalendarItem item,
    Map<String, int> subtaskCounts,
    Set<String> expandedIds,
  ) {
    final id = item.task.id;
    final hasSubtasks = !item.projected && subtaskCounts.containsKey(id);
    void onTap() => handleTaskTap(
      ref,
      taskId: id,
      hasSubtasks: hasSubtasks,
      openDetails: () => onOpenItem(item),
    );
    final chip = DraggableTask(
      item: item,
      onTap: onTap,
      child: CalendarChip(item: item, stacked: true, dense: true, onTap: onTap),
    );
    if (!hasSubtasks) return chip;
    final expanded = expandedIds.contains(id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        chip,
        if (expanded) ...[
          if (showsDetailsArrow(ref, hasSubtasks: true))
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: ChipDetailsButton(onPressed: () => onOpenItem(item)),
            ),
          SubtaskTree(
            taskId: id,
            style: slateSubtaskTreeStyle(context, compact: true),
          ),
        ],
      ],
    );
  }
}
