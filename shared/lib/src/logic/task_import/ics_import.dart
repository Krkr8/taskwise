import '../../models/enums.dart';
import '../../models/local_date.dart';
import '../recurrence.dart';
import 'task_import.dart';

/// Reads a calendar file (iCalendar, RFC 5545): its to-dos, and its events
/// that are still to come. The calendar's own name is the category, or
/// [name] (the file's) without one.
TaskImport readIcs(
  String text, {
  required DateTime now,
  required ZoneClock fromZone,
  required int allDayMinutes,
  String? name,
}) {
  final today = LocalDate.fromDateTime(now);
  final calendar = _parse(text);
  final category = calendar.text('X-WR-CALNAME') ?? name;
  final tasks = <ImportedTask>[];
  final byUid = <String, ImportedTask>{};
  final children = <({ImportedTask task, String parent, String? due})>[];
  final keys = ImportKeys();
  var unread = 0;
  var leftOut = 0;

  for (final part in calendar.parts) {
    final isEvent = part.name == 'VEVENT';
    if (!isEvent && part.name != 'VTODO') continue;
    final title = part.text('SUMMARY');
    if (title == null) continue;
    // A single date of a repeating event that was moved or changed.
    if (part.has('RECURRENCE-ID') || part.text('STATUS') == 'CANCELLED') {
      leftOut++;
      continue;
    }

    final when = part.line('DUE') ?? part.line('DTSTART');
    final start = when == null ? null : _moment(when, fromZone);
    final repeat = part.text('RRULE');
    final rule = repeat == null || start == null
        ? null
        : _rule(repeat, start, fromZone);
    var date = start?.date;
    if (isEvent) {
      if (date == null) continue;
      if (rule != null) date = rule.nextAfter(today.addDays(-1));
      // Over, or a repeat that has ended.
      if (date == null || repeat == null && date.isBefore(today)) {
        leftOut++;
        continue;
      }
    }

    final uid = part.text('UID');
    final done =
        part.text('STATUS') == 'COMPLETED' ||
        part.has('COMPLETED') ||
        part.text('PERCENT-COMPLETE') == '100';
    final completed = part.line('COMPLETED');
    final task = ImportedTask(
      key: keys.next(uid ?? '$title/${start?.date.toIso()}'),
      title: title.replaceAll(RegExp(r'\s*\n\s*'), ' '),
      notes: part.text('DESCRIPTION') ?? '',
      dueDate: date,
      dueTimeMinutes: start?.minutes,
      // 1 to 4 are high, 5 is medium, 6 to 9 are low.
      priority: switch (int.tryParse(part.text('PRIORITY') ?? '') ?? 0) {
        >= 1 && <= 4 => Priority.high,
        5 => Priority.medium,
        >= 6 && <= 9 => Priority.low,
        _ => Priority.none,
      },
      category: category,
      tags: [
        for (final line in part.lines('CATEGORIES'))
          for (final tag in line.value.split(RegExp(r'(?<!\\),')))
            if (_unescape(tag) case final text when text.isNotEmpty) text,
      ],
      rule: rule,
      done: done,
      completedAt: completed == null
          ? null
          : _moment(completed, fromZone)?.wallClock,
      reminders: _reminders(part, start, allDayMinutes),
    );
    task
      ..addNote(part.text('LOCATION') ?? '')
      ..addNote(part.text('URL') ?? '');
    if (when != null && start == null) {
      unread++;
      task.addNote(when.value);
    }
    if (repeat != null && rule == null && start != null) {
      unread++;
      task.addNote('RRULE:$repeat');
    }

    if (uid != null) byUid[uid] = task;
    final parent = part.text('RELATED-TO');
    if (isEvent || parent == null) {
      tasks.add(task);
    } else {
      children.add((task: task, parent: parent, due: date?.toIso()));
    }
  }
  for (final (:task, :parent, :due) in children) {
    final owner = byUid[parent];
    if (owner == null || owner == task) {
      tasks.add(task);
    } else {
      owner.addSubtask(task, when: due);
    }
  }
  return TaskImport(
    ImportSource.calendar,
    tasks,
    unread: unread,
    leftOut: leftOut,
  );
}

/// One line: `DTSTART;TZID=Asia/Baghdad:20261226T170000`.
final class _Line {
  const _Line(this.name, this.params, this.value);

  final String name;
  final Map<String, String> params;
  final String value;
}

/// A `BEGIN:` … `END:` block.
final class _Part {
  _Part(this.name);

  final String name;
  final _lines = <_Line>[];
  final parts = <_Part>[];

  Iterable<_Line> lines(String name) => _lines.where((l) => l.name == name);
  _Line? line(String name) => lines(name).firstOrNull;
  bool has(String name) => line(name) != null;

  /// The text of a line, or null when it's missing or empty.
  String? text(String name) {
    final value = line(name)?.value;
    if (value == null) return null;
    final text = _unescape(value);
    return text.isEmpty ? null : text;
  }
}

_Part _parse(String text) {
  // A line that starts with a space goes on from the one before.
  final lines = text
      .replaceAll(RegExp(r'\r\n?'), '\n')
      .replaceAll(RegExp(r'\n[ \t]'), '')
      .split('\n');
  final root = _Part('');
  final open = [root];
  for (final raw in lines) {
    final m = _linePattern.firstMatch(raw);
    if (m == null) continue;
    final name = m[1]!.toUpperCase();
    final value = m[3]!;
    if (name == 'BEGIN') {
      final part = _Part(value.trim().toUpperCase());
      // The calendar's own lines belong to the whole file.
      if (part.name == 'VCALENDAR') continue;
      open.last.parts.add(part);
      open.add(part);
    } else if (name == 'END') {
      if (open.length > 1 && open.last.name == value.trim().toUpperCase()) {
        open.removeLast();
      }
    } else {
      open.last._lines.add(
        _Line(name, {
          for (final p in _paramPattern.allMatches(m[2]!))
            p[1]!.toUpperCase(): p[2] ?? p[3]!,
        }, value),
      );
    }
  }
  return root;
}

final _linePattern = RegExp(
  r'^([A-Za-z0-9-]+)((?:;[A-Za-z0-9-]+=(?:"[^"]*"|[^":;]*))*):(.*)$',
);
final _paramPattern = RegExp(r';([A-Za-z0-9-]+)=(?:"([^"]*)"|([^":;]*))');

String _unescape(String value) => value
    .replaceAllMapped(
      RegExp(r'\\(.)'),
      (m) => m[1] == 'n' || m[1] == 'N' ? '\n' : m[1]!,
    )
    .trim();

/// A date, with the time if it has one, on this device's clock.
final class _Moment {
  const _Moment(this.date, this.minutes, {this.moved = 0});

  final LocalDate date;
  final int? minutes;

  /// By how many days the change of time zone moved the date.
  final int moved;

  DateTime get wallClock => date.atLocalTime(minutes ?? 0);
}

_Moment? _moment(_Line line, ZoneClock fromZone) {
  final m = RegExp(r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})\d{0,2}(Z?))?$')
      .firstMatch(line.value.trim());
  if (m == null) return null;
  final LocalDate date;
  try {
    date = LocalDate(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  } on ArgumentError {
    return null;
  }
  if (m[4] == null) return _Moment(date, null);
  final minutes = int.parse(m[4]!) * 60 + int.parse(m[5]!);
  if (minutes >= 24 * 60) return null;
  final zone = m[6] == 'Z' ? 'UTC' : line.params['TZID'];
  if (zone == null) return _Moment(date, minutes);
  final here = fromZone(
    DateTime.utc(date.year, date.month, date.day, 0, minutes),
    zone,
  );
  // An unknown zone, like Outlook's own names: the time as it's written.
  if (here == null) return _Moment(date, minutes);
  final hereDate = LocalDate.fromDateTime(here);
  return _Moment(
    hereDate,
    here.hour * 60 + here.minute,
    moved: hereDate.differenceInDays(date),
  );
}

/// The repeat rule, if Taskwise can repeat like that.
RecurrenceRule? _rule(String text, _Moment start, ZoneClock fromZone) {
  final fields = <String, String>{};
  for (final part in text.toUpperCase().split(';')) {
    final eq = part.indexOf('=');
    if (eq > 0) fields[part.substring(0, eq)] = part.substring(eq + 1);
  }
  final date = start.date;
  final rule = {
    'DTSTART': _compact(date),
    'FREQ': fields.remove('FREQ') ?? '',
    'INTERVAL': ?fields.remove('INTERVAL'),
    'COUNT': ?fields.remove('COUNT'),
  };
  fields.remove('WKST');
  if (fields.remove('UNTIL') case final until?) {
    final end = _moment(_Line('UNTIL', const {}, until), fromZone);
    if (end == null) return null;
    rule['UNTIL'] = _compact(end.date);
  }

  var byDay = fields.remove('BYDAY');
  switch (rule['FREQ']) {
    case 'DAILY' when byDay != null:
      // Every day that is one of these.
      if (rule['INTERVAL'] case final n? when n != '1') return null;
      rule['FREQ'] = 'WEEKLY';
    case 'MONTHLY':
      // "The second Tuesday" is written in two ways.
      if (fields.remove('BYSETPOS') case final n?) {
        if (byDay == null || byDay.length != 2) return null;
        byDay = '$n$byDay';
      }
      if (byDay != null && start.moved != 0) return null;
      if (fields.remove('BYMONTHDAY') case final day?) {
        final n = int.tryParse(day);
        // The last day of the month; other days from its end don't work here.
        if (n == null || n < -1) return null;
        rule['BYMONTHDAY'] = n == -1 ? '31' : '${n + start.moved}';
      }
    case 'YEARLY':
      final month = fields.remove('BYMONTH');
      final day = fields.remove('BYMONTHDAY');
      if (month != null && start.moved == 0 && month != '${date.month}') {
        return null;
      }
      if (day != null && start.moved == 0 && day != '${date.day}') return null;
      if (byDay != null) return null;
  }
  if (byDay != null) {
    rule['BYDAY'] = start.moved == 0 ? byDay : _moveDays(byDay, start.moved);
  }
  // Anything left (BYHOUR, BYMONTH in a monthly rule…) changes the dates.
  if (fields.isNotEmpty) return null;
  return RecurrenceRule.tryParse(
    [for (final MapEntry(:key, :value) in rule.entries) '$key=$value']
        .join(';'),
  );
}

String _compact(LocalDate date) => date.toIso().replaceAll('-', '');

/// The weekdays as they are here, when the time zone moved the date.
String _moveDays(String byDay, int days) {
  const codes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
  return [
    for (final day in byDay.split(','))
      codes.contains(day) ? codes[(codes.indexOf(day) + days) % 7] : day,
  ].join(',');
}

/// The alarms before the start, in minutes. For an all-day entry they count
/// from midnight, and here from the all-day reminder time.
List<int>? _reminders(_Part part, _Moment? start, int allDayMinutes) {
  if (start == null) return null;
  final minutes = <int>{};
  for (final alarm in part.parts.where((p) => p.name == 'VALARM')) {
    final trigger = alarm.line('TRIGGER');
    if (trigger == null || trigger.params['RELATED'] == 'END') continue;
    final m = RegExp(
      r'^([+-]?)P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:\d+S)?)?$',
    ).firstMatch(trigger.value.trim());
    if (m == null) continue;
    int n(int group) => int.parse(m[group] ?? '0');
    final length = ((n(2) * 7 + n(3)) * 24 + n(4)) * 60 + n(5);
    final before =
        (m[1] == '-' ? length : -length) +
        (start.minutes == null ? allDayMinutes : 0);
    if (before >= 0) minutes.add(before);
  }
  return minutes.isEmpty ? null : (minutes.toList()..sort());
}
