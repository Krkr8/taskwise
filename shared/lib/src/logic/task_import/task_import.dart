import 'dart:convert';

import '../../models/enums.dart';
import '../../models/local_date.dart';
import '../recurrence.dart';
import 'google_tasks_import.dart';
import 'ics_import.dart';
import 'todoist_import.dart';

/// The apps whose files can be imported.
enum ImportSource { todoist, googleTasks, calendar }

/// A task read from another app's file.
final class ImportedTask {
  ImportedTask({
    required this.key,
    required this.title,
    this.notes = '',
    this.dueDate,
    this.dueTimeMinutes,
    this.priority = Priority.none,
    this.category,
    this.tags = const [],
    this.rule,
    this.done = false,
    this.completedAt,
    this.reminders,
  });

  /// The same for this task every time its file is read, so importing a file
  /// twice doesn't add it twice.
  final String key;
  final String title;
  String notes;
  final LocalDate? dueDate;
  final int? dueTimeMinutes;
  final Priority priority;

  /// The name of its list or project.
  final String? category;
  final List<String> tags;
  final RecurrenceRule? rule;
  final bool done;
  final DateTime? completedAt;

  /// Minutes before the due time; null when the file doesn't say.
  final List<int>? reminders;
  final List<({String title, bool done})> subtasks = [];

  /// Adds a line at the end of the notes.
  void addNote(String line) {
    if (line.trim().isEmpty) return;
    notes = notes.isEmpty ? line.trim() : '$notes\n${line.trim()}';
  }

  /// Makes [task] a subtask of this one. Subtasks here are only a title, so
  /// its other texts go into this task's notes.
  void addSubtask(ImportedTask task, {String? when}) {
    subtasks.add((
      title: when == null ? task.title : '${task.title} ($when)',
      done: task.done,
    ));
    if (task.notes.isNotEmpty) addNote('${task.title}: ${task.notes}');
    subtasks.addAll(task.subtasks);
  }
}

/// What a file holds.
final class TaskImport {
  const TaskImport(
    this.source,
    this.tasks, {
    this.unread = 0,
    this.leftOut = 0,
  });

  final ImportSource source;
  final List<ImportedTask> tasks;

  /// Dates and repeats that couldn't be read. Their text is in the notes.
  final int unread;

  /// Calendar events that are over or cancelled, and single dates of a
  /// repeating event that were moved.
  final int leftOut;
}

/// Converts a time in the time zone [zone] to this device's; null when the
/// zone isn't known. [zone] is an IANA name, or `UTC`.
typedef ZoneClock = DateTime? Function(DateTime wallClock, String zone);

/// Reads a Todoist project (CSV), Google Tasks (`Tasks.json` from Google
/// Takeout) or a calendar file (.ics). Throws [FormatException] for anything
/// else. [now] is the local time.
TaskImport readTaskFile(
  String text, {
  required String fileName,
  required DateTime now,
  required ZoneClock fromZone,
  int allDayMinutes = 9 * 60,
}) {
  final body = text.startsWith('\uFEFF') ? text.substring(1) : text;
  final start = body.trimLeft();
  final name = _projectName(fileName);
  if (start.toUpperCase().startsWith('BEGIN:VCALENDAR')) {
    return readIcs(
      body,
      now: now,
      fromZone: fromZone,
      allDayMinutes: allDayMinutes,
      name: name,
    );
  }
  if (start.startsWith('{')) return readGoogleTasks(jsonDecode(body));
  return readTodoist(body, project: name, now: now);
}

/// The project a file is named after: Todoist's own copies are called
/// "Work [2203306141].csv", and a second download "Work (1).csv".
String? _projectName(String fileName) {
  final name = fileName
      .split(RegExp(r'[/\\]'))
      .last
      .replaceFirst(RegExp(r'\.[A-Za-z]+$'), '')
      .replaceFirst(RegExp(r'\s*\[\d+\]'), '')
      .replaceFirst(RegExp(r'\s*\(\d+\)$'), '')
      .trim();
  return name.isEmpty ? null : name;
}

/// Counts equal texts, so that the second "Buy milk" of a file gets a key of
/// its own.
final class ImportKeys {
  final _seen = <String, int>{};

  String next(String text) {
    final count = _seen[text] = (_seen[text] ?? 0) + 1;
    return count == 1 ? text : '$text#$count';
  }
}
