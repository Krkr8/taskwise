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
import '../common/brutal_widgets.dart';
import '../theme/brutal.dart';
import '../theme/tokens.dart';
import '../lists/brutal_lists_skin.dart';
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
          // A class offers its marks; an exam opens its subject. Never a
          // task's details.
          final skin = const BrutalListsSkin();
          if (openCalendarListItem(context, id, date, skin)) return;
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

        final b = BrutalTheme.of(context);
        final phone = constraints.maxWidth < Breakpoints.compact;
        final header = Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            phone ? Spacing.md : Spacing.xl,
            phone ? Spacing.md : Spacing.lg,
            phone ? Spacing.md : Spacing.xl,
            Spacing.md,
          ),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: Spacing.sm,
                  runSpacing: Spacing.xs,
                  children: [
                    Text(
                      DateFormat.yMMMM(l10n.localeName)
                          .format(titleDate.atLocalTime()),
                      style: phone
                          ? theme.textTheme.headlineSmall
                          : theme.textTheme.headlineMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (showsToday)
                      Sticker(
                        label: _mode == CalendarMode.week
                            ? l10n.groupThisWeek
                            : l10n.calendarThisMonth,
                        color: b.yellow,
                        depth: 2,
                      )
                    else
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 32),
                          padding: const EdgeInsets.symmetric(
                            horizontal: Spacing.md,
                          ),
                        ),
                        onPressed: _goToday,
                        child: Text(l10n.today),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: Spacing.sm),
              CalendarFilterButton(
                builder:
                    (
                      context, {
                      required tooltip,
                      required icon,
                      required active,
                      required open,
                    }) => Padding(
                      padding: EdgeInsetsDirectional.only(
                        end: phone ? Spacing.sm : Spacing.md,
                      ),
                      child: BrutalIconButton(
                        size: phone ? 38 : 40,
                        tooltip: tooltip,
                        selected: active,
                        icon: Icon(icon),
                        onPressed: open,
                      ),
                    ),
              ),
              BrutalIconButton(
                size: phone ? 38 : 40,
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
              SizedBox(width: phone ? Spacing.sm : Spacing.md),
              BrutalIconButton(
                size: phone ? 38 : 40,
                tooltip: _mode == CalendarMode.week
                    ? l10n.previousWeek
                    : l10n.previousMonth,
                icon: const Icon(Icons.chevron_left),
                onPressed: () => _move(-1),
              ),
              SizedBox(width: phone ? Spacing.sm : Spacing.md),
              BrutalIconButton(
                size: phone ? 38 : 40,
                tooltip: _mode == CalendarMode.week
                    ? l10n.nextWeek
                    : l10n.nextMonth,
                icon: const Icon(Icons.chevron_right),
                onPressed: () => _move(1),
              ),
              const SizedBox(width: BrutalTheme.depthSmall),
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
            Container(width: BrutalTheme.line, color: b.ink),
            SizedBox(
              width: Breakpoints.detailPanelWidth,
              child: Material(
                color: b.card,
                child: SafeArea(child: panel),
              ),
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
                  style: theme.textTheme.headlineSmall,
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
                      _AgendaItem(
                        item: item,
                        onOpen: onOpen,
                        timeLabel: item.timeMinutes == null
                            ? l10n.allDay
                            : l10n.clockTime(item.timeMinutes!, timeFormat),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// One row of a day agenda. A real task with subtasks folds and unfolds
/// them under the row; a projected repeat always opens its task.
class _AgendaItem extends ConsumerWidget {
  const _AgendaItem({
    required this.item,
    required this.onOpen,
    required this.timeLabel,
  });

  final CalendarItem item;
  final ValueChanged<String> onOpen;
  final String timeLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final task = item.task;
    final count = item.projected
        ? 0
        : ref.watch(subtaskCountsProvider)[task.id] ?? 0;
    final expanded =
        count > 0 && ref.watch(expandedTasksProvider).contains(task.id);
    final arrow = showsDetailsArrow(ref, hasSubtasks: count > 0);
    final tile = ListTile(
      leading: item.projected
          ? Padding(
              padding: const EdgeInsets.all(Spacing.sm),
              child: Icon(item.isLesson ? lessonsIcon : Icons.repeat),
            )
          : CompleteButton(task: task),
      title: Text(
        task.title,
        style: task.done
            ? TextStyle(
                decoration: TextDecoration.lineThrough,
                decorationStyle: task.skipped
                    ? TextDecorationStyle.dashed
                    : TextDecorationStyle.solid,
              )
            : null,
      ),
      subtitle: Text(
        [
          timeLabel,
          if (item.projected && !item.isLesson) l10n.repeatingTask,
          if (task.skipped) l10n.skippedLabel,
        ].join(' · '),
      ),
      trailing: count == 0
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  expanded ? Icons.expand_more : Icons.chevron_right,
                  color: scheme.onSurfaceVariant,
                ),
                if (arrow)
                  BrutalIconButton(
                    flat: true,
                    size: 34,
                    tooltip: l10n.openDetails,
                    onPressed: () => onOpen(task.id),
                    icon: const Icon(Icons.arrow_forward),
                  ),
              ],
            ),
      onTap: () => handleTaskTap(
        ref,
        taskId: task.id,
        hasSubtasks: count > 0,
        openDetails: () => onOpen(task.id),
      ),
    );
    if (!expanded) return tile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tile,
        Padding(
          padding: const EdgeInsetsDirectional.only(
            start: Spacing.lg,
            end: Spacing.lg,
          ),
          child: SubtaskTree(
            taskId: task.id,
            style: brutalSubtaskTreeStyle(context),
          ),
        ),
      ],
    );
  }
}
