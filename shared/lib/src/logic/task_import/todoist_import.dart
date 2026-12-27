import '../../models/enums.dart';
import '../../models/local_date.dart';
import '../quick_add.dart';
import '../recurrence.dart';
import 'csv.dart';
import 'task_import.dart';

/// Reads a project exported from Todoist as CSV. Its name isn't in the file,
/// only in the file's name ([project]). Sections become tags.
TaskImport readTodoist(
  String text, {
  required String? project,
  required DateTime now,
}) {
  final rows = readCsv(text);
  final columns = rows.isEmpty
      ? const <String>[]
      : [for (final cell in rows.first) cell.trim().toUpperCase()];
  if (!columns.contains('TYPE') || !columns.contains('CONTENT')) {
    throw const FormatException('Not a Todoist file');
  }
  final tasks = <ImportedTask>[];
  final keys = ImportKeys();
  String? section;
  var unread = 0;
  // The task a comment belongs to; for a subtask's, its parent.
  ImportedTask? last;
  String? lastSubtask;
  for (final row in rows.skip(1)) {
    String cell(String column) {
      final at = columns.indexOf(column);
      return at < 0 || at >= row.length ? '' : row[at].trim();
    }

    final content = cell('CONTENT');
    if (content.isEmpty) continue;
    switch (cell('TYPE').toLowerCase()) {
      case 'section':
        section = content;
        last = null;
      case 'note':
        last?.addNote(lastSubtask == null ? content : '$lastSubtask: $content');
      case 'task':
        final (title, labels) = _labels(content);
        final when = cell('DATE');
        final due = when.isEmpty ? null : readTodoistDate(when, now: now);
        final indent = int.tryParse(cell('INDENT')) ?? 1;
        final task = ImportedTask(
          key: keys.next('${project ?? ''}/$content/$when'),
          title: title,
          notes: cell('DESCRIPTION'),
          dueDate: due?.date,
          dueTimeMinutes: due?.minutes,
          rule: due?.rule,
          // 1 is the highest here.
          priority: switch (cell('PRIORITY')) {
            '1' => Priority.high,
            '2' => Priority.medium,
            '3' => Priority.low,
            _ => Priority.none,
          },
          category: project,
          tags: [...labels, ?section],
        );
        if (indent > 1 && last != null) {
          last.addSubtask(task, when: when.isEmpty ? null : when);
          lastSubtask = title;
          continue;
        }
        if (when.isNotEmpty && due == null) {
          unread++;
          task.addNote(when);
        }
        if (cell('DEADLINE') case final deadline when deadline.isNotEmpty) {
          task.addNote('Deadline: $deadline');
        }
        tasks.add(task);
        last = task;
        lastSubtask = null;
    }
  }
  return TaskImport(ImportSource.todoist, tasks, unread: unread);
}

/// "Call Sam @phone @work" is "Call Sam" with two labels.
(String, List<String>) _labels(String content) {
  final labels = <String>[];
  final title = content.replaceAllMapped(RegExp(r'(^|\s)@([^\s@]+)(?=\s|$)'), (
    m,
  ) {
    labels.add(m[2]!);
    return '';
  }).trim();
  return title.isEmpty ? (content, const []) : (title, labels);
}

typedef TodoistDate = ({LocalDate date, int? minutes, RecurrenceRule? rule});

/// Reads what Todoist writes as a date: "2026-12-05", "5 Dec 2026 17:00",
/// "tomorrow at 5pm", "every other Monday at 9:00". Null if it can't be read,
/// as for the other languages of Todoist.
TodoistDate? readTodoistDate(String text, {required DateTime now}) {
  final line = text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  final fixed = _fixedDate(line);
  if (fixed != null) return (date: fixed.$1, minutes: fixed.$2, rule: null);
  if (RegExp('^(every|ev|daily|weekly|monthly|yearly)\\b').hasMatch(line)) {
    return _repeat(line, now);
  }
  // Quick add needs a title before the date.
  final read = readQuickAdd('x $line', now: now);
  final date = read.dueDate;
  if (read.title != 'x' || date == null) return null;
  return (date: date, minutes: read.dueTimeMinutes, rule: null);
}

/// A date with its year, which may be over: quick add only takes coming ones.
(LocalDate, int?)? _fixedDate(String line) {
  final int year, month, day;
  final String rest;
  if (RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:t| |$)').firstMatch(line)
      case final m?) {
    year = int.parse(m[1]!);
    month = int.parse(m[2]!);
    day = int.parse(m[3]!);
    rest = line.substring(m.end);
  } else if (RegExp(
        r'^(?:(\d{1,2})(?:st|nd|rd|th)? ([a-z]{3,9})|([a-z]{3,9}) (\d{1,2})(?:st|nd|rd|th)?),? (\d{4})(?: |$)',
      ).firstMatch(line)
      case final m?) {
    final found = _monthOf(m[2] ?? m[3]!);
    if (found == null) return null;
    year = int.parse(m[5]!);
    month = found;
    day = int.parse(m[1] ?? m[4]!);
    rest = line.substring(m.end);
  } else {
    return null;
  }
  final date = _date(year, month, day);
  if (date == null) return null;
  if (rest.isEmpty) return (date, null);
  final minutes = _clock(rest);
  return minutes == null ? null : (date, minutes);
}

LocalDate? _date(int year, int month, int day) {
  if (month < 1 || month > 12 || day < 1) return null;
  if (day > DateTime.utc(year, month + 1, 0).day) return null;
  return LocalDate(year, month, day);
}

/// "17:00", "17:00:00", "at 5pm", "5:30 pm" in minutes after midnight.
int? _clock(String text) {
  final m = RegExp(
    r'^(?:at |@ ?)?(\d{1,2})(?::(\d{2}))?(?::\d{2}(?:\.\d+)?)?z? ?(am|pm)?$',
  ).firstMatch(text);
  if (m == null) return null;
  var hour = int.parse(m[1]!);
  final minute = int.parse(m[2] ?? '0');
  if (m[3] != null) {
    if (hour < 1 || hour > 12) return null;
    hour = hour % 12 + (m[3] == 'pm' ? 12 : 0);
  }
  return hour > 23 || minute > 59 ? null : hour * 60 + minute;
}

TodoistDate? _repeat(String line, DateTime now) {
  final today = LocalDate.fromDateTime(now);
  var body = line
      .replaceFirst(RegExp(r'^(every|ev)!? ?'), '')
      .replaceFirst(RegExp(r'^daily\b'), 'day')
      .replaceFirst(RegExp(r'^weekly\b'), 'week')
      .replaceFirst(RegExp(r'^monthly\b'), 'month')
      .replaceFirst(RegExp(r'^yearly\b'), 'year');

  LocalDate? dateAfter(RegExp words) {
    final m = words.firstMatch(body);
    if (m == null) return null;
    final read = readTodoistDate(m[1]!, now: now);
    if (read == null || read.rule != null) return null;
    body = body.replaceRange(m.start, m.end, '').trim();
    return read.date;
  }

  final until = dateAfter(RegExp(r' (?:until|ending) (.+)$'));
  final from = dateAfter(RegExp(r' (?:starting|from) (.+)$'));

  int? minutes;
  if (RegExp(r' (?:at |@ ?)?(\d{1,2}(?::\d{2})?(?: ?[ap]m)?)$').firstMatch(body)
      case final m?
      // "every 3" and "every jan 5" end in a day, not in a time.
      when m[0]!.contains(RegExp('at |@|:|[ap]m'))) {
    minutes = _clock(m[1]!);
    if (minutes == null) return null;
    body = body.substring(0, m.start);
  }

  final start = from != null && from.isAfter(today) ? from : today;
  final rule = _rule(body.trim(), start, until);
  if (rule == null) return null;
  // The first date is the next that fits; "every other" counts from there.
  final first = RecurrenceRule(
    frequency: rule.frequency,
    start: rule.start,
    weekdays: rule.weekdays,
    monthDay: rule.monthDay,
    nthWeekday: rule.nthWeekday,
    until: until,
  ).nextAfter(start.addDays(-1));
  if (first == null) return null;
  return (
    date: first,
    minutes: minutes ?? _partsOfDay[body.trim()],
    rule: rule.withStart(first),
  );
}

/// The hours Todoist gives "every morning".
const _partsOfDay = {
  'morning': 9 * 60,
  'afternoon': 12 * 60,
  'evening': 19 * 60,
  'night': 22 * 60,
};

RecurrenceRule? _rule(String body, LocalDate start, LocalDate? until) {
  RecurrenceRule make(
    Frequency frequency, {
    int interval = 1,
    Set<int> weekdays = const {},
    int? monthDay,
    NthWeekday? nth,
    LocalDate? on,
  }) => RecurrenceRule(
    frequency: frequency,
    start: on ?? start,
    interval: interval,
    weekdays: weekdays,
    monthDay: monthDay,
    nthWeekday: nth,
    until: until,
  );

  if (_partsOfDay.containsKey(body)) return make(Frequency.daily);
  if (body == 'weekday' || body == 'workday') {
    return make(Frequency.weekly, weekdays: {1, 2, 3, 4, 5});
  }
  if (body == 'weekend') return make(Frequency.weekly, weekdays: {6, 7});
  if (body == 'last day' || body == 'last day of the month') {
    return make(Frequency.monthly, monthDay: 31);
  }

  if (RegExp(r'^(?:(\d{1,3}|other) )?(day|week|month|quarter|year)s?$')
          .firstMatch(body)
      case final m?) {
    final count = m[1] == null || m[1] == 'other'
        ? (m[1] == null ? 1 : 2)
        : int.parse(m[1]!);
    if (count < 1) return null;
    return switch (m[2]) {
      'day' => make(Frequency.daily, interval: count),
      'week' => make(Frequency.weekly, interval: count),
      'month' => make(Frequency.monthly, interval: count),
      'quarter' => make(Frequency.monthly, interval: 3 * count),
      _ => make(Frequency.yearly, interval: count),
    };
  }

  final other = body.startsWith('other ');
  final names = (other ? body.substring(6) : body)
      .split(RegExp(r'\s*(?:,|&|\band\b)\s*'))
      .where((name) => name.isNotEmpty);
  final weekdays = {for (final name in names) _weekdayOf(name)};
  if (weekdays.isNotEmpty && !weekdays.contains(null)) {
    return make(
      Frequency.weekly,
      interval: other ? 2 : 1,
      weekdays: weekdays.nonNulls.toSet(),
    );
  }

  if (RegExp(r'^(\d{1,2})(?:st|nd|rd|th)?$').firstMatch(body) case final m?) {
    final day = int.parse(m[1]!);
    return day < 1 || day > 31 ? null : make(Frequency.monthly, monthDay: day);
  }
  final words = body.split(' ');
  if (words.length != 2) return null;
  final [first, second] = words;
  if (_weekdayOf(second) case final weekday?) {
    final n = first == 'last'
        ? -1
        : int.tryParse(first.replaceFirst(RegExp(r'(st|nd|rd|th)$'), ''));
    if (n == null || n != -1 && (n < 1 || n > 4)) return null;
    return make(Frequency.monthly, nth: NthWeekday(n, weekday));
  }
  final month = _monthOf(first) ?? _monthOf(second);
  final day = int.tryParse(
    (_monthOf(first) == null ? first : second).replaceFirst(
      RegExp(r'(st|nd|rd|th)$'),
      '',
    ),
  );
  if (month == null || day == null) return null;
  final on = _date(start.year, month, day);
  if (on == null) return null;
  return make(
    Frequency.yearly,
    on: on.isBefore(start) ? _date(start.year + 1, month, day) ?? on : on,
  );
}

const _weekdays = [
  'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', //
  'sunday',
];

const _months = [
  'january', 'february', 'march', 'april', 'may', 'june', 'july', 'august', //
  'september', 'october', 'november', 'december',
];

int? _weekdayOf(String name) => _named(_weekdays, name);

int? _monthOf(String name) => _named(_months, name);

/// The place of [name] in [names], also written short ("mon", "sept").
int? _named(List<String> names, String name) {
  if (name.length < 3) return null;
  final at = names.indexWhere((full) => full.startsWith(name));
  return at < 0 ? null : at + 1;
}
