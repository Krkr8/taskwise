import 'local_date.dart';
import 'sync_record.dart';

enum PartKind {
  season,
  episode;

  static PartKind parse(Object? value) =>
      value == 'episode' ? PartKind.episode : PartKind.season;
}

/// A season of a series, or one episode, with its own rating and notes.
/// Synced as record type `listPart`. Episodes are only stored once they're
/// rated or have a note.
final class ListPart implements SyncRecord {
  const ListPart({
    required this.id,
    required this.itemId,
    required this.kind,
    required this.season,
    this.episode,
    this.title = '',
    this.rating,
    this.notes = '',
    this.episodeCount,
    required this.updatedAt,
    this.deleted = false,
    this.updatedByDevice,
  }) : assert(
         rating == null || (rating >= 1 && rating <= 10),
         'rating is 1 to 10 (half stars)',
       );

  factory ListPart.fromJson(Map<String, Object?> json) => ListPart(
    id: json['id']! as String,
    itemId: json['itemId']! as String,
    kind: PartKind.parse(json['kind']),
    season: json['season'] as int? ?? 1,
    episode: json['episode'] as int?,
    title: json['title'] as String? ?? '',
    rating: switch (json['rating']) {
      final int r when r >= 1 && r <= 10 => r,
      _ => null,
    },
    notes: json['notes'] as String? ?? '',
    episodeCount: json['episodeCount'] as int?,
    updatedAt: JsonFields.parseRequiredDateTime(json['updatedAt']),
    deleted: json['deleted'] as bool? ?? false,
    updatedByDevice: json['updatedByDevice'] as String?,
  );

  @override
  final String id;
  final String itemId;
  final PartKind kind;
  final int season;

  /// Null for a season.
  final int? episode;
  final String title;
  final int? rating;
  final String notes;

  /// How many episodes the season has, if known (seasons only).
  final int? episodeCount;
  @override
  final DateTime updatedAt;
  @override
  final bool deleted;
  @override
  final String? updatedByDevice;

  ListPart copyWith({
    String? title,
    int? Function()? rating,
    String? notes,
    int? Function()? episodeCount,
    DateTime? updatedAt,
    bool? deleted,
    String? Function()? updatedByDevice,
  }) => ListPart(
    id: id,
    itemId: itemId,
    kind: kind,
    season: season,
    episode: episode,
    title: title ?? this.title,
    rating: rating != null ? rating() : this.rating,
    notes: notes ?? this.notes,
    episodeCount: episodeCount != null ? episodeCount() : this.episodeCount,
    updatedAt: updatedAt ?? this.updatedAt,
    deleted: deleted ?? this.deleted,
    updatedByDevice: updatedByDevice != null
        ? updatedByDevice()
        : this.updatedByDevice,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'itemId': itemId,
    'kind': kind.name,
    'season': season,
    'episode': episode,
    'title': title,
    'rating': rating,
    'notes': notes,
    'episodeCount': episodeCount,
    'updatedAt': JsonFields.dateTime(updatedAt),
    'deleted': deleted,
    'updatedByDevice': updatedByDevice,
  };

  @override
  bool operator ==(Object other) =>
      other is ListPart &&
      other.id == id &&
      other.itemId == itemId &&
      other.kind == kind &&
      other.season == season &&
      other.episode == episode &&
      other.title == title &&
      other.rating == rating &&
      other.notes == notes &&
      other.episodeCount == episodeCount &&
      other.updatedAt == updatedAt &&
      other.deleted == deleted &&
      other.updatedByDevice == updatedByDevice;

  @override
  int get hashCode => Object.hash(
    id,
    itemId,
    kind,
    season,
    episode,
    title,
    rating,
    notes,
    episodeCount,
    updatedAt,
    deleted,
    updatedByDevice,
  );

  @override
  String toString() => 'ListPart($id, ${kind.name} $season/${episode ?? '-'})';
}

/// How many episodes of an item were watched on a day (for the stats).
/// Synced as record type `watchLog`; its id is derived from the item and
/// the day, so two devices count into the same record.
final class WatchLog implements SyncRecord {
  const WatchLog({
    required this.id,
    required this.itemId,
    required this.day,
    required this.episodes,
    required this.updatedAt,
    this.deleted = false,
    this.updatedByDevice,
  });

  factory WatchLog.fromJson(Map<String, Object?> json) => WatchLog(
    id: json['id']! as String,
    itemId: json['itemId']! as String,
    day: LocalDate.parse(json['day']! as String),
    episodes: json['episodes'] as int? ?? 0,
    updatedAt: JsonFields.parseRequiredDateTime(json['updatedAt']),
    deleted: json['deleted'] as bool? ?? false,
    updatedByDevice: json['updatedByDevice'] as String?,
  );

  @override
  final String id;
  final String itemId;
  final LocalDate day;
  final int episodes;
  @override
  final DateTime updatedAt;
  @override
  final bool deleted;
  @override
  final String? updatedByDevice;

  Map<String, Object?> toJson() => {
    'id': id,
    'itemId': itemId,
    'day': day.toIso(),
    'episodes': episodes,
    'updatedAt': JsonFields.dateTime(updatedAt),
    'deleted': deleted,
    'updatedByDevice': updatedByDevice,
  };

  @override
  bool operator ==(Object other) =>
      other is WatchLog &&
      other.id == id &&
      other.itemId == itemId &&
      other.day == day &&
      other.episodes == episodes &&
      other.updatedAt == updatedAt &&
      other.deleted == deleted &&
      other.updatedByDevice == updatedByDevice;

  @override
  int get hashCode => Object.hash(
    id,
    itemId,
    day,
    episodes,
    updatedAt,
    deleted,
    updatedByDevice,
  );

  @override
  String toString() => 'WatchLog($itemId ${day.toIso()}: $episodes)';
}
