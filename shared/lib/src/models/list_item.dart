import 'list.dart';
import 'enums.dart';
import 'local_date.dart';
import 'sync_record.dart';

/// Where a series or film stands for the person.
enum ItemStatus {
  planned,
  watching,
  completed,
  onHold,
  dropped;

  static ItemStatus parse(Object? value) => values.firstWhere(
    (s) => s.name == value,
    orElse: () => ItemStatus.planned,
  );
}

/// When a continuing series has a new episode: a repeat rule (the same
/// text as a task's, see `RecurrenceRule`), a time of day and whether to
/// remind.
final class ContinuingSchedule {
  const ContinuingSchedule({
    required this.rule,
    required this.minutes,
    this.remind = false,
  });

  factory ContinuingSchedule.fromJson(Map<String, Object?> json) =>
      ContinuingSchedule(
        rule: json['rule']! as String,
        minutes: json['minutes']! as int,
        remind: json['remind'] as bool? ?? false,
      );

  final String rule;

  /// Minutes after midnight, local time.
  final int minutes;
  final bool remind;

  ContinuingSchedule copyWith({String? rule, int? minutes, bool? remind}) =>
      ContinuingSchedule(
        rule: rule ?? this.rule,
        minutes: minutes ?? this.minutes,
        remind: remind ?? this.remind,
      );

  Map<String, Object?> toJson() => {
    'rule': rule,
    'minutes': minutes,
    'remind': remind,
  };

  @override
  bool operator ==(Object other) =>
      other is ContinuingSchedule &&
      other.rule == rule &&
      other.minutes == minutes &&
      other.remind == remind;

  @override
  int get hashCode => Object.hash(rule, minutes, remind);
}

/// A series, anime, film, watch-later entry or custom-list entry. Synced as
/// record type `listItem`. Which fields matter depends on its list's type.
final class ListItem implements SyncRecord {
  const ListItem({
    required this.id,
    required this.listId,
    required this.title,
    this.notes = '',
    this.status = ItemStatus.planned,
    this.rating,
    this.season,
    this.episode,
    this.lengthMinutes,
    this.whereToWatch = '',
    this.recommendedBy = '',
    this.rewatchCount = 0,
    this.watchedOn,
    this.favourite = false,
    this.priority = Priority.none,
    this.collection = '',
    this.part,
    this.done = false,
    this.sortOrder = 0,
    this.schedule,
    this.photoId,
    this.kind,
    required this.createdAt,
    required this.updatedAt,
    this.deleted = false,
    this.updatedByDevice,
  }) : assert(
         rating == null || (rating >= 1 && rating <= 10),
         'rating is 1 to 10 (half stars)',
       );

  factory ListItem.fromJson(Map<String, Object?> json) => ListItem(
    id: json['id']! as String,
    listId: json['listId']! as String,
    title: json['title']! as String,
    notes: json['notes'] as String? ?? '',
    status: ItemStatus.parse(json['status']),
    rating: switch (json['rating']) {
      final int r when r >= 1 && r <= 10 => r,
      _ => null,
    },
    season: json['season'] as int?,
    episode: json['episode'] as int?,
    lengthMinutes: json['lengthMinutes'] as int?,
    whereToWatch: json['whereToWatch'] as String? ?? '',
    recommendedBy: json['recommendedBy'] as String? ?? '',
    rewatchCount: json['rewatchCount'] as int? ?? 0,
    watchedOn: switch (json['watchedOn']) {
      final String iso => LocalDate.parse(iso),
      _ => null,
    },
    favourite: json['favourite'] as bool? ?? false,
    priority: Priority.values.firstWhere(
      (p) => p.name == json['priority'],
      orElse: () => Priority.none,
    ),
    collection: json['collection'] as String? ?? '',
    part: json['part'] as int?,
    done: json['done'] as bool? ?? false,
    sortOrder: json['sortOrder'] as int? ?? 0,
    schedule: switch (json['schedule']) {
      final Map<String, Object?> s => ContinuingSchedule.fromJson(s),
      _ => null,
    },
    photoId: switch (json['photoId']) {
      final String id when id.isNotEmpty => id,
      _ => null,
    },
    kind: switch (json['kind']) {
      'series' => ListType.series,
      'anime' => ListType.anime,
      'films' => ListType.films,
      _ => null,
    },
    createdAt: JsonFields.parseRequiredDateTime(json['createdAt']),
    updatedAt: JsonFields.parseRequiredDateTime(json['updatedAt']),
    deleted: json['deleted'] as bool? ?? false,
    updatedByDevice: json['updatedByDevice'] as String?,
  );

  @override
  final String id;
  final String listId;
  final String title;
  final String notes;
  final ItemStatus status;

  /// 1 to 10: half stars out of 5. Null when not rated.
  final int? rating;

  /// Progress: the season being watched and the last episode seen in it.
  final int? season;
  final int? episode;

  /// An episode's length (series, anime) or the film's; null = the list
  /// type's default (`defaultLengthMinutes`).
  final int? lengthMinutes;
  final String whereToWatch;
  final String recommendedBy;
  final int rewatchCount;
  final LocalDate? watchedOn;
  final bool favourite;
  final Priority priority;

  /// A film's collection ("Dune") and its part number.
  final String collection;
  final int? part;

  /// Ticked off (custom lists).
  final bool done;
  final int sortOrder;

  /// Set for a continuing series.
  final ContinuingSchedule? schedule;

  /// The item's own photo (a poster, a cover) on the server (M21), or null.
  final String? photoId;

  /// What a watch-later entry is: series, anime or films (2.0.0); null when
  /// not said. Titles on the Lists tab take their kind from their list.
  final ListType? kind;
  final DateTime createdAt;
  @override
  final DateTime updatedAt;
  @override
  final bool deleted;
  @override
  final String? updatedByDevice;

  ListItem copyWith({
    String? listId,
    String? title,
    String? notes,
    ItemStatus? status,
    int? Function()? rating,
    int? Function()? season,
    int? Function()? episode,
    int? Function()? lengthMinutes,
    String? whereToWatch,
    String? recommendedBy,
    int? rewatchCount,
    LocalDate? Function()? watchedOn,
    bool? favourite,
    Priority? priority,
    String? collection,
    int? Function()? part,
    bool? done,
    int? sortOrder,
    ContinuingSchedule? Function()? schedule,
    String? Function()? photoId,
    ListType? Function()? kind,
    DateTime? updatedAt,
    bool? deleted,
    String? Function()? updatedByDevice,
  }) => ListItem(
    id: id,
    listId: listId ?? this.listId,
    title: title ?? this.title,
    notes: notes ?? this.notes,
    status: status ?? this.status,
    rating: rating != null ? rating() : this.rating,
    season: season != null ? season() : this.season,
    episode: episode != null ? episode() : this.episode,
    lengthMinutes: lengthMinutes != null ? lengthMinutes() : this.lengthMinutes,
    whereToWatch: whereToWatch ?? this.whereToWatch,
    recommendedBy: recommendedBy ?? this.recommendedBy,
    rewatchCount: rewatchCount ?? this.rewatchCount,
    watchedOn: watchedOn != null ? watchedOn() : this.watchedOn,
    favourite: favourite ?? this.favourite,
    priority: priority ?? this.priority,
    collection: collection ?? this.collection,
    part: part != null ? part() : this.part,
    done: done ?? this.done,
    sortOrder: sortOrder ?? this.sortOrder,
    schedule: schedule != null ? schedule() : this.schedule,
    photoId: photoId != null ? photoId() : this.photoId,
    kind: kind != null ? kind() : this.kind,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deleted: deleted ?? this.deleted,
    updatedByDevice: updatedByDevice != null
        ? updatedByDevice()
        : this.updatedByDevice,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'listId': listId,
    'title': title,
    'notes': notes,
    'status': status.name,
    'rating': rating,
    'season': season,
    'episode': episode,
    'lengthMinutes': lengthMinutes,
    'whereToWatch': whereToWatch,
    'recommendedBy': recommendedBy,
    'rewatchCount': rewatchCount,
    'watchedOn': watchedOn?.toIso(),
    'favourite': favourite,
    'priority': priority.name,
    'collection': collection,
    'part': part,
    'done': done,
    'sortOrder': sortOrder,
    'schedule': schedule?.toJson(),
    'photoId': photoId,
    'kind': kind?.name,
    'createdAt': JsonFields.dateTime(createdAt),
    'updatedAt': JsonFields.dateTime(updatedAt),
    'deleted': deleted,
    'updatedByDevice': updatedByDevice,
  };

  @override
  bool operator ==(Object other) =>
      other is ListItem &&
      other.id == id &&
      other.listId == listId &&
      other.title == title &&
      other.notes == notes &&
      other.status == status &&
      other.rating == rating &&
      other.season == season &&
      other.episode == episode &&
      other.lengthMinutes == lengthMinutes &&
      other.whereToWatch == whereToWatch &&
      other.recommendedBy == recommendedBy &&
      other.rewatchCount == rewatchCount &&
      other.watchedOn == watchedOn &&
      other.favourite == favourite &&
      other.priority == priority &&
      other.collection == collection &&
      other.part == part &&
      other.done == done &&
      other.sortOrder == sortOrder &&
      other.schedule == schedule &&
      other.photoId == photoId &&
      other.kind == kind &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt &&
      other.deleted == deleted &&
      other.updatedByDevice == updatedByDevice;

  @override
  int get hashCode => Object.hashAll([
    id,
    listId,
    title,
    notes,
    status,
    rating,
    season,
    episode,
    lengthMinutes,
    whereToWatch,
    recommendedBy,
    rewatchCount,
    watchedOn,
    favourite,
    priority,
    collection,
    part,
    done,
    sortOrder,
    schedule,
    photoId,
    kind,
    createdAt,
    updatedAt,
    deleted,
    updatedByDevice,
  ]);

  @override
  String toString() => 'ListItem($id)';
}
