import '../../models/local_date.dart';
import 'task_import.dart';

/// Reads `Tasks.json` from Google Takeout: lists of tasks as in the Google
/// Tasks API. Google only stores the day a task is due, not the time.
TaskImport readGoogleTasks(Object? json) {
  if (json is! Map || json['items'] is! List || !_isGoogle(json['kind'])) {
    throw const FormatException('Not a Google Tasks file');
  }
  final tasks = <ImportedTask>[];
  var unread = 0;
  for (final list
      in (json['items'] as List).whereType<Map<Object?, Object?>>()) {
    final items = list['items'];
    if (items is! List) continue;
    final byId = <String, ImportedTask>{};
    final children = <({ImportedTask task, String parent, String? due})>[];
    for (final item in items.whereType<Map<Object?, Object?>>()) {
      if (item['deleted'] == true) continue;
      final notes = _text(item['notes']);
      final title = _text(item['title']);
      // Google keeps empty lines as tasks.
      if (title.isEmpty && notes.isEmpty) continue;
      final due = _text(item['due']);
      final date = _day(due);
      final id = _text(item['id']);
      final task = ImportedTask(
        key: id.isEmpty ? '${_text(list['title'])}/$title' : id,
        title: title.isEmpty ? notes.split('\n').first : title,
        notes: notes,
        dueDate: date,
        category: _text(list['title']),
        done: item['status'] == 'completed',
        completedAt: DateTime.tryParse(_text(item['completed'])),
      );
      if (due.isNotEmpty && date == null) {
        unread++;
        task.addNote(due);
      }
      if (item['links'] case final List<Object?> links) {
        for (final link in links.whereType<Map<Object?, Object?>>()) {
          task.addNote(_text(link['link']));
        }
      }
      if (id.isNotEmpty) byId[id] = task;
      final parent = _text(item['parent']);
      if (parent.isEmpty) {
        tasks.add(task);
      } else {
        children.add((task: task, parent: parent, due: date?.toIso()));
      }
    }
    for (final (:task, :parent, :due) in children) {
      final owner = byId[parent];
      if (owner == null || owner == task) {
        tasks.add(task);
      } else {
        owner.addSubtask(task, when: due);
      }
    }
  }
  return TaskImport(ImportSource.googleTasks, tasks, unread: unread);
}

bool _isGoogle(Object? kind) => kind is String && kind.startsWith('tasks#');

String _text(Object? value) => value is String ? value.trim() : '';

/// "2026-12-05T00:00:00.000Z" is that day, in whatever time zone.
LocalDate? _day(String text) {
  if (text.length < 10) return null;
  try {
    return LocalDate.parse(text.substring(0, 10));
  } on Object {
    return null;
  }
}
