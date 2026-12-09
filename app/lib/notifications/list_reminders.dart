import 'package:taskwise_shared/taskwise_shared.dart';

import '../l10n/app_localizations.dart';

/// Continuing series with their reminder on, as tasks and reminders for the
/// notification planners (their ids are `list:<item id>`; see
/// [listReminderSources]). [items] null: not loaded yet, so none.
({List<Task> tasks, List<Reminder> reminders}) listReminderPlan(
  Iterable<ListItem>? items,
  AppLocalizations l10n,
  DateTime now,
) => listReminderSources(
  items ?? const [],
  today: LocalDate.fromDateTime(now),
  title: (item) => l10n.listsNewEpisode(item.title),
);
