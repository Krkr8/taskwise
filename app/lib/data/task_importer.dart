import 'package:taskwise_shared/taskwise_shared.dart';

import '../sync/record_codec.dart';
import 'repositories/repository_base.dart';

/// What an import stored, for the message and for Undo.
final class TaskImportResult {
  /// How many tasks are new here.
  int added = 0;

  /// How many were here already, from an earlier import of the same file.
  int kept = 0;

  /// The new tasks, categories and tags.
  final records = <({String type, String id})>[];
}

/// Stores tasks read from another app's file ([readTaskFile]). Everything it
/// writes syncs like any other change.
class TaskImporter extends RepositoryBase {
  TaskImporter(super.db, {required super.deviceId, super.clock});

  late final _codec = RecordCodec(db);

  /// Adds [tasks]. Their ids come from the file, so importing it again, here
  /// or on another device, adds only what's missing; a task deleted since
  /// comes back. [defaultReminder] (minutes before) is for tasks with a time
  /// whose file says nothing about reminders. New categories take their
  /// colours from [colors] in turn.
  Future<TaskImportResult> add(
    ImportSource source,
    List<ImportedTask> tasks, {
    required List<int> colors,
    int? defaultReminder,
  }) => db.transaction(() async {
    final result = TaskImportResult();
    final categories = await _names('category');
    final tags = await _names('tag');

    Future<String> named(
      String type,
      Map<String, String> known,
      String name,
      Map<String, Object?> extra,
    ) async {
      final key = name.toLowerCase();
      final found = known[key];
      if (found != null) return found;
      final id = derivedId('import/$type/$key');
      await _write(type, {'id': id, 'name': name, ...extra});
      result.records.add((type: type, id: id));
      return known[key] = id;
    }

    for (final task in tasks) {
      final id = derivedId('import/${source.name}/${task.key}');
      final here = await _codec.read('task', id);
      if (here != null && here['deleted'] != true) {
        result.kept++;
        continue;
      }
      final category = task.category?.trim() ?? '';
      final categoryId = category.isEmpty
          ? null
          : await named('category', categories, category, {
              'colorValue': colors[categories.length % colors.length],
            });
      final at = now();
      await _write(
        'task',
        Task(
          id: id,
          title: Task.validateTitle(task.title),
          notes: task.notes,
          dueDate: task.dueDate,
          dueTimeMinutes: task.dueDate == null ? null : task.dueTimeMinutes,
          priority: task.priority,
          categoryId: categoryId,
          done: task.done,
          completedAt: task.done ? (task.completedAt ?? at).toUtc() : null,
          // A finished task doesn't repeat, as in [TaskRepository.setDone].
          recurrenceRule: task.done ? null : task.rule?.toString(),
          createdAt: at,
          updatedAt: at,
        ).toJson(),
      );
      result
        ..added += 1
        ..records.add((type: 'task', id: id));

      for (final (index, subtask) in task.subtasks.indexed) {
        await _write('subtask', {
          'id': derivedId('$id/s/$index'),
          'taskId': id,
          'title': subtask.title,
          'done': subtask.done,
          'sortOrder': index,
        });
      }
      for (final tag in {for (final tag in task.tags) tag.trim()}) {
        if (tag.isEmpty) continue;
        final tagId = await named('tag', tags, tag, const {});
        await _write('taskTag', {
          'id': derivedId('$id/t/$tagId'),
          'taskId': id,
          'tagId': tagId,
        });
      }
      if (task.done || task.dueDate == null) continue;
      final reminders =
          task.reminders ?? [if (task.dueTimeMinutes != null) ?defaultReminder];
      for (final minutes in reminders) {
        await _write('reminder', {
          'id': derivedId('$id/r/$minutes'),
          'taskId': id,
          'kind': ReminderKind.time.name,
          'minutesBeforeDue': minutes,
        });
      }
    }
    return result;
  });

  /// Takes back what an import added.
  Future<void> undo(TaskImportResult result) => db.transaction(() async {
    for (final (:type, :id) in result.records) {
      final record = await _codec.read(type, id);
      if (record != null) await _write(type, {...record, 'deleted': true});
    }
  });

  /// The ids of what is called something here, by its name in lower case.
  Future<Map<String, String>> _names(String type) async => {
    for (final id in await _codec.ids(type))
      if (await _codec.read(type, id) case {
        'name': final String name,
        'deleted': false,
      })
        name.toLowerCase(): id,
  };

  Future<void> _write(String type, Map<String, Object?> record) =>
      _codec.writeEdit(type, record, at: now(), deviceId: deviceId);
}
