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
import '../tasks/note_links.dart';
import '../tasks/repeat_editor.dart';
import '../theme/tokens.dart';
import 'item_photo.dart';
import 'lessons/lesson_labels.dart';
import 'list_labels.dart';
import 'lists_skin.dart';
import 'rating_stars.dart';
import 'text_prompt.dart';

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

  Future<void> _startWatching(ListItem item) async {
    final l10n = context.l10n;
    final kind =
        item.kind ??
        await showDialog<ListType>(
          context: context,
          builder: (dialogContext) => SimpleDialog(
            title: Text(l10n.listsStartWatchingAs),
            children: [
              for (final type in titleTypes)
                ListTile(
                  leading: Icon(listTypeIcon(type)),
                  title: Text(l10n.listTypeName(type)),
                  onTap: () => Navigator.of(dialogContext).pop(type),
                ),
            ],
          ),
        );
    if (kind == null) return;
    _flush();
    await _repo.startWatching(item.id, kind);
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
        ListType.watchLater;
    final parts =
        ref.watch(listPartsProvider(widget.itemId)).value ?? const <ListPart>[];

    final children = <Widget>[
      // --------------------------------------------------------- photo
      ItemPhotoPanel(item: item, beforeChange: _flush),
      // ------------------------------------------------- rating & status
      if (type.isTitle)
        skin.panel(
          context,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
                onChanged: (rating) =>
                    _save(item.copyWith(rating: () => rating)),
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
                    if (status == null) return;
                    _flush();
                    // Completed also ticks every episode.
                    _repo.setStatus(item.id, status);
                  },
                ),
              ],
            ],
          ),
        ),
      // ------------------------------------------------------ episodes
      if (type.hasEpisodes) ...[
        const SizedBox(height: Spacing.md),
        _EpisodesPanel(item: item, parts: parts, beforeChange: _flush),
        const SizedBox(height: Spacing.md),
        _ContinuingPanel(
          item: item,
          today: _today,
          onChanged: (schedule) {
            _flush();
            _save(item.copyWith(schedule: () => schedule));
          },
        ),
      ],
      // ---------------------------------------------- films, watch later
      if (type == ListType.films) ...[
        const SizedBox(height: Spacing.md),
        _EpisodesPanel(
          item: item,
          parts: parts,
          beforeChange: _flush,
          film: true,
        ),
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
      if (type.isWatchLater) ...[
        skin.panel(
          context,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.listsKind,
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: Spacing.sm),
              Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.sm,
                children: [
                  for (final kind in titleTypes)
                    ChoiceChip(
                      key: ValueKey('kind-${kind.name}'),
                      avatar: Icon(listTypeIcon(kind), size: 18),
                      label: Text(l10n.listTypeName(kind)),
                      selected: item.kind == kind,
                      onSelected: (on) {
                        _flush();
                        _save(item.copyWith(kind: () => on ? kind : null));
                      },
                    ),
                ],
              ),
              const SizedBox(height: Spacing.md),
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
                key: const ValueKey('start-watching'),
                onPressed: () => _startWatching(item),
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

    return [
      text(
        'title',
        l10n.listsName,
        item.title,
        (i, t) => t.trim().isEmpty ? i : i.copyWith(title: t.trim()),
      ),
      ...[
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
        if (type.isTitle)
          text(
            'length',
            l10n.listsLength,
            item.lengthMinutes?.toString() ?? '',
            (i, t) => i.copyWith(lengthMinutes: () => int.tryParse(t)),
            keyboard: TextInputType.number,
          ),
      ],
      // Since 2.0.0 a film's parts are listed on its page; the old
      // collection fields stay only where they were filled in.
      if (type == ListType.films &&
          (item.collection.isNotEmpty || item.part != null)) ...[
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
      TextLinks(item.notes),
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

/// The three kinds a title (and a watch-later entry) can be.
const titleTypes = [ListType.anime, ListType.series, ListType.films];

/// "★ 4.5" for a mean rating on the 1 to 10 scale.
String averageStars(AppLocalizations l10n, double mean) =>
    '★ ${l10n.number(mean / 2)}';

/// A series' or an anime's episodes, one season at a time: a tick (ticking
/// episode 7 ticks 1 to 6 too) and stars on each, "Mark season watched",
/// and the season's and the show's average episode rating. The number of
/// seasons and of the season's episodes are chips that edit them.
///
/// With [film], a film's parts: the episodes of its one season, listed only
/// when there's more than one.
class _EpisodesPanel extends ConsumerStatefulWidget {
  const _EpisodesPanel({
    required this.item,
    required this.parts,
    required this.beforeChange,
    this.film = false,
  });

  final ListItem item;
  final List<ListPart> parts;
  final bool film;

  /// Saves the page's unsaved edits first.
  final VoidCallback beforeChange;

  @override
  ConsumerState<_EpisodesPanel> createState() => _EpisodesPanelState();
}

class _EpisodesPanelState extends ConsumerState<_EpisodesPanel> {
  int? _season;
  final _count = TextEditingController();

  @override
  void dispose() {
    _count.dispose();
    super.dispose();
  }

  ListRepository get _repo => ref.read(listRepositoryProvider);

  List<int> get _seasons => widget.film
      ? const [1]
      : (<int>{
          for (final p in widget.parts)
            if (p.kind == PartKind.season) p.season,
          ?widget.item.season,
        }.toList()..sort());

  ListPart? _seasonPart(int n) => widget.parts
      .where((p) => p.season == n && p.kind == PartKind.season)
      .firstOrNull;

  Future<int?> _askCount({
    int? current,
    required String title,
    String? label,
    Key fieldKey = const ValueKey('episode-count-dialog'),
    int max = 2000,
  }) async {
    final text = await showTextPrompt(
      context,
      title: title,
      label: label ?? context.l10n.listsEpisodeCount,
      fieldKey: fieldKey,
      initial: current?.toString() ?? '',
      number: true,
      max: max,
    );
    return text == null ? null : int.tryParse(text);
  }

  Future<void> _changeEpisodeCount(int season, int? count) async {
    final l10n = context.l10n;
    final n = widget.film
        ? await _askCount(
            current: count ?? 1,
            title: l10n.listsPartsCount,
            label: l10n.listsPartsCount,
            fieldKey: const ValueKey('part-count-dialog'),
            max: 100,
          )
        : await _askCount(current: count, title: l10n.listsSeason(season));
    if (n == null) return;
    widget.beforeChange();
    await _repo.setEpisodeCount(widget.item.id, season, n);
  }

  /// Asks for the number of seasons: more adds seasons, fewer deletes the
  /// last ones (with Undo).
  Future<void> _changeSeasonCount(int current) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final n = await _askCount(
      current: current,
      title: l10n.listsSeasons,
      label: l10n.listsSeasons,
      fieldKey: const ValueKey('season-count-dialog'),
      max: 100,
    );
    if (n == null || n == current) return;
    widget.beforeChange();
    final repo = _repo;
    final itemId = widget.item.id;
    final change = await repo.setSeasonCount(itemId, n);
    if (change.removed.isEmpty) return;
    if (mounted) setState(() => _season = null);
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.listsSeasonsRemoved),
        action: SnackBarAction(
          label: l10n.undo,
          onPressed: () => repo.undoSeasonCount(itemId, change),
        ),
      ),
    );
  }

  Future<void> _addSeason() async {
    final l10n = context.l10n;
    final seasons = _seasons;
    final n = seasons.isEmpty ? 1 : seasons.last + 1;
    final count = await _askCount(title: l10n.listsSeason(n));
    if (count == null) return;
    widget.beforeChange();
    await _repo.addSeason(widget.item.id, n, episodeCount: count);
    if (mounted) setState(() => _season = n);
  }

  Future<void> _deleteSeason(int n) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final repo = _repo;
    final at = await repo.deleteSeason(widget.item.id, n);
    if (mounted) setState(() => _season = null);
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.listsSeasonDeleted),
        action: SnackBarAction(
          label: l10n.undo,
          onPressed: () => repo.restoreSeason(widget.item.id, n, at),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final skin = ListsSkinScope.of(context);
    final theme = Theme.of(context);
    final item = widget.item;
    final seasons = _seasons;
    final showAverage = averageEpisodeRating(widget.parts);

    if (seasons.isEmpty) {
      return skin.panel(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.listsEpisodes, style: theme.textTheme.titleMedium),
            const SizedBox(height: Spacing.sm),
            Text(l10n.listsNoSeasons),
            const SizedBox(height: Spacing.md),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.icon(
                key: const ValueKey('add-season'),
                onPressed: _addSeason,
                icon: const Icon(Icons.add),
                label: Text(l10n.listsAddSeason),
              ),
            ),
          ],
        ),
      );
    }

    final season = seasons.contains(_season)
        ? _season!
        : seasons.contains(item.season)
        ? item.season!
        : seasons.first;
    final at = seasons.indexOf(season);
    final count = _seasonPart(season)?.episodeCount;
    final ratings = {
      for (final p in widget.parts)
        if (p.season == season && p.episode != null && p.rating != null)
          p.episode!: p.rating!,
    };
    final seasonAverage = averageEpisodeRating(widget.parts, season: season);
    final allWatched =
        count != null && count > 0 && episodeWatched(item, season, count);
    // A film of one part has nothing to list: its rating is the film's.
    final listed = count != null && (!widget.film || count > 1);

    return skin.panel(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.film ? l10n.listsParts : l10n.listsEpisodes,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (!widget.film)
                PopupMenuButton<void>(
                  key: ValueKey('season-$season-menu'),
                  tooltip: l10n.listsSeasonOptions,
                  itemBuilder: (_) => [
                    PopupMenuItem<void>(
                      onTap: () async {
                        final n = await _askCount(
                          current: count,
                          title: l10n.listsSeason(season),
                        );
                        if (n == null) return;
                        widget.beforeChange();
                        await _repo.setEpisodeCount(item.id, season, n);
                      },
                      child: Text(l10n.listsSetEpisodeCount),
                    ),
                    PopupMenuItem<void>(
                      onTap: () => _deleteSeason(season),
                      child: Text(l10n.listsDeleteSeason),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: Spacing.xs),
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.xs,
            children: [
              if (widget.film)
                ActionChip(
                  key: const ValueKey('part-count'),
                  avatar: const Icon(Icons.edit_outlined, size: 16),
                  label: Text(l10n.listsPartsChip(count ?? 1)),
                  onPressed: () => _changeEpisodeCount(season, count),
                )
              else ...[
                ActionChip(
                  key: const ValueKey('season-count'),
                  avatar: const Icon(Icons.edit_outlined, size: 16),
                  label: Text(l10n.listsSeasonsChip(seasons.length)),
                  onPressed: () => _changeSeasonCount(seasons.length),
                ),
                if (count != null)
                  ActionChip(
                    key: const ValueKey('episode-count'),
                    avatar: const Icon(Icons.edit_outlined, size: 16),
                    label: Text(l10n.listsEpisodesChip(count)),
                    onPressed: () => _changeEpisodeCount(season, count),
                  ),
              ],
            ],
          ),
          if (!widget.film)
            Row(
              children: [
                IconButton(
                  key: const ValueKey('season-prev'),
                  tooltip: l10n.listsPreviousSeason,
                  onPressed: at > 0
                      ? () => setState(() => _season = seasons[at - 1])
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    l10n.listsSeason(season),
                    key: const ValueKey('season-title'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  key: const ValueKey('season-next'),
                  tooltip: l10n.listsNextSeason,
                  onPressed: at < seasons.length - 1
                      ? () => setState(() => _season = seasons[at + 1])
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          if (widget.film && listed && seasonAverage != null)
            Padding(
              padding: const EdgeInsets.only(top: Spacing.sm),
              child: Text(
                averageStars(l10n, seasonAverage),
                key: const ValueKey('episode-averages'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else if (!widget.film &&
              (seasonAverage != null || showAverage != null))
            Padding(
              padding: const EdgeInsets.only(bottom: Spacing.sm),
              child: Text(
                [
                  if (seasonAverage != null)
                    l10n.listsSeasonAverage(averageStars(l10n, seasonAverage)),
                  if (showAverage != null && seasons.length > 1)
                    l10n.listsShowAverage(averageStars(l10n, showAverage)),
                ].join(' · '),
                key: const ValueKey('episode-averages'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (count == null && !widget.film)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('episode-count-field'),
                      controller: _count,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: l10n.listsEpisodeCountOf(season),
                      ),
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                  FilledButton(
                    onPressed: () {
                      final n = int.tryParse(_count.text);
                      if (n == null || n <= 0 || n > 2000) return;
                      _count.clear();
                      widget.beforeChange();
                      _repo.setEpisodeCount(item.id, season, n);
                    },
                    child: Text(l10n.save),
                  ),
                ],
              ),
            )
          else if (listed)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: ListView.builder(
                key: ValueKey('episodes-$season'),
                shrinkWrap: true,
                itemCount: count,
                itemBuilder: (context, i) {
                  final n = i + 1;
                  final watched = episodeWatched(item, season, n);
                  return Row(
                    key: ValueKey('episode-$n'),
                    children: [
                      SizedBox(
                        width: 36,
                        child: Text(
                          '$n',
                          textAlign: TextAlign.end,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      Checkbox(
                        key: ValueKey('episode-$n-tick'),
                        value: watched,
                        semanticLabel: widget.film
                            ? l10n.listsPartWatched(n)
                            : l10n.listsEpisodeWatched(n),
                        onChanged: (_) {
                          widget.beforeChange();
                          _repo.tickEpisode(item.id, season, n);
                        },
                      ),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: RatingStars(
                            key: ValueKey('episode-$n-rating'),
                            size: 22,
                            value: ratings[n],
                            semanticLabel: widget.film
                                ? l10n.listsPartNumber(n)
                                : l10n.listsEpisode(n),
                            valueLabel: l10n.listsRatingStars,
                            onChanged: (rating) =>
                                _repo.rateEpisode(item.id, season, n, rating),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          if (widget.film && listed) ...[
            const SizedBox(height: Spacing.sm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                key: const ValueKey('mark-all'),
                onPressed: allWatched
                    ? null
                    : () {
                        widget.beforeChange();
                        _repo.markSeasonWatched(item.id, season);
                      },
                icon: const Icon(Icons.done_all_rounded),
                label: Text(
                  allWatched ? l10n.listsAllWatched : l10n.listsMarkAllWatched,
                ),
              ),
            ),
          ],
          if (!widget.film) ...[
            const SizedBox(height: Spacing.sm),
            Wrap(
              spacing: Spacing.sm,
              runSpacing: Spacing.sm,
              children: [
                FilledButton.tonalIcon(
                  key: const ValueKey('mark-season'),
                  onPressed: count == null || allWatched
                      ? null
                      : () {
                          widget.beforeChange();
                          _repo.markSeasonWatched(item.id, season);
                        },
                  icon: const Icon(Icons.done_all_rounded),
                  label: Text(
                    allWatched
                        ? l10n.listsSeasonWatched
                        : l10n.listsMarkSeasonWatched,
                  ),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('add-season'),
                  onPressed: _addSeason,
                  icon: const Icon(Icons.add),
                  label: Text(l10n.listsAddSeason),
                ),
              ],
            ),
          ],
        ],
      ),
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
