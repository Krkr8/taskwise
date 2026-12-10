import 'package:taskwise_shared/taskwise_shared.dart';
import 'package:test/test.dart';

final _t = DateTime.utc(2026, 12, 10, 10);

ListItem _item({int? season, int? episode}) => ListItem(
  id: 'i',
  listId: 'l',
  title: 'Frieren',
  season: season,
  episode: episode,
  createdAt: _t,
  updatedAt: _t,
);

ListPart _part(
  int season, {
  int? episode,
  int? rating,
  int? count,
  bool deleted = false,
}) => ListPart(
  id: 'p$season-$episode',
  itemId: 'i',
  kind: episode == null ? PartKind.season : PartKind.episode,
  season: season,
  episode: episode,
  rating: rating,
  episodeCount: count,
  updatedAt: _t,
  deleted: deleted,
);

void main() {
  group('episodeWatched', () {
    test('nothing is watched without progress', () {
      expect(episodeWatched(_item(), 1, 1), isFalse);
    });

    test('episodes up to the progress are watched, in earlier seasons all', () {
      final item = _item(season: 2, episode: 3);
      expect(episodeWatched(item, 1, 24), isTrue);
      expect(episodeWatched(item, 2, 3), isTrue);
      expect(episodeWatched(item, 2, 4), isFalse);
      expect(episodeWatched(item, 3, 1), isFalse);
    });
  });

  group('progressAfterTick', () {
    test('ticking episode 7 watches 1 to 7', () {
      final p = progressAfterTick(_item(), 1, 7);
      expect((p.season, p.episode), (1, 7));
    });

    test('unticking a watched episode moves the progress before it', () {
      final p = progressAfterTick(_item(season: 1, episode: 7), 1, 5);
      expect((p.season, p.episode), (1, 4));
    });

    test('unticking an episode of an earlier season moves back there', () {
      final p = progressAfterTick(_item(season: 3, episode: 2), 1, 1);
      expect((p.season, p.episode), (1, 0));
    });
  });

  group('progressAfterSeason', () {
    test('marks the whole season', () {
      final p = progressAfterSeason(_item(season: 1, episode: 2), 2, 12);
      expect((p!.season, p.episode), (2, 12));
    });

    test('a season already watched leaves the progress', () {
      expect(progressAfterSeason(_item(season: 3, episode: 1), 2, 12), isNull);
      expect(progressAfterSeason(_item(season: 2, episode: 12), 2, 12), isNull);
    });

    test('no episodes, nothing to mark', () {
      expect(progressAfterSeason(_item(), 1, 0), isNull);
    });
  });

  group('progressAllWatched', () {
    test('everything up to the last episode of the last season', () {
      final parts = [_part(1, count: 10), _part(3, count: 8), _part(2)];
      expect(progressAllWatched(_item(season: 1, episode: 2), parts), (
        season: 3,
        episode: 8,
      ));
    });

    test('a deleted season and an episode part are not seasons', () {
      final parts = [
        _part(1, count: 10),
        _part(2, count: 9, deleted: true),
        _part(4, episode: 2, rating: 8),
      ];
      expect(progressAllWatched(_item(), parts), (season: 1, episode: 10));
    });

    test('a last season without a count keeps the progress in it', () {
      expect(
        progressAllWatched(_item(season: 2, episode: 5), [_part(1, count: 3)]),
        (season: 2, episode: 5),
      );
      expect(progressAllWatched(_item(), [_part(1, count: 3), _part(2)]), (
        season: 2,
        episode: 0,
      ));
    });

    test('null with no seasons at all', () {
      expect(progressAllWatched(_item(), const []), isNull);
    });
  });

  group('averageEpisodeRating', () {
    final parts = [
      _part(1, count: 3),
      _part(1, episode: 1, rating: 8),
      _part(1, episode: 2, rating: 6),
      _part(1, episode: 3),
      _part(2, episode: 1, rating: 10),
      _part(2, episode: 2, rating: 2, deleted: true),
    ];

    test('of one season: rated, live episodes only', () {
      expect(averageEpisodeRating(parts, season: 1), 7);
      expect(averageEpisodeRating(parts, season: 2), 10);
    });

    test('of the whole show', () {
      expect(averageEpisodeRating(parts), 8);
    });

    test('null when nothing is rated', () {
      expect(averageEpisodeRating(parts, season: 3), isNull);
      expect(averageEpisodeRating(const []), isNull);
    });
  });

  test('ListItem.kind round-trips and ignores unknown values', () {
    final item = _item().copyWith(kind: () => ListType.anime);
    expect(ListItem.fromJson(item.toJson()).kind, ListType.anime);
    final json = item.toJson()..['kind'] = 'opera';
    expect(ListItem.fromJson(json).kind, isNull);
    expect(ListItem.fromJson(_item().toJson()).kind, isNull);
  });

  test('ListType.isWatchLater: watch later and old checklists', () {
    expect(ListType.watchLater.isWatchLater, isTrue);
    expect(ListType.custom.isWatchLater, isTrue);
    expect(ListType.anime.isWatchLater, isFalse);
  });

  test('TaskSection.count adds the extra rows', () {
    expect(const TaskSection(TaskGroup.classes, [], extraCount: 3).count, 3);
  });
}
