import '../../../shared/settings/about_section.dart';
import '../../../shared/settings/backup_section.dart';
import '../../../shared/settings/design_picker.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../../data/app_settings.dart';
import '../../../../location/location_reminder_sync.dart';
import '../../../../notifications/reminder_scheduler.dart';
import '../../../../state/providers.dart';
import '../common/sheet_piece.dart';
import '../../../shared/location/iphone_shortcut_guide_page.dart';
import '../../../shared/location/location_permission.dart';
import '../../../shared/tasks/labels.dart';
import '../../../shared/theme/tokens.dart' show centeredPadding;
import '../theme/tokens.dart';
import '../../../shared/settings/categories_page.dart';
import '../../../shared/settings/location_debug_page.dart';
import '../../../shared/settings/places_page.dart';
import '../../../shared/settings/sync_section.dart';
import '../../../shared/settings/web_notifications_section.dart';
import '../../../../platform/app_target.dart';
import '../../../../platform/web_shell.dart';

/// Settings destination: appearance, date & time, notifications,
/// background (desktop) and categories.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final settings = ref.watch(appSettingsProvider);
    final repo = ref.read(settingsRepositoryProvider);
    final isDesktop = appTarget.isDesktop;
    // The Settings tab shows the effective language even before one is saved.
    final language =
        settings.language ??
        (Localizations.localeOf(context).languageCode == 'ar'
            ? AppLanguage.ar
            : AppLanguage.en);

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, box) => ListView(
          padding: centeredPadding(
            box.maxWidth,
            const EdgeInsets.fromLTRB(
              Spacing.lg,
              Spacing.xl,
              Spacing.lg,
              Spacing.xxl,
            ),
          ),
          children: _grouped([
            Padding(
              padding: const EdgeInsetsDirectional.only(start: Spacing.sm),
              child: Text(
                l10n.navSettings,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            _Section(l10n.settingsSync),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: Spacing.sm),
              child: SyncSection(),
            ),
            _Section(l10n.settingsAppearance),
            _Setting(label: l10n.settingsDesign, child: const DesignPicker()),
            _Setting(
              label: l10n.theme,
              child: SegmentedButton<ThemePreference>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: ThemePreference.system,
                    label: Text(l10n.themeSystem),
                    icon: const Icon(Icons.brightness_auto_outlined),
                  ),
                  ButtonSegment(
                    value: ThemePreference.light,
                    label: Text(l10n.themeLight),
                    icon: const Icon(Icons.light_mode_outlined),
                  ),
                  ButtonSegment(
                    value: ThemePreference.dark,
                    label: Text(l10n.themeDark),
                    icon: const Icon(Icons.dark_mode_outlined),
                  ),
                ],
                selected: {settings.theme},
                onSelectionChanged: (s) => repo.setTheme(s.single),
              ),
            ),
            _Setting(
              label: l10n.language,
              child: SegmentedButton<AppLanguage>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: AppLanguage.en,
                    label: Text(l10n.languageEnglish),
                  ),
                  ButtonSegment(
                    value: AppLanguage.ar,
                    label: Text(l10n.languageArabic),
                  ),
                ],
                selected: {language},
                onSelectionChanged: (s) => repo.setLanguage(s.single),
              ),
            ),
            _Section(l10n.settingsDateTime),
            _Setting(
              label: l10n.weekStartsOn,
              child: SegmentedButton<WeekStart>(
                showSelectedIcon: false,
                segments: [
                  for (final w in WeekStart.values)
                    ButtonSegment(value: w, label: Text(l10n.weekStartName(w))),
                ],
                selected: {settings.weekStart},
                onSelectionChanged: (s) => repo.setWeekStart(s.single),
              ),
            ),
            _Setting(
              label: l10n.timeFormat,
              child: SegmentedButton<TimeFormat>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: TimeFormat.h12,
                    label: Text(l10n.timeFormat12),
                  ),
                  ButtonSegment(
                    value: TimeFormat.h24,
                    label: Text(l10n.timeFormat24),
                  ),
                ],
                selected: {settings.timeFormat},
                onSelectionChanged: (s) => repo.setTimeFormat(s.single),
              ),
            ),
            _Section(l10n.settingsTasks),
            _Setting(
              label: l10n.taskTapAction,
              scrolls: false,
              child: _ChoiceList<TaskTapAction>(
                value: settings.taskTapAction,
                onChanged: repo.setTaskTapAction,
                choices: [
                  (
                    TaskTapAction.detailsAndSubtasks,
                    l10n.taskTapDetailsAndSubtasks,
                  ),
                  (TaskTapAction.subtasksOnly, l10n.taskTapSubtasksOnly),
                  (TaskTapAction.detailsOnly, l10n.taskTapDetailsOnly),
                ],
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.openNewTaskDetails),
              subtitle: Text(l10n.openNewTaskDetailsHint),
              value: settings.openNewTaskDetails,
              onChanged: repo.setOpenNewTaskDetails,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.settingsShowLessonsInTasks),
              subtitle: Text(l10n.settingsShowLessonsInTasksHelp),
              value: settings.showLessonsInTasks,
              onChanged: repo.setShowLessonsInTasks,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.listsShowTab),
              subtitle: Text(l10n.listsShowTabHelp),
              value: settings.showListsTab,
              onChanged: repo.setShowListsTab,
            ),
            _Section(l10n.settingsNotifications),
            _Setting(
              label: l10n.defaultReminder,
              child: SegmentedButton<DefaultReminder>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: DefaultReminder.none,
                    label: Text(l10n.defaultReminderNone),
                  ),
                  ButtonSegment(
                    value: DefaultReminder.atDueTime,
                    label: Text(l10n.defaultReminderAtDue),
                  ),
                  ButtonSegment(
                    value: DefaultReminder.min15,
                    label: Text(l10n.defaultReminderMin15),
                  ),
                ],
                selected: {settings.defaultReminder},
                onSelectionChanged: (s) => repo.setDefaultReminder(s.single),
              ),
            ),
            _Setting(
              label: l10n.snoozeOptions,
              child: Wrap(
                spacing: Spacing.sm,
                children: [
                  for (final m in AppSettings.snoozeChoices)
                    FilterChip(
                      showCheckmark: false,
                      label: Text(l10n.minutesShort(m)),
                      selected: settings.snoozeMinutes.contains(m),
                      // Keep 1 to 3 selected.
                      onSelected: (on) {
                        final current = settings.snoozeMinutes;
                        if (on && current.length < 3) {
                          repo.setSnoozeMinutes([...current, m]);
                        } else if (!on && current.length > 1) {
                          repo.setSnoozeMinutes([...current]..remove(m));
                        }
                      },
                    ),
                ],
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule),
              title: Text(l10n.allDayReminderTime),
              trailing: Text(
                l10n.clockTime(
                  settings.allDayReminderMinutes,
                  settings.timeFormat,
                ),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              onTap: () async {
                final minutes = settings.allDayReminderMinutes;
                final picked = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay(
                    hour: minutes ~/ 60,
                    minute: minutes % 60,
                  ),
                );
                if (picked != null) {
                  await repo.setAllDayReminderMinutes(
                    picked.hour * 60 + picked.minute,
                  );
                }
              },
            ),
            // The browser: Web Push instead of a test notification.
            if (appTarget.isWeb)
              const WebNotificationsSection()
            else
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: Text(l10n.notifTestButton),
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final sent = await ref
                        .read(reminderSchedulerProvider)
                        .sendTest();
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          sent ? l10n.notifTestSent : l10n.notifTestDenied,
                        ),
                      ),
                    );
                  },
                ),
              ),
            _Section(l10n.settingsLocation),
            // One list item, so the radius shows as soon as the places row
            // scrolls into view.
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.place_outlined),
                  title: Text(l10n.placesTitle),
                  subtitle: Text(l10n.placesSubtitle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const PlacesPage()),
                  ),
                ),
                _Setting(
                  label: l10n.defaultLocationRadius,
                  child: Wrap(
                    spacing: Spacing.sm,
                    children: [
                      for (final m in const [30, 50, 100, 200])
                        ChoiceChip(
                          showCheckmark: false,
                          label: Text(l10n.meters(m)),
                          selected: settings.defaultLocationRadius == m,
                          onSelected: (_) => repo.setDefaultLocationRadius(m),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (ref.watch(webShellProvider).isIos)
              const IphoneShortcutGuideTile(),
            if (!appTarget.isWeb &&
                ref.watch(locationPlatformProvider).supported) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.my_location),
                title: Text(l10n.locPermissionStatus),
                subtitle: Text(
                  locationPermissionLabel(
                    context,
                    ref.watch(locationPermissionProvider),
                  ),
                ),
                trailing: TextButton(
                  onPressed: ref.read(locationPlatformProvider).openSettings,
                  child: Text(l10n.openSettings),
                ),
              ),
              const AndroidBatteryHint(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.bug_report_outlined),
                title: Text(l10n.locDebugTitle),
                subtitle: Text(l10n.locDebugSubtitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const LocationDebugPage(),
                  ),
                ),
              ),
            ],
            if (isDesktop) ...[
              _Section(l10n.settingsBackground),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.keepRunning),
                subtitle: Text(l10n.keepRunningHint),
                value: settings.keepRunningInBackground,
                onChanged: repo.setKeepRunningInBackground,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.startOnLogin),
                value: settings.startOnLogin,
                onChanged: repo.setStartOnLogin,
              ),
              if (appTarget == AppTarget.linux)
                Padding(
                  padding: const EdgeInsets.only(bottom: Spacing.sm),
                  child: Text(
                    l10n.linuxTrayHint,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
            _Section(l10n.settingsOrganize),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.label_outline),
              title: Text(l10n.categories),
              subtitle: Text(l10n.manageCategoriesSubtitle),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const CategoriesPage()),
              ),
            ),
            _Section(l10n.settingsBackup),
            const BackupSection(),
            _Section(l10n.settingsAbout),
            const AboutSection(),
          ]),
        ),
      ),
    );
  }
}

/// Puts everything after each [_Section] heading on its own panel. Each
/// row stays its own list item, so scrolling to one works as usual.
List<Widget> _grouped(List<Widget> children) {
  final out = <Widget>[];
  List<Widget>? group;
  void flush() {
    final rows = group;
    if (rows != null) {
      for (final (i, row) in rows.indexed) {
        out.add(
          SheetPiece(
            first: i == 0,
            last: i == rows.length - 1,
            horizontalPadding: Spacing.lg,
            endPadding: Spacing.sm,
            child: row,
          ),
        );
      }
    }
    group = null;
  }

  for (final child in children) {
    if (child is _Section) {
      flush();
      out.add(child);
      group = [];
    } else if (group != null) {
      group!.add(child);
    } else {
      out.add(child);
    }
  }
  flush();
  return out;
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(
      top: Spacing.xxl,
      bottom: Spacing.sm,
      start: Spacing.sm,
    ),
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

/// A label above a control, wrapping nicely on narrow screens.
/// A short list of exclusive choices in one rounded box, the chosen one
/// tinted and ticked.
class _ChoiceList<T> extends StatelessWidget {
  const _ChoiceList({
    required this.value,
    required this.onChanged,
    required this.choices,
  });

  final T value;
  final ValueChanged<T> onChanged;
  final List<(T, String)> choices;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final line = LapisColors.of(context).line;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Material(
        color: scheme.surfaceContainerLow,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, (choice, label)) in choices.indexed) ...[
              if (i > 0) Divider(height: 1, color: line),
              Semantics(
                button: true,
                selected: choice == value,
                child: InkWell(
                  onTap: () => onChanged(choice),
                  child: Container(
                    color: choice == value ? scheme.primaryContainer : null,
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.lg,
                      vertical: Spacing.md,
                    ),
                    child: Row(
                      children: [
                        Expanded(child: Text(label)),
                        if (choice == value)
                          Icon(Icons.check, size: 18, color: scheme.primary),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Setting extends StatelessWidget {
  const _Setting({
    required this.label,
    required this.child,
    this.scrolls = true,
  });

  final String label;
  final Widget child;

  /// Scrolls sideways when [child] is wider than the screen. Off for a
  /// child that fills the width.
  final bool scrolls;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: Spacing.sm),
        if (scrolls)
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: child)
        else
          child,
      ],
    ),
  );
}
