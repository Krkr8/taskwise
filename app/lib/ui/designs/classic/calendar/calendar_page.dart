import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../../state/providers.dart';
import '../../../shared/calendar/calendar_filter_button.dart';
import '../../../shared/lists/lessons/lesson_labels.dart';
import '../../../shared/lists/lists_tab.dart';
import '../../../shared/tasks/add_task.dart';
import '../../../shared/tasks/labels.dart';
import '../../../shared/tasks/subtask_tree.dart';
import '../../../shared/tasks/task_actions.dart';
import '../tasks/subtask_tree_style.dart';
import '../tasks/task_detail.dart';
import '../tasks/task_tile.dart';
import '../../../shared/theme/tokens.dart';
import '../lists/classic_lists_skin.dart';
import 'month_view.dart';
import 'week_view.dart';

enum CalendarMode { week, month }

/// The Calendar destination: a week or month view with a header for moving
/// between periods. On wide screens tasks and day agendas open in a side
/// panel; on phones they open full-screen or in a bottom sheet.
class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key});

  @override
  ConsumerState<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends ConsumerState<CalendarPage> {
  CalendarMode _mode = CalendarMode.week;

  /// A date inside the period shown.
  late LocalDate _focus = ref.read(todayProvider);

  /// The day whose agenda is open (month view).
  LocalDate? _agendaDay;

  void _move(int step) => setState(() {
    _focus = _mode == CalendarMode.week
        ? _focus.addDays(7 * step)
        : addMonths(_focus, step);
    _agendaDay = null;
  });

  void _goToday() => setState(() {
    _focus = ref.read(todayProvider);
    _agendaDay = null;
  });

  void _setMode(CalendarMode mode) => setState(() {
    _mode = mode;
    _agendaDay = null;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final today = ref.watch(todayProvider);
    final weekStart = ref.watch(appSettingsProvider).weekStart;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final week = weekDays(_focus, weekStart);
    final showsToday = _mode == CalendarMode.week
        ? week.contains(today)
        : _focus.year == today.year && _focus.month == today.month;
    // A week spanning two months is named after its middle day.
    final titleDate = _mode == CalendarMode.week ? week[3] : _focus;

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= Breakpoints.listDetail;
        final selectedId = wide
            ? ref.watch(calendarSelectedTaskIdProvider)
            : null;

        void openTask(String id, [LocalDate? date]) {
          // A class or an exam opens its subject, never a task's details.
          if (openCalendarListItem(
            context,
            id,
            date,
            const ClassicListsSkin(),
          )) {
            return;
          }
          if (wide) {
            ref.read(calendarSelectedTaskIdProvider.notifier).select(id);
            setState(() => _agendaDay = null);
          } else {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => TaskDetailPage(taskId: id),
              ),
            );
          }
        }

        Future<void> add(LocalDate date, int? minutes) async {
          final id = await addTaskOnDate(
            context,
            ref,
            date,
            timeMinutes: minutes,
          );
          if (id != null && mounted && opensNewTaskDetails(ref)) {
            openTask(id);
          }
        }

        void openDay(LocalDate day) {
          if (wide) {
            ref.read(calendarSelectedTaskIdProvider.notifier).select(null);
            setState(() => _agendaDay = day);
          } else {
            setState(() => _agendaDay = day);
            showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              showDragHandle: true,
              builder: (sheetContext) => DraggableScrollableSheet(
                expand: false,
                initialChildSize: 0.5,
                maxChildSize: 0.9,
                builder: (_, scroll) => DayAgenda(
                  day: day,
                  scrollController: scroll,
                  onOpen: (id) {
                    Navigator.of(sheetContext).pop();
                    openTask(id, day);
                  },
                ),
              ),
            ).whenComplete(() {
              if (mounted) setState(() => _agendaDay = null);
            });
          }
        }

        final header = Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            Spacing.xs,
            Spacing.sm,
            Spacing.xs,
            Spacing.xs,
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: _mode == CalendarMode.week
                    ? l10n.calendarMonth
                    : l10n.calendarWeek,
                icon: Icon(
                  _mode == CalendarMode.week
                      ? Icons.calendar_view_month_outlined
                      : Icons.calendar_view_week_outlined,
                ),
                onPressed: () => _setMode(
                  _mode == CalendarMode.week
                      ? CalendarMode.month
                      : CalendarMode.week,
                ),
              ),
              const SizedBox(width: Spacing.xs),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: DateFormat.yMMMM(l10n.localeName)
                        .format(titleDate.atLocalTime()),
                    style: theme.textTheme.titleLarge,
                    children: [
                      if (showsToday)
                        TextSpan(
                          text:
                              ' · ${_mode == CalendarMode.week ? l10n.groupThisWeek : l10n.calendarThisMonth}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (!showsToday)
                TextButton(onPressed: _goToday, child: Text(l10n.today)),
              const CalendarFilterButton(),
              IconButton(
                tooltip: _mode == CalendarMode.week
                    ? l10n.previousWeek
                    : l10n.previousMonth,
                icon: const Icon(Icons.chevron_left),
                onPressed: () => _move(-1),
              ),
              IconButton(
                tooltip: _mode == CalendarMode.week
                    ? l10n.nextWeek
                    : l10n.nextMonth,
                icon: const Icon(Icons.chevron_right),
                onPressed: () => _move(1),
              ),
            ],
          ),
        );

        final view = switch (_mode) {
          CalendarMode.week => WeekView(
            key: ValueKey(week.first),
            days: week,
            onOpenItem: (item) => openTask(item.task.id, item.date),
            onAdd: (date) => add(date, null),
          ),
          CalendarMode.month => MonthView(
            key: ValueKey((_focus.year, _focus.month)),
            month: _focus,
            selectedDay: _agendaDay,
            onOpenDay: openDay,
          ),
        };

        final calendar = Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton(
            tooltip: l10n.addTask,
            onPressed: () =>
                add(_agendaDay ?? (showsToday ? today : week.first), null),
            child: const Icon(Icons.add),
          ),
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                Expanded(
                  // Swipe sideways to change period (mirrored in Arabic).
                  child: GestureDetector(
                    onHorizontalDragEnd: (details) {
                      final v = details.primaryVelocity ?? 0;
                      if (v.abs() < 300) return;
                      _move((v < 0) != rtl ? 1 : -1);
                    },
                    child: view,
                  ),
                ),
              ],
            ),
          ),
        );

        final Widget? panel = !wide
            ? null
            : selectedId != null
            ? TaskDetailView(
                key: ValueKey(selectedId),
                taskId: selectedId,
                onClose: () => ref
                    .read(calendarSelectedTaskIdProvider.notifier)
                    .select(null),
              )
            : _agendaDay != null
            ? DayAgenda(
                key: ValueKey(_agendaDay),
                day: _agendaDay!,
                onOpen: (id) => openTask(id, _agendaDay),
                onClose: () => setState(() => _agendaDay = null),
              )
            : null;
        if (panel == null) return calendar;
        return Row(
          children: [
            Expanded(child: calendar),
            const VerticalDivider(width: 1),
            SizedBox(
              width: Breakpoints.detailPanelWidth,
              child: SafeArea(child: panel),
            ),
          ],
        );
      },
    );
  }
}

/// The tasks on one day, with an Add button. Real tasks can be ticked off
/// here; upcoming repeats open their repeating task.
class DayAgenda extends ConsumerWidget {
  const DayAgenda({
    super.key,
    required this.day,
    required this.onOpen,
    this.onClose,
    this.scrollController,
  });

  final LocalDate day;
  final ValueChanged<String> onOpen;
  final VoidCallback? onClose;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final today = ref.watch(todayProvider);
    final timeFormat = ref.watch(appSettingsProvider).timeFormat;
    final subtaskCounts = ref.watch(subtaskCountsProvider);
    final items =
        ref.watch(calendarItemsProvider((from: day, to: day))).value?[day] ??
        const <CalendarItem>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            Spacing.lg,
            Spacing.sm,
            Spacing.sm,
            Spacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.relativeDate(day, today),
                  style: theme.textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: l10n.addTask,
                icon: const Icon(Icons.add),
                onPressed: () async {
                  final id = await addTaskOnDate(context, ref, day);
                  if (id != null &&
                      context.mounted &&
                      opensNewTaskDetails(ref)) {
                    onOpen(id);
                  }
                },
              ),
              if (onClose != null)
                IconButton(
                  tooltip: l10n.close,
                  icon: const Icon(Icons.close),
                  onPressed: onClose,
                ),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? Center(child: Text(l10n.noTasksThisDay))
              : ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.only(bottom: Spacing.xl),
                  children: [
                    for (final item in items)
                      _AgendaRow(
                        item: item,
                        subtitle: [
                          item.timeMinutes == null
                              ? l10n.allDay
                              : l10n.clockTime(item.timeMinutes!, timeFormat),
                          if (item.projected && !item.isLesson)
                            l10n.repeatingTask,
                        ].join(' · '),
                        subtasks: item.projected
                            ? 0
                            : subtaskCounts[item.task.id] ?? 0,
                        onOpen: () => onOpen(item.task.id),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// One task in a day agenda. A real task with subtasks follows the tap
/// setting and unfolds its subtasks under the row; a projected repeat never
/// does.
class _AgendaRow extends ConsumerWidget {
  const _AgendaRow({
    required this.item,
    required this.subtitle,
    required this.subtasks,
    required this.onOpen,
  });

  final CalendarItem item;
  final String subtitle;

  /// How many subtasks the task has (0 for a projected repeat).
  final int subtasks;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final task = item.task;
    final expanded =
        subtasks > 0 && ref.watch(expandedTasksProvider).contains(task.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: item.projected
              ? Padding(
                  padding: const EdgeInsets.all(Spacing.sm),
                  child: Icon(item.isLesson ? lessonsIcon : Icons.repeat),
                )
              : CompleteButton(task: task),
          title: Text(
            task.title,
            style: task.done
                ? const TextStyle(decoration: TextDecoration.lineThrough)
                : null,
          ),
          subtitle: Wrap(
            spacing: Spacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [Text(subtitle), if (task.skipped) const SkippedBadge()],
          ),
          trailing: subtasks > 0 && showsDetailsArrow(ref, hasSubtasks: true)
              ? IconButton(
                  tooltip: l10n.openDetails,
                  onPressed: onOpen,
                  icon: const Icon(Icons.chevron_right),
                )
              : null,
          onTap: subtasks > 0
              ? () => handleTaskTap(
                  ref,
                  taskId: task.id,
                  hasSubtasks: true,
                  openDetails: onOpen,
                )
              : onOpen,
        ),
        if (expanded)
          // The line runs under the centre of the check button.
          SubtaskTree(
            taskId: task.id,
            style: classicSubtaskTreeStyle(
              context,
              lineInset: Spacing.lg + 24,
              indent: Spacing.lg + 44,
            ),
          ),
      ],
    );
  }
}
