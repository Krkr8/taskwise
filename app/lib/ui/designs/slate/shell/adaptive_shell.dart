import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../desktop/desktop_shell.dart';
import '../../../../state/providers.dart';
import '../calendar/calendar_page.dart';
import '../settings/settings_page.dart';
import '../../../shared/common/app_shortcuts.dart';
import '../../../shared/common/lazy_indexed_stack.dart';
import '../../../shared/lists/lists_skin.dart';
import '../../../shared/lists/lists_tab.dart';
import '../../../shared/settings/sync_section.dart';
import '../../../shared/tasks/labels.dart';
import '../lists/slate_lists_skin.dart';
import '../tasks/task_detail.dart';
import '../tasks/task_list_page.dart';
import '../theme/tokens.dart';

/// Top-level navigation: bottom bar on phones, styled NavigationRail on wider screens.
///
/// Also opens the task a notification asked for: switches to Tasks and
/// shows it in the side panel (wide) or full-screen (narrow).
class AdaptiveShell extends ConsumerStatefulWidget {
  const AdaptiveShell({super.key});

  @override
  ConsumerState<AdaptiveShell> createState() => _AdaptiveShellState();
}

class _AdaptiveShellState extends ConsumerState<AdaptiveShell> {
  void _select(ShellTab tab) => ref.read(shellTabProvider.notifier).select(tab);

  void _selectIndex(int index) =>
      _select(ref.read(visibleShellTabsProvider)[index]);

  void _openRequested(String taskId) {
    ref.read(openTaskRequestProvider.notifier).clear();
    unawaited(DesktopShell.instance?.showWindow());
    if (openListItemRequest(context, taskId, _listsSkin)) return;
    _select(ShellTab.tasks);
    if (MediaQuery.sizeOf(context).width >= Breakpoints.listDetail) {
      ref.read(selectedTaskIdProvider.notifier).select(taskId);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => TaskDetailPage(taskId: taskId)),
      );
    }
  }

  static const ListsSkin _listsSkin = SlateListsSkin();

  /// One page per [ShellTab], in its order.
  static final _pages = [
    const TaskListPage(),
    const CalendarPage(),
    listsTab(_listsSkin),
    const SettingsPage(),
  ];

  @override
  Widget build(BuildContext context) {
    ref.listen(openTaskRequestProvider, (_, taskId) {
      if (taskId != null) _openRequested(taskId);
    });

    final l10n = context.l10n;
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.compact;
    final tab = ref.watch(shellTabProvider);
    final tabs = ref.watch(visibleShellTabsProvider);
    final index = tabs.indexOfTab(tab);
    final page = LazyIndexedStack(index: tab.index, children: _pages);

    final destinations = [
      (Icons.task_alt_outlined, Icons.task_alt, l10n.navTasks),
      (Icons.calendar_month_outlined, Icons.calendar_month, l10n.navCalendar),
      if (tabs.contains(ShellTab.lists))
        (listsTabIcons.$1, listsTabIcons.$2, l10n.navLists),
      (Icons.tune_outlined, Icons.tune, l10n.navSettings),
    ];

    final Widget body;
    if (compact) {
      body = Scaffold(
        body: page,
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: _selectIndex,
          destinations: [
            for (final (icon, selected, label) in destinations)
              NavigationDestination(
                icon: Icon(icon),
                selectedIcon: Icon(selected),
                label: label,
              ),
          ],
        ),
      );
    } else {
      final scheme = Theme.of(context).colorScheme;

      body = Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: index,
              onDestinationSelected: _selectIndex,
              labelType: NavigationRailLabelType.all,
              groupAlignment: -1,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: Spacing.md),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [scheme.primary, const Color(0xFF6366F1)],
                    ),
                    borderRadius: BorderRadius.circular(Radii.sm + 2),
                    boxShadow: [
                      BoxShadow(
                        color: scheme.primary.withValues(alpha: 0.25),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.check_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ),
              trailing: Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: Spacing.md),
                    child: SyncStatusIcon(
                      onOpenSettings: () => _select(ShellTab.settings),
                    ),
                  ),
                ),
              ),
              destinations: [
                for (final (icon, selected, label) in destinations)
                  NavigationRailDestination(
                    icon: Icon(icon),
                    selectedIcon: Icon(selected),
                    label: Text(label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: page),
          ],
        ),
      );
    }
    return AppShortcuts(child: body);
  }
}
