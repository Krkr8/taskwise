import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../state/providers.dart';
import '../tasks/labels.dart';

/// Builds a design's own button for [CalendarFilterButton]: [open] shows
/// the menu, [active] is true while the calendar hides something.
typedef CalendarFilterButtonBuilder = Widget Function(
  BuildContext context, {
  required String tooltip,
  required IconData icon,
  required bool active,
  required VoidCallback open,
});

/// What the calendar shows: everything, tasks only, or one semester's
/// classes and exams. Hidden until there's a semester to choose.
class CalendarFilterButton extends ConsumerWidget {
  const CalendarFilterButton({super.key, this.builder});

  /// The design's button; a plain [IconButton] when null.
  final CalendarFilterButtonBuilder? builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final value = ref.watch(
      appSettingsProvider.select((s) => s.calendarFilter),
    );
    final semesters = ref.watch(semestersProvider).value ?? const <Semester>[];
    if (semesters.isEmpty && value == 'all') return const SizedBox.shrink();
    final filter = ref.watch(calendarFilterProvider);
    final current = !filter.tasks
        ? 'semester:${filter.semesterId}'
        : filter.lessons
        ? 'all'
        : 'tasks';
    final active = current != 'all';
    final icon = active ? Icons.filter_alt : Icons.filter_alt_outlined;

    void choose(String choice) =>
        ref.read(settingsRepositoryProvider).setCalendarFilter(choice);

    MenuItemButton item(String choice, String label) => MenuItemButton(
      onPressed: () => choose(choice),
      leadingIcon: Icon(choice == current ? Icons.check : null, size: 20),
      child: Text(label),
    );

    return MenuAnchor(
      menuChildren: [
        item('all', l10n.calendarFilterAll),
        item('tasks', l10n.calendarFilterTasks),
        if (semesters.isNotEmpty) const Divider(height: 1),
        for (final semester in semesters)
          item('semester:${semester.id}', semester.name),
      ],
      builder: (context, controller, _) {
        void open() =>
            controller.isOpen ? controller.close() : controller.open();
        return builder?.call(
              context,
              tooltip: l10n.calendarFilterTooltip,
              icon: icon,
              active: active,
              open: open,
            ) ??
            IconButton(
              tooltip: l10n.calendarFilterTooltip,
              isSelected: active,
              icon: Icon(icon),
              onPressed: open,
            );
      },
    );
  }
}
