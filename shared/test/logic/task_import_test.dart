import 'dart:convert';

import 'package:taskwise_shared/taskwise_shared.dart';
import 'package:test/test.dart';

/// Saturday 2026-12-26, 15:00.
final _now = DateTime(2026, 12, 26, 15);

/// Baghdad is 3 hours ahead of UTC; Tokyo 6 hours ahead of Baghdad.
DateTime? _fromZone(DateTime time, String zone) => switch (zone) {
  'UTC' => time.add(const Duration(hours: 3)),
  'Asia/Tokyo' => time.subtract(const Duration(hours: 6)),
  _ => null,
};

TaskImport _read(String text, {String file = 'Work.csv'}) =>
    readTaskFile(text, fileName: file, now: _now, fromZone: _fromZone);

const _header =
    'TYPE,CONTENT,DESCRIPTION,PRIORITY,INDENT,AUTHOR,RESPONSIBLE,DATE,'
    'DATE_LANG,TIMEZONE,DURATION,DURATION_UNIT,DEADLINE,DEADLINE_LANG,meta';

String _ics(String body) =>
    'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nX-WR-CALNAME:Uni\r\n'
    '${body.trim().replaceAll('\n', '\r\n')}\r\nEND:VCALENDAR\r\n';

ImportedTask _event(String lines) =>
    _read(_ics('BEGIN:VEVENT\nSUMMARY:x\n$lines\nEND:VEVENT')).tasks.single;

void main() {
  group('Todoist', () {
    test('tasks with labels, sections, subtasks and comments', () {
      final import = _read(
        '\uFEFF$_header\r\n'
        ',,,,,,,,,,,,,,view_style=list\r\n'
        'task,Call Sam @phone @work,"About the ""plan"", soon",1,1,Me (1),,2026-12-30 17:00,en,Asia/Baghdad,,None,,,\r\n'
        'note,"First line\nsecond line",,,,Me (1),,,,,,,,,\r\n'
        '\r\n'
        'section,Errands,,,,,,,,,,,,,\r\n'
        'task,Paint,,4,1,Me (1),,,en,,,,2027-01-05,en,\r\n'
        'task,Buy brushes,The big ones,4,2,Me (1),,tomorrow,en,,,,,,\r\n'
        'note,Not the cheap ones,,,,,,,,,,,,,\r\n'
        'task,Ask Ali,,4,3,Me (1),,,en,,,,,,\r\n',
        file: 'Home [2203306141].csv',
      );
      expect(import.source, ImportSource.todoist);
      expect(import.unread, 0);
      final [call, paint] = import.tasks;
      expect(call.title, 'Call Sam');
      expect(call.tags, ['phone', 'work']);
      expect(call.notes, 'About the "plan", soon\nFirst line\nsecond line');
      expect(call.priority, Priority.high);
      expect(call.category, 'Home');
      expect(call.dueDate, LocalDate(2026, 12, 30));
      expect(call.dueTimeMinutes, 17 * 60);
      expect(paint.priority, Priority.none);
      expect(paint.tags, ['Errands']);
      expect(paint.subtasks.map((s) => s.title), [
        'Buy brushes (tomorrow)',
        'Ask Ali',
      ]);
      expect(
        paint.notes,
        'Deadline: 2027-01-05\n'
        'Buy brushes: The big ones\n'
        'Buy brushes: Not the cheap ones',
      );
    });

    test('a date that cannot be read stays in the notes', () {
      final import = _read('$_header\ntask,x,,4,1,,,jeden Montag,de,,,,,,\n');
      expect(import.unread, 1);
      expect(import.tasks.single.notes, 'jeden Montag');
      expect(import.tasks.single.dueDate, isNull);
    });

    test('a file saved again by a spreadsheet, with semicolons', () {
      final import = _read('TYPE;CONTENT;PRIORITY\ntask;a, b;2\n');
      expect(import.tasks.single.title, 'a, b');
      expect(import.tasks.single.priority, Priority.medium);
    });

    test('reading it again gives the same keys, also for equal tasks', () {
      const file =
          '$_header\ntask,Milk,,4,1,,,,,,,,,,\ntask,Milk,,4,1,,,,,,,,,,\n';
      final keys = [for (final t in _read(file).tasks) t.key];
      expect(keys.toSet(), hasLength(2));
      expect([for (final t in _read(file).tasks) t.key], keys);
    });

    const dates = {
      '2026-12-05': '2026-12-05',
      '2026-12-05T17:30:00Z': '2026-12-05 17:30',
      '5 Dec 2025': '2025-12-05',
      'Dec 5 2025 5pm': '2025-12-05 17:00',
      'Jan 5': '2027-01-05',
      'today': '2026-12-26',
      'tomorrow at 9:00': '2026-12-27 09:00',
      'every day': '2026-12-26 FREQ=DAILY',
      'daily': '2026-12-26 FREQ=DAILY',
      'every morning': '2026-12-26 09:00 FREQ=DAILY',
      'every! 3 days': '2026-12-26 FREQ=DAILY;INTERVAL=3',
      'Every Mon, Wed and Fri at 5pm':
          '2026-12-28 17:00 FREQ=WEEKLY;BYDAY=MO,WE,FR',
      'every other monday 9:00':
          '2026-12-28 09:00 FREQ=WEEKLY;INTERVAL=2;BYDAY=MO',
      'every weekday': '2026-12-28 FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR',
      'every week': '2026-12-26 FREQ=WEEKLY',
      'every 2 months': '2026-12-26 FREQ=MONTHLY;INTERVAL=2',
      'every quarter': '2026-12-26 FREQ=MONTHLY;INTERVAL=3',
      'every 15th': '2027-01-15 FREQ=MONTHLY;BYMONTHDAY=15',
      'every 3': '2027-01-03 FREQ=MONTHLY;BYMONTHDAY=3',
      'every last day': '2026-12-31 FREQ=MONTHLY;BYMONTHDAY=31',
      'every 2nd tuesday': '2027-01-12 FREQ=MONTHLY;BYDAY=2TU',
      'every last friday': '2027-01-29 FREQ=MONTHLY;BYDAY=-1FR',
      'every 5 march': '2027-03-05 FREQ=YEARLY',
      'every jan 5': '2027-01-05 FREQ=YEARLY',
      'every year': '2026-12-26 FREQ=YEARLY',
      'every day starting 2027-02-01': '2027-02-01 FREQ=DAILY',
      'every day until 2027-02-01': '2026-12-26 FREQ=DAILY;UNTIL=20270201',
      'every blue moon': null,
      'every 0 days': null,
      'every 32': null,
      '2026-02-30': null,
      'someday': null,
    };
    for (final MapEntry(key: text, value: expected) in dates.entries) {
      test('"$text"', () {
        final read = readTodoistDate(text, now: _now);
        final minutes = read?.minutes;
        final rule = read?.rule?.toString().split(';').skip(1).join(';');
        expect(
          read == null
              ? null
              : [
                  read.date.toIso(),
                  if (minutes != null)
                    '${'${minutes ~/ 60}'.padLeft(2, '0')}:'
                        '${'${minutes % 60}'.padLeft(2, '0')}',
                  ?rule,
                ].join(' '),
          expected,
        );
      });
    }
  });

  group('Google Tasks', () {
    test('lists, subtasks, done and deleted tasks', () {
      final import = _read(
        jsonEncode({
          'kind': 'tasks#taskLists',
          'items': [
            {
              'kind': 'tasks#tasks',
              'title': 'My Tasks',
              'items': [
                {
                  'id': 'b',
                  'title': 'Tickets',
                  'parent': 'a',
                  'status': 'completed',
                  'due': '2027-01-02T00:00:00.000Z',
                  'notes': 'Two',
                },
                {
                  'id': 'a',
                  'title': 'Trip',
                  'status': 'needsAction',
                  'due': '2027-01-05T00:00:00.000Z',
                  'links': [
                    {'link': 'https://example.com'},
                  ],
                },
                {
                  'id': 'c',
                  'title': 'Old',
                  'status': 'completed',
                  'completed': '2026-01-01T10:00:00.000Z',
                },
                {'id': 'd', 'title': 'Gone', 'deleted': true},
                {'id': 'e', 'title': ''},
                {'id': 'f', 'title': 'Lost', 'parent': 'zz'},
              ],
            },
            {'title': 'Empty'},
          ],
        }),
        file: 'Tasks.json',
      );
      expect(import.source, ImportSource.googleTasks);
      final [trip, old, lost] = import.tasks;
      expect(trip.key, 'a');
      expect(trip.dueDate, LocalDate(2027, 1, 5));
      expect(trip.dueTimeMinutes, isNull);
      expect(trip.category, 'My Tasks');
      expect(trip.notes, 'https://example.com\nTickets: Two');
      expect(trip.subtasks, [(title: 'Tickets (2027-01-02)', done: true)]);
      expect(old.done, isTrue);
      expect(old.completedAt, DateTime.utc(2026, 1, 1, 10));
      expect(lost.title, 'Lost');
    });
  });

  group('calendar files', () {
    test('to-dos with their subtasks', () {
      final import = _read(
        _ics(r'''
BEGIN:VTODO
UID:2
RELATED-TO:1
SUMMARY:Part
STATUS:COMPLETED
END:VTODO
BEGIN:VTODO
UID:1
SUMMARY:Essay\, long
DESCRIPTION:First\nsecond \; third
CATEGORIES:study,home\, office
PRIORITY:1
DUE;TZID=Asia/Tokyo:20261230T020000
BEGIN:VALARM
TRIGGER:-PT1H30M
END:VALARM
END:VTODO
'''),
      );
      final task = import.tasks.single;
      expect(task.title, 'Essay, long');
      expect(task.notes, 'First\nsecond ; third');
      expect(task.tags, ['study', 'home, office']);
      expect(task.priority, Priority.high);
      expect(task.category, 'Uni');
      expect(task.dueDate, LocalDate(2026, 12, 29));
      expect(task.dueTimeMinutes, 20 * 60);
      expect(task.reminders, [90]);
      expect(task.subtasks, [(title: 'Part', done: true)]);
    });

    test('coming events; past, cancelled and moved ones are left out', () {
      final import = _read(
        _ics('''
BEGIN:VEVENT
UID:a
SUMMARY:Exam
LOCATION:Hall 3
DTSTART:20261228T060000Z
END:VEVENT
BEGIN:VEVENT
UID:b
SUMMARY:Over
DTSTART;VALUE=DATE:20261225
END:VEVENT
BEGIN:VEVENT
UID:c
SUMMARY:Off
STATUS:CANCELLED
DTSTART;VALUE=DATE:20261230
END:VEVENT
BEGIN:VEVENT
UID:a
SUMMARY:Moved
RECURRENCE-ID:20261228T060000Z
DTSTART:20261229T060000Z
END:VEVENT
BEGIN:VEVENT
UID:d
SUMMARY:Ended
DTSTART;VALUE=DATE:20260101
RRULE:FREQ=WEEKLY;UNTIL=20260601
END:VEVENT
BEGIN:VTODO
UID:e
SUMMARY:Late but open
DUE;VALUE=DATE:20261201
END:VTODO
'''),
      );
      expect(import.leftOut, 4);
      expect(import.tasks.map((t) => t.title), ['Exam', 'Late but open']);
      expect(import.tasks.first.dueTimeMinutes, 9 * 60);
      expect(import.tasks.first.notes, 'Hall 3');
    });

    test('a long line goes on in the next', () {
      final import = _read(
        'BEGIN:VCALENDAR\nBEGIN:VTODO\nSUMMARY:Wri\n te it\nEND:VTODO\nEND:VCALENDAR',
        file: 'home.ics',
      );
      expect(import.tasks.single.title, 'Write it');
      expect(import.tasks.single.category, 'home');
    });

    test('alarms of an all-day event count from the all-day time', () {
      final task = _event(
        'DTSTART;VALUE=DATE:20270101\n'
        'BEGIN:VALARM\nTRIGGER:-PT15H\nEND:VALARM\n'
        'BEGIN:VALARM\nTRIGGER:PT9H\nEND:VALARM\n'
        'BEGIN:VALARM\nTRIGGER:PT20H\nEND:VALARM',
      );
      expect(task.reminders, [0, 24 * 60]);
    });

    const rules = {
      // The next date from today on; the series keeps its start.
      'DTSTART:20261201T090000|FREQ=WEEKLY;BYDAY=TU,TH;WKST=SU':
          '2026-12-29 DTSTART=20261201;FREQ=WEEKLY;BYDAY=TU,TH',
      'DTSTART:20261201T090000|FREQ=WEEKLY;INTERVAL=2;COUNT=9':
          '2026-12-29 DTSTART=20261201;FREQ=WEEKLY;INTERVAL=2;COUNT=9',
      'DTSTART:20261201T090000|FREQ=DAILY;BYDAY=MO':
          '2026-12-28 DTSTART=20261201;FREQ=WEEKLY;BYDAY=MO',
      'DTSTART:20261208T090000|FREQ=MONTHLY;BYDAY=TU;BYSETPOS=2':
          '2027-01-12 DTSTART=20261208;FREQ=MONTHLY;BYDAY=2TU',
      'DTSTART:20261130T090000|FREQ=MONTHLY;BYMONTHDAY=-1':
          '2026-12-31 DTSTART=20261130;FREQ=MONTHLY;BYMONTHDAY=31',
      'DTSTART;VALUE=DATE:20200305|FREQ=YEARLY;BYMONTH=3;BYMONTHDAY=5':
          '2027-03-05 DTSTART=20200305;FREQ=YEARLY',
      // 22:00 UTC on Monday is Tuesday here.
      'DTSTART:20261207T220000Z|FREQ=WEEKLY;BYDAY=MO;UNTIL=20270131T220000Z':
          '2026-12-29 DTSTART=20261208;FREQ=WEEKLY;BYDAY=TU;UNTIL=20270201',
    };
    for (final MapEntry(key: text, value: expected) in rules.entries) {
      test(text, () {
        final [start, rule] = text.split('|');
        final task = _event('$start\nRRULE:$rule');
        expect('${task.dueDate!.toIso()} ${task.rule}', expected);
      });
    }

    test('a repeat Taskwise does not have stays in the notes', () {
      for (final rule in [
        'FREQ=HOURLY',
        'FREQ=MONTHLY;BYDAY=5MO',
        'FREQ=MONTHLY;BYMONTHDAY=1,15',
        'FREQ=YEARLY;BYDAY=1MO',
        'FREQ=WEEKLY;BYHOUR=9',
      ]) {
        final task = _event('DTSTART:20261201T090000\nRRULE:$rule');
        expect(task.rule, isNull, reason: rule);
        expect(task.notes, 'RRULE:$rule');
        expect(task.dueDate, LocalDate(2026, 12, 1));
      }
    });
  });

  test('other files are refused', () {
    for (final text in [
      '',
      'hello',
      'a,b\n1,2',
      '{}',
      '{"format":"taskwise-backup","records":[]}',
      '{broken',
      '[1]',
    ]) {
      expect(() => _read(text), throwsFormatException, reason: text);
    }
  });
}
