import '../models/list_item.dart';
import '../models/list_part.dart';

/// A series' progress: the season being watched and the last episode seen
/// in it (`ListItem.season`, `ListItem.episode`).
typedef Progress = ({int season, int episode});

/// Whether [episode] of [season] is watched: it's at or before the item's
/// progress (every episode of an earlier season counts).
bool episodeWatched(ListItem item, int season, int episode) {
  final at = item.season;
  if (at == null) return false;
  return season < at || (season == at && episode <= (item.episode ?? 0));
}

/// The progress after tapping the tick of [episode] in [season]: an
/// unwatched one is watched with everything before it; a watched one is
/// unwatched with everything after it.
Progress progressAfterTick(ListItem item, int season, int episode) =>
    episodeWatched(item, season, episode)
    ? (season: season, episode: episode - 1)
    : (season: season, episode: episode);

/// The progress after "Mark season watched" on [season] of [count]
/// episodes; null when it's watched already (or has no episodes).
Progress? progressAfterSeason(ListItem item, int season, int count) {
  if (count <= 0 || episodeWatched(item, season, count)) return null;
  return (season: season, episode: count);
}

/// The progress with every episode watched (the status set to Completed):
/// the last episode of the last season. A last season without an episode
/// count keeps the progress already in it. Null when there are no seasons.
Progress? progressAllWatched(ListItem item, Iterable<ListPart> parts) {
  final counts = <int, int?>{
    for (final p in parts)
      if (!p.deleted && p.kind == PartKind.season) p.season: p.episodeCount,
  };
  final seasons = {...counts.keys, ?item.season};
  if (seasons.isEmpty) return null;
  final last = seasons.reduce((a, b) => a > b ? a : b);
  final here = item.season == last ? item.episode ?? 0 : 0;
  final count = counts[last];
  return (season: last, episode: count == null || count < here ? here : count);
}

/// The mean rating (1 to 10) of the rated episodes of [season], or of the
/// whole show; null when none is rated.
double? averageEpisodeRating(Iterable<ListPart> parts, {int? season}) {
  var sum = 0;
  var n = 0;
  for (final p in parts) {
    if (p.deleted || p.kind != PartKind.episode || p.rating == null) continue;
    if (season != null && p.season != season) continue;
    sum += p.rating!;
    n++;
  }
  return n == 0 ? null : sum / n;
}
