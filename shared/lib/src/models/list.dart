import 'sync_record.dart';

/// What a list holds. Lessons come in M20.
enum ListType {
  series,
  anime,
  films,
  watchLater,
  custom;

  /// A type from a newer app version is shown as a plain list.
  static ListType parse(Object? value) =>
      values.firstWhere((t) => t.name == value, orElse: () => ListType.custom);

  /// Series and anime have seasons and episodes.
  bool get hasEpisodes => this == series || this == anime;

  /// A Watch later list. Checklists (`custom`, before 2.0.0) are shown as
  /// Watch later lists too.
  bool get isWatchLater => this == watchLater || this == custom;

  /// A title's own type: its card sits on the Lists tab (2.0.0).
  bool get isTitle => this == series || this == anime || this == films;
}

/// A user's list in the Lists tab (named `TaskList` because Dart's `List`
/// is taken). Synced as record type `list`.
final class TaskList implements SyncRecord {
  const TaskList({
    required this.id,
    required this.name,
    required this.type,
    required this.colorValue,
    required this.sortOrder,
    required this.updatedAt,
    this.deleted = false,
    this.updatedByDevice,
  });

  factory TaskList.fromJson(Map<String, Object?> json) => TaskList(
    id: json['id']! as String,
    name: json['name']! as String,
    type: ListType.parse(json['type']),
    colorValue: json['colorValue']! as int,
    sortOrder: json['sortOrder'] as int? ?? 0,
    updatedAt: JsonFields.parseRequiredDateTime(json['updatedAt']),
    deleted: json['deleted'] as bool? ?? false,
    updatedByDevice: json['updatedByDevice'] as String?,
  );

  @override
  final String id;
  final String name;
  final ListType type;

  /// ARGB colour as a 32-bit integer.
  final int colorValue;
  final int sortOrder;
  @override
  final DateTime updatedAt;
  @override
  final bool deleted;
  @override
  final String? updatedByDevice;

  TaskList copyWith({
    String? name,
    ListType? type,
    int? colorValue,
    int? sortOrder,
    DateTime? updatedAt,
    bool? deleted,
    String? Function()? updatedByDevice,
  }) => TaskList(
    id: id,
    name: name ?? this.name,
    type: type ?? this.type,
    colorValue: colorValue ?? this.colorValue,
    sortOrder: sortOrder ?? this.sortOrder,
    updatedAt: updatedAt ?? this.updatedAt,
    deleted: deleted ?? this.deleted,
    updatedByDevice: updatedByDevice != null
        ? updatedByDevice()
        : this.updatedByDevice,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    'colorValue': colorValue,
    'sortOrder': sortOrder,
    'updatedAt': JsonFields.dateTime(updatedAt),
    'deleted': deleted,
    'updatedByDevice': updatedByDevice,
  };

  @override
  bool operator ==(Object other) =>
      other is TaskList &&
      other.id == id &&
      other.name == name &&
      other.type == type &&
      other.colorValue == colorValue &&
      other.sortOrder == sortOrder &&
      other.updatedAt == updatedAt &&
      other.deleted == deleted &&
      other.updatedByDevice == updatedByDevice;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    type,
    colorValue,
    sortOrder,
    updatedAt,
    deleted,
    updatedByDevice,
  );

  @override
  String toString() => 'TaskList($id, ${type.name})';
}
