import 'package:flutter/material.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../l10n/app_localizations.dart';

/// Names and icons for the Lists screens.
extension ListLabels on AppLocalizations {
  String listTypeName(ListType type) => switch (type) {
    ListType.series => listTypeSeries,
    ListType.anime => listTypeAnime,
    ListType.films => listTypeFilms,
    ListType.watchLater => listTypeWatchLater,
    ListType.custom => listTypeCustom,
  };

  String statusName(ItemStatus status) => switch (status) {
    ItemStatus.planned => listsStatusPlanned,
    ItemStatus.watching => listsStatusWatching,
    ItemStatus.completed => listsStatusCompleted,
    ItemStatus.onHold => listsStatusOnHold,
    ItemStatus.dropped => listsStatusDropped,
  };

  /// "S2 · E5", or the status before the first episode.
  String itemSubtitle(ListItem item, ListType type) {
    if (type == ListType.custom) return '';
    if (type.hasEpisodes && item.season != null) {
      return listsProgress(item.season!, item.episode ?? 0);
    }
    if (type == ListType.films && item.collection.isNotEmpty) {
      return item.part == null
          ? item.collection
          : '${item.collection} ${item.part}';
    }
    return statusName(item.status);
  }

  String ratingLabel(String stars) => listsRatingStars(stars);
}

IconData listTypeIcon(ListType type) => switch (type) {
  ListType.series => Icons.live_tv_rounded,
  ListType.anime => Icons.auto_awesome_rounded,
  ListType.films => Icons.movie_rounded,
  ListType.watchLater => Icons.bookmark_rounded,
  ListType.custom => Icons.checklist_rounded,
};

/// The statuses a list of [type] offers (none for a checklist).
List<ItemStatus> statusesFor(ListType type) =>
    type == ListType.custom ? const [] : ItemStatus.values;
