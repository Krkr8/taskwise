import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../data/repositories/list_repository.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/providers.dart';
import '../tasks/labels.dart';
import '../tasks/repeat_editor.dart';
import '../theme/tokens.dart';
import 'item_photo.dart';
import 'list_labels.dart';
import 'lists_skin.dart';
import 'rating_stars.dart';

/// One item of a list: its rating, progress, seasons and episodes, the
/// continuing schedule and the rest of its details, laid out for its list's
/// type.
class ItemPage extends ConsumerStatefulWidget {
  const ItemPage({super.key, required this.itemId});

  final String itemId;

  @override
  ConsumerState<ItemPage> createState() => _ItemPageState();
}

class _ItemPageState extends ConsumerState<ItemPage> {
  /// Text fields saved a moment after typing stops.
  final _fields = <String, TextEditingController>{};
  Timer? _saveTimer;
  ListItem? _pending;
  bool _deleting = false;

  ListRepository get _repo => ref.read(listRepositoryProvider);

  @override
  void dispose() {
    _flush();
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _save(ListItem item) => _repo.saveItem(item);

  /// Saves text edits after a short pause, so typing writes one record.
  void _saveSoon(ListItem item) {
    _pending = item;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), _flush);
  }

  void _flush() {
    _saveTimer?.cancel();
    final pending = _pending;
    _pending = null;
    if (pending != null && !_deleting) _repo.saveItem(pending);
  }

  /// The item with the unsaved text edits on top.
  ListItem _current(ListItem item) => _pending ?? item;

  TextEditingController _field(String key, String text) =>
      _fields.putIfAbsent(key, () => TextEditingController(text: text));

  LocalDate get _today => LocalDate.fromDateTime(ref.read(clockProvider)());

  Future<void> _delete(ListItem item) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    _deleting = true;
    _saveTimer?.cancel();
    _pending = null;
    final repo = _repo;
    final at = await repo.deleteItem(item.id);
    if (mounted) Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.listsItemDeleted),
        action: SnackBarAction(
          label: l10n.undo,
          onPressed: () => repo.restoreItem(item.id, at),
        ),
      ),
    );
  }

  Future<void> _startWatching(ListItem item, List<TaskList> lists) async {
    final l10n = context.l10n;
    final targets = [
      for (final list in lists)
        if (list.type == ListType.series ||
            list.type == ListType.anime ||
            list.type == ListType.films)
          list,
    ];
    final target = await showDialog<TaskList>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(l10n.listsStartWatchingWhere),
        children: [
          if (targets.isEmpty)
            Padding(
              padding: const EdgeInsets.all(Spacing.lg),
              child: Text(l10n.listsNoWatchLists),
            ),
          for (final list in targets)
            ListTile(
              leading: Icon(listTypeIcon(list.type)),
              title: Text(list.name),
              subtitle: Text(l10n.listTypeName(list.type)),
              onTap: () => Navigator.of(dialogContext).pop(list),
            ),
        ],
      ),
    );
    if (target == null) return;
    _flush();
    await _repo.startWatching(item.id, target.id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final skin = ListsSkinScope.of(context);
    final stored = ref.watch(listItemProvider(widget.itemId)).value;
    final lists = ref.watch(listsProvider).value ?? const <TaskList>[];
    final width = MediaQuery.sizeOf(context).width;
    if (stored == null) return Scaffold(appBar: AppBar());
    final item = _current(stored);
    final type =
        lists.where((l) => l.id == item.listId).firstOrNull?.type ??
        ListType.custom;
    final parts =
        ref.watch(listPartsProvider(widget.itemId)).value ?? const <ListPart>[];

    final children = <Widget>[
      // --------------------------------------------------------- photo
      ItemPhotoPanel(item: item, beforeChange: _flush),
      // ------------------------------------------------- rating & status
      skin.panel(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (type == ListType.custom)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.listsDone),
                value: item.done,
                onChanged: (done) => _save(item.copyWith(done: done ?? false)),
              ),
            Text(
              l10n.listsRating,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: Spacing.xs),
            RatingStars(
              key: const ValueKey('item-rating'),
              value: item.rating,
              semanticLabel: l10n.listsRating,
              valueLabel: l10n.listsRatingStars,
              onChanged: (rating) => _save(item.copyWith(rating: () => rating)),
            ),
            if (statusesFor(type).isNotEmpty) ...[
              const SizedBox(height: Spacing.md),
              DropdownButtonFormField<ItemStatus>(
                initialValue: item.status,
                decoration: InputDecoration(labelText: l10n.listsStatus),
                items: [
                  for (final status in statusesFor(type))
                    DropdownMenuItem(
                      value: status,
                      child: Text(l10n.statusName(status)),
                    ),
                ],
                onChanged: (status) {
                  if (status != null) _save(item.copyWith(status: status));
                },
              ),
            ],
          ],
        ),
      ),
      // ------------------------------------------------------ progress
      if (type.hasEpisodes) ...[
        const SizedBox(height: Spacing.md),
        skin.panel(
          context,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.season == null
                    ? l10n.statusName(item.status)
                    : l10n.listsProgress(item.season!, item.episode ?? 0),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: Spacing.md),
              Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.sm,
                children: [
                  FilledButton(
                    onPressed: () {
                      _flush();
                      _repo.addEpisode(item.id);
                    },
                    child: Text(l10n.listsPlusOne),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      _flush();
                      _repo.nextSeason(item.id);
                    },
                    child: Text(l10n.listsNextSeason),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.md),
        _ContinuingPanel(
          item: item,
          today: _today,
          onChanged: (schedule) {
            _flush();
            _save(item.copyWith(schedule: () => schedule));
          },
        ),
        skin.sectionHeader(context, l10n.listsSeasons),
        _SeasonsPanel(item: item, parts: parts),
      ],
      // ---------------------------------------------- films, watch later
      if (type == ListType.films) ...[
        const SizedBox(height: Spacing.md),
        skin.panel(
          context,
          child: Column(
            children: [
              _DateTile(
                label: l10n.listsWatchedOn,
                value: item.watchedOn,
                onChanged: (day) => _save(item.copyWith(watchedOn: () => day)),
              ),
              _Counter(
                label: l10n.listsRewatches,
                value: item.rewatchCount,
                onChanged: (n) => _save(item.copyWith(rewatchCount: n)),
              ),
            ],
          ),
        ),
      ],
      if (type == ListType.watchLater) ...[
        const SizedBox(height: Spacing.md),
        skin.panel(
          context,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<Priority>(
                initialValue: item.priority,
                decoration: InputDecoration(labelText: l10n.priority),
                items: [
                  for (final p in Priority.values)
                    DropdownMenuItem(
                      value: p,
                      child: Text(l10n.priorityName(p)),
                    ),
                ],
                onChanged: (p) {
                  if (p != null) _save(item.copyWith(priority: p));
                },
              ),
              const SizedBox(height: Spacing.md),
              FilledButton.icon(
                onPressed: () => _startWatching(item, lists),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(l10n.listsStartWatching),
              ),
            ],
          ),
        ),
      ],
      // -------------------------------------------------- more details
      const SizedBox(height: Spacing.md),
      skin.panel(
        context,
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          shape: const Border(),
          collapsedShape: const Border(),
          title: Text(l10n.listsMoreDetails),
          initiallyExpanded: width >= Breakpoints.listDetail,
          childrenPadding: const EdgeInsets.only(bottom: Spacing.md),
          children: _details(l10n, item, type),
        ),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(item.title),
        actions: [
          IconButton(
            tooltip: l10n.listsFavourite,
            isSelected: item.favourite,
            icon: const Icon(Icons.favorite_border),
            selectedIcon: const Icon(Icons.favorite),
            onPressed: () => _save(item.copyWith(favourite: !item.favourite)),
          ),
          IconButton(
            tooltip: l10n.delete,
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(item),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: centeredPadding(
            width,
            const EdgeInsets.fromLTRB(
              Spacing.md,
              Spacing.md,
              Spacing.md,
              Spacing.xl,
            ),
          ),
          children: children,
        ),
      ),
    );
  }

  List<Widget> _details(AppLocalizations l10n, ListItem item, ListType type) {
    Widget text(
      String key,
      String label,
      String value,
      ListItem Function(ListItem item, String text) apply, {
      int maxLines = 1,
      TextInputType? keyboard,
    }) => Padding(
      padding: const EdgeInsets.only(top: Spacing.sm),
      child: TextField(
        controller: _field(key, value),
        maxLines: maxLines,
        minLines: 1,
        keyboardType: keyboard,
        inputFormatters: keyboard == TextInputType.number
            ? [FilteringTextInputFormatter.digitsOnly]
            : null,
        textCapitalization: keyboard == null
            ? TextCapitalization.sentences
            : TextCapitalization.none,
        decoration: InputDecoration(labelText: label),
        onChanged: (text) => _saveSoon(apply(_current(item), text)),
      ),
    );

    final watchable = type != ListType.custom;
    return [
      text(
        'title',
        l10n.listsName,
        item.title,
        (i, t) => t.trim().isEmpty ? i : i.copyWith(title: t.trim()),
      ),
      if (watchable) ...[
        text(
          'where',
          l10n.listsWhereToWatch,
          item.whereToWatch,
          (i, t) => i.copyWith(whereToWatch: t.trim()),
        ),
        text(
          'by',
          l10n.listsRecommendedBy,
          item.recommendedBy,
          (i, t) => i.copyWith(recommendedBy: t.trim()),
        ),
        text(
          'length',
          l10n.listsLength,
          item.lengthMinutes?.toString() ?? '',
          (i, t) => i.copyWith(lengthMinutes: () => int.tryParse(t)),
          keyboard: TextInputType.number,
        ),
      ],
      if (type == ListType.films) ...[
        text(
          'collection',
          l10n.listsCollection,
          item.collection,
          (i, t) => i.copyWith(collection: t.trim()),
        ),
        text(
          'part',
          l10n.listsPart,
          item.part?.toString() ?? '',
          (i, t) => i.copyWith(part: () => int.tryParse(t)),
          keyboard: TextInputType.number,
        ),
      ],
      if (type.hasEpisodes)
        _Counter(
          label: l10n.listsRewatches,
          value: item.rewatchCount,
          onChanged: (n) {
            _flush();
            _save(_current(item).copyWith(rewatchCount: n));
          },
        ),
      text(
        'notes',
        l10n.listsNotes,
        item.notes,
        (i, t) => i.copyWith(notes: t),
        maxLines: 6,
      ),
    ];
  }
}

/// "Continuing series": the day, time and repeat of new episodes, and
/// whether to be reminded.
class _ContinuingPanel extends ConsumerWidget {
  const _ContinuingPanel({
    required this.item,
    required this.today,
    required this.onChanged,
  });

  final ListItem item;
  final LocalDate today;
  final ValueChanged<ContinuingSchedule?> onChanged;

  static const _defaultMinutes = 20 * 60;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final skin = ListsSkinScope.of(context);
    final schedule = item.schedule;
    final rule = RecurrenceRule.tryParse(schedule?.rule);
    final next = rule?.nextAfter(today.addDays(-1));

    Future<void> pickRepeat() async {
      final choice = await showRepeatPicker(
        context,
        anchor: next ?? today,
        current: schedule!.rule,
        weekStart: ref.read(appSettingsProvider).weekStart,
      );
      final picked = choice?.rule;
      if (picked != null) onChanged(schedule.copyWith(rule: picked));
    }

    Future<void> pickDay() async {
      final day = await showDatePicker(
        context: context,
        initialDate: (next ?? today).atLocalTime(),
        firstDate: today.addDays(-365).atLocalTime(),
        lastDate: today.addDays(3650).atLocalTime(),
      );
      if (day == null || rule == null) return;
      final start = LocalDate.fromDateTime(day);
      // A preset ("weekly on Friday") moves with the day; a custom rule
      // keeps its own days.
      final presets = repeatPresets(rule.start);
      final preset = presets.where((p) => p.rule == rule).firstOrNull;
      final moved = preset == null
          ? rule.withStart(start)
          : repeatPresets(start).firstWhere((p) => p.kind == preset.kind).rule;
      onChanged(schedule!.copyWith(rule: moved.toString()));
    }

    Future<void> pickTime() async {
      final minutes = schedule!.minutes;
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
      );
      if (time == null) return;
      onChanged(schedule.copyWith(minutes: time.hour * 60 + time.minute));
    }

    return skin.panel(
      context,
      child: Column(
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.listsContinuing),
            subtitle: Text(l10n.listsContinuingHelp),
            value: schedule != null,
            onChanged: (on) {
              if (!on) return onChanged(null);
              final weekly = repeatPresets(today)
                  .firstWhere((p) => p.kind == RepeatPresetKind.weekly)
                  .rule;
              onChanged(
                ContinuingSchedule(
                  rule: weekly.toString(),
                  minutes: _defaultMinutes,
                ),
              );
            },
          ),
          if (schedule != null) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(l10n.listsNextEpisode),
              subtitle: next == null
                  ? null
                  : Text(
                      DateFormat.yMMMEd(l10n.localeName)
                          .format(next.atLocalTime()),
                    ),
              onTap: pickDay,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule),
              title: Text(
                TimeOfDay(
                  hour: schedule.minutes ~/ 60,
                  minute: schedule.minutes % 60,
                ).format(context),
              ),
              onTap: pickTime,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.repeat),
              title: Text(rule == null ? '' : l10n.repeatSummary(rule)),
              onTap: pickRepeat,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.notifications_outlined),
              title: Text(l10n.listsRemindMe),
              value: schedule.remind,
              onChanged: (on) => onChanged(schedule.copyWith(remind: on)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Seasons with their ratings, and the rated episodes under each.
class _SeasonsPanel extends ConsumerWidget {
  const _SeasonsPanel({required this.item, required this.parts});

  final ListItem item;
  final List<ListPart> parts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final skin = ListsSkinScope.of(context);
    final repo = ref.read(listRepositoryProvider);
    final seasons = <int>{for (final p in parts) p.season}.toList()..sort();
    ListPart? seasonPart(int n) =>
        parts.where((p) => p.season == n && p.episode == null).firstOrNull;
    List<ListPart> episodes(int n) =>
        parts.where((p) => p.season == n && p.episode != null).toList()
          ..sort((a, b) => a.episode!.compareTo(b.episode!));

    Future<void> rateEpisode({ListPart? existing}) async {
      final choices = {...seasons, item.season ?? 1}.toList()..sort();
      final result = await showDialog<_EpisodeRating>(
        context: context,
        builder: (_) => _EpisodeDialog(
          seasons: choices,
          season: existing?.season ?? item.season ?? choices.last,
          existing: existing,
        ),
      );
      if (result == null) return;
      if (result.rating == null && result.notes.trim().isEmpty) {
        // Episodes are kept only while rated or noted.
        if (existing != null) await repo.deletePart(existing.id);
        if (result.episode != existing?.episode) {
          final other = parts
              .where(
                (p) => p.season == result.season && p.episode == result.episode,
              )
              .firstOrNull;
          if (other != null) await repo.deletePart(other.id);
        }
        return;
      }
      if (existing != null &&
          (existing.season != result.season ||
              existing.episode != result.episode)) {
        await repo.deletePart(existing.id);
      }
      await repo.savePart(
        item.id,
        season: result.season,
        episode: result.episode,
        rating: () => result.rating,
        notes: result.notes,
      );
    }

    return skin.panel(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final n in seasons) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.listsSeason(n),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                RatingStars(
                  key: ValueKey('season-$n-rating'),
                  size: 24,
                  value: seasonPart(n)?.rating,
                  semanticLabel: l10n.listsSeason(n),
                  valueLabel: l10n.listsRatingStars,
                  onChanged: (rating) =>
                      repo.savePart(item.id, season: n, rating: () => rating),
                ),
                PopupMenuButton<void>(
                  key: ValueKey('season-$n-menu'),
                  tooltip: l10n.listsSeasonOptions,
                  itemBuilder: (_) => [
                    PopupMenuItem<void>(
                      onTap: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final at = await repo.deleteSeason(item.id, n);
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(l10n.listsSeasonDeleted),
                            action: SnackBarAction(
                              label: l10n.undo,
                              onPressed: () =>
                                  repo.restoreSeason(item.id, n, at),
                            ),
                          ),
                        );
                      },
                      child: Text(l10n.listsDeleteSeason),
                    ),
                  ],
                ),
              ],
            ),
            for (final episode in episodes(n))
              ListTile(
                dense: true,
                contentPadding: const EdgeInsetsDirectional.only(
                  start: Spacing.md,
                ),
                title: Text(l10n.listsEpisode(episode.episode!)),
                subtitle: episode.notes.isEmpty
                    ? null
                    : Text(
                        episode.notes,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                trailing: episode.rating == null
                    ? null
                    : Text('★ ${RatingStars.starsText(episode.rating!)}'),
                onTap: () => rateEpisode(existing: episode),
              ),
            const Divider(),
          ],
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.sm,
            children: [
              OutlinedButton.icon(
                onPressed: () => repo.savePart(
                  item.id,
                  season: seasons.isEmpty ? 1 : seasons.last + 1,
                ),
                icon: const Icon(Icons.add),
                label: Text(l10n.listsAddSeason),
              ),
              OutlinedButton.icon(
                onPressed: rateEpisode,
                icon: const Icon(Icons.star_half_rounded),
                label: Text(l10n.listsRateEpisode),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

typedef _EpisodeRating = ({int season, int episode, int? rating, String notes});

class _EpisodeDialog extends StatefulWidget {
  const _EpisodeDialog({
    required this.seasons,
    required this.season,
    this.existing,
  });

  final List<int> seasons;
  final int season;
  final ListPart? existing;

  @override
  State<_EpisodeDialog> createState() => _EpisodeDialogState();
}

class _EpisodeDialogState extends State<_EpisodeDialog> {
  late int _season = widget.season;
  late final _episode = TextEditingController(
    text: widget.existing?.episode?.toString() ?? '',
  );
  late final _notes = TextEditingController(text: widget.existing?.notes ?? '');
  late int? _rating = widget.existing?.rating;

  @override
  void dispose() {
    _episode.dispose();
    _notes.dispose();
    super.dispose();
  }

  int? get _number {
    final n = int.tryParse(_episode.text);
    return n != null && n > 0 ? n : null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final number = _number;
    return AlertDialog(
      title: Text(l10n.listsRateEpisode),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.seasons.length > 1)
              DropdownButtonFormField<int>(
                initialValue: _season,
                items: [
                  for (final n in widget.seasons)
                    DropdownMenuItem(
                      value: n,
                      child: Text(l10n.listsSeason(n)),
                    ),
                ],
                onChanged: (n) => setState(() => _season = n ?? _season),
              ),
            TextField(
              controller: _episode,
              autofocus: widget.existing == null,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(labelText: l10n.listsEpisodeNumber),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: Spacing.md),
            RatingStars(
              key: const ValueKey('episode-dialog-rating'),
              value: _rating,
              semanticLabel: l10n.listsRating,
              valueLabel: l10n.listsRatingStars,
              onChanged: (r) => setState(() => _rating = r),
            ),
            TextField(
              controller: _notes,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l10n.listsNotes),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: number == null
              ? null
              : () => Navigator.of(context).pop((
                  season: _season,
                  episode: number,
                  rating: _rating,
                  notes: _notes.text,
                )),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// A date row that opens a date picker; long press clears it.
class _DateTile extends StatelessWidget {
  const _DateTile({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final LocalDate? value;
  final ValueChanged<LocalDate?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final day = value;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.event_available_outlined),
      title: Text(label),
      subtitle: day == null
          ? null
          : Text(DateFormat.yMMMd(l10n.localeName).format(day.atLocalTime())),
      trailing: day == null
          ? null
          : IconButton(
              tooltip: l10n.listsClearDate,
              icon: const Icon(Icons.close),
              onPressed: () => onChanged(null),
            ),
      onTap: () async {
        final now = DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: day?.atLocalTime() ?? now,
          firstDate: DateTime(1900),
          lastDate: DateTime(now.year + 1, 12, 31),
        );
        if (picked != null) onChanged(LocalDate.fromDateTime(picked));
      },
    );
  }
}

/// A number with − and + buttons.
class _Counter extends StatelessWidget {
  const _Counter({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: l10n.listsDecrease,
            icon: const Icon(Icons.remove),
            onPressed: value > 0 ? () => onChanged(value - 1) : null,
          ),
          Text('$value', style: Theme.of(context).textTheme.titleMedium),
          IconButton(
            tooltip: l10n.listsIncrease,
            icon: const Icon(Icons.add),
            onPressed: () => onChanged(value + 1),
          ),
        ],
      ),
    );
  }
}
