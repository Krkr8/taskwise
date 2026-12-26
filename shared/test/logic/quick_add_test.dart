import 'package:taskwise_shared/taskwise_shared.dart';
import 'package:test/test.dart';

/// Saturday, 26 December 2026, 14:00.
final _now = DateTime(2026, 12, 26, 14);

/// The line as "title | date time", or just the title.
String _read(String line, {DateTime? now, WeekStart? weekStart}) {
  final q = readQuickAdd(
    line,
    now: now ?? _now,
    weekStart: weekStart ?? WeekStart.sunday,
  );
  if (q.dueDate == null) {
    expect(q.dueTimeMinutes, isNull);
    return q.title;
  }
  final minutes = q.dueTimeMinutes;
  final time = minutes == null
      ? ''
      : ' ${'${minutes ~/ 60}'.padLeft(2, '0')}:'
            '${'${minutes % 60}'.padLeft(2, '0')}';
  return '${q.title} | ${q.dueDate}$time';
}

void _all(Map<String, String> lines) {
  for (final MapEntry(key: line, value: expected) in lines.entries) {
    test(line, () => expect(_read(line), expected));
  }
}

void main() {
  group('English dates', () {
    _all({
      'Math homework tomorrow 5pm': 'Math homework | 2026-12-27 17:00',
      'Buy milk today': 'Buy milk | 2026-12-26',
      'Buy milk TOMORROW.': 'Buy milk | 2026-12-27',
      'Call Sam, tomorrow': 'Call Sam | 2026-12-27',
      'Call Sam - tomorrow': 'Call Sam | 2026-12-27',
      'Deadline: tmrw': 'Deadline | 2026-12-27',
      'Pack bags the day after tomorrow': 'Pack bags | 2026-12-28',
      'Pack bags day after tomorrow at noon': 'Pack bags | 2026-12-28 12:00',
      // Today is a Saturday, so Saturday is the next one.
      'Clean the car saturday': 'Clean the car | 2027-01-02',
      'Clean the car on Sunday': 'Clean the car | 2026-12-27',
      'Report due by Friday': 'Report | 2027-01-01',
      'Report this Friday': 'Report | 2027-01-01',
      'Report next Friday': 'Report | 2027-01-01',
      'Report next week': 'Report | 2026-12-27',
      'Report next month': 'Report | 2027-01-01',
      'Pay rent in 3 days': 'Pay rent | 2026-12-29',
      'Pay rent in two weeks': 'Pay rent | 2027-01-09',
      'Pay rent in a month': 'Pay rent | 2027-01-26',
      'Dentist 5 January': 'Dentist | 2027-01-05',
      'Dentist on Jan 5th at 9:30am': 'Dentist | 2027-01-05 09:30',
      'Party 31 dec': 'Party | 2026-12-31',
      'Party on the 31st of dec': 'Party | 2026-12-31',
      'Party on the 31st of dec 2027 at 8 pm': 'Party | 2027-12-31 20:00',
      'Passport March 3 2028': 'Passport | 2028-03-03',
      'Passport 2028-03-03': 'Passport | 2028-03-03',
    });
  });

  group('English times', () {
    _all({
      // No date: today if it's still to come, else tomorrow.
      'Call Sam 5pm': 'Call Sam | 2026-12-26 17:00',
      'Call Sam at 5': 'Call Sam | 2026-12-26 17:00',
      'Call Sam @5pm': 'Call Sam | 2026-12-26 17:00',
      'Call Sam at 5:30 p.m.': 'Call Sam | 2026-12-26 17:30',
      'Call Sam at 9am': 'Call Sam | 2026-12-27 09:00',
      'Call Sam at 9': 'Call Sam | 2026-12-26 21:00',
      'Call Sam at 1': 'Call Sam | 2026-12-27 13:00',
      'Call Sam 17:30': 'Call Sam | 2026-12-26 17:30',
      'Call Sam at 05:30': 'Call Sam | 2026-12-27 05:30',
      "Call Sam at 6 o'clock": 'Call Sam | 2026-12-26 18:00',
      'Call Sam 12am': 'Call Sam | 2026-12-27 00:00',
      // With a date, the usual hours of a day.
      'Call Sam tomorrow at 9': 'Call Sam | 2026-12-27 09:00',
      'Call Sam tomorrow at 5': 'Call Sam | 2026-12-27 17:00',
      'Call Sam tomorrow 5:30': 'Call Sam | 2026-12-27 17:30',
      'Call Sam at 5pm tomorrow': 'Call Sam | 2026-12-27 17:00',
      'Call Sam fri 5pm': 'Call Sam | 2027-01-01 17:00',
      'Call Sam today at 9am': 'Call Sam | 2026-12-26 09:00',
      'Call Sam tonight at 8': 'Call Sam | 2026-12-26 20:00',
      'Call Sam tonight at 1am': 'Call Sam | 2026-12-27 01:00',
      'Call Sam tonight': 'Call Sam | 2026-12-26',
      'Call back in 2 hours': 'Call back | 2026-12-26 16:00',
      'Call back in an hour': 'Call back | 2026-12-26 15:00',
      'Call back in 45 minutes': 'Call back | 2026-12-26 14:45',
      'Call back in 11 hours': 'Call back | 2026-12-27 01:00',
    });
  });

  group('at the start, or in two places', () {
    _all({
      'Tomorrow call Sam': 'call Sam | 2026-12-27',
      'Tomorrow at 5pm call Sam': 'call Sam | 2026-12-27 17:00',
      'Tomorrow call Sam at 5pm': 'call Sam | 2026-12-27 17:00',
      'On Friday, call Sam': 'call Sam | 2027-01-01',
      'In 3 days call Sam': 'call Sam | 2026-12-29',
      'Lunch at 1pm with Sam tomorrow': 'Lunch with Sam | 2026-12-27 13:00',
      'Lunch tomorrow with Sam at 1pm': 'Lunch with Sam | 2026-12-27 13:00',
      'Tomorrow lunch at 1pm with Sam': 'lunch with Sam | 2026-12-27 13:00',
    });
  });

  group('stays in the title', () {
    for (final line in [
      'tomorrow',
      'tomorrow 5pm',
      'Friday at 5pm',
      'Water the plants every Monday',
      'Buy food for tomorrow',
      'Buy food for Friday at the market at 5pm',
      'Notes from today',
      'Open until 5pm',
      'Shop on Black Friday',
      'Conference Monday - Friday',
      'Move the meeting from Monday to Tuesday',
      'Sunday roast recipe',
      'Watch the sun',
      'Where she sat',
      'Read John 3:16',
      'Bread 2.50',
      'Buy 5',
      'Step 5 of 9',
      'Sell 2 in 1',
      'Order 66 may',
      'Party 31 feb',
      'Photos 2024-01-01',
      'Shift 5-6pm',
      'Room 25:70',
      'Try 17am',
      'Paint in 0 days',
      '-- tomorrow',
    ]) {
      test(line, () => expect(_read(line), line));
    }
    test('a long pasted line is still read quickly', () {
      final long = List.filled(5000, 'tomorrow at 5pm').join(' x ');
      final watch = Stopwatch()..start();
      readQuickAdd('$long tomorrow', now: _now);
      expect(watch.elapsedMilliseconds, lessThan(1000));
    });
    test('spaces around the title go', () {
      expect(_read('  Buy   milk '), 'Buy   milk');
      expect(_read('   '), '');
    });
  });

  group('Arabic', () {
    _all({
      'واجب الرياضيات غدا الساعة 5 مساء': 'واجب الرياضيات | 2026-12-27 17:00',
      'واجب الرياضيات غدًا الساعة ٥ مساءً': 'واجب الرياضيات | 2026-12-27 17:00',
      'اتصل بسام اليوم': 'اتصل بسام | 2026-12-26',
      'اتصل بسام بكرة الساعة ٩': 'اتصل بسام | 2026-12-27 09:00',
      'اتصل بسام باجر': 'اتصل بسام | 2026-12-27',
      'اتصل بسام بعد غد': 'اتصل بسام | 2026-12-28',
      'اتصل بسام يوم الخميس': 'اتصل بسام | 2026-12-31',
      'اتصل بسام الأحد القادم': 'اتصل بسام | 2026-12-27',
      'اتصل بسام الاربعاء ٥:٣٠ م': 'اتصل بسام | 2026-12-30 17:30',
      'اتصل بسام الساعة 5 العصر': 'اتصل بسام | 2026-12-26 17:00',
      'اتصل بسام الساعة 9 ص': 'اتصل بسام | 2026-12-27 09:00',
      'اتصل بسام الليلة الساعة 10': 'اتصل بسام | 2026-12-26 22:00',
      'اتصل بسام بعد ساعتين': 'اتصل بسام | 2026-12-26 16:00',
      'اتصل بسام بعد نصف ساعة': 'اتصل بسام | 2026-12-26 14:30',
      'ادفع الإيجار بعد ٣ أيام': 'ادفع الإيجار | 2026-12-29',
      'ادفع الإيجار بعد أسبوع': 'ادفع الإيجار | 2027-01-02',
      'ادفع الإيجار الأسبوع القادم': 'ادفع الإيجار | 2026-12-27',
      'ادفع الإيجار الشهر القادم': 'ادفع الإيجار | 2027-01-01',
      'موعد الطبيب ٥ كانون الثاني': 'موعد الطبيب | 2027-01-05',
      'موعد الطبيب 5 يناير 2028': 'موعد الطبيب | 2028-01-05',
      'موعد الطبيب في 3 آذار الساعة 10 صباحاً':
          'موعد الطبيب | 2027-03-03 10:00',
      'غداً اتصل بسام': 'اتصل بسام | 2026-12-27',
      'يوم الخميس اتصل بسام، الساعة ٥': 'اتصل بسام | 2026-12-31 17:00',
      // Part of the title.
      'كل يوم خميس': 'كل يوم خميس',
      'اسق النباتات كل الخميس': 'اسق النباتات كل الخميس',
      'صلاة الجمعة': 'صلاة الجمعة',
      'ملاحظات من اليوم': 'ملاحظات من اليوم',
      'مفتوح حتى الساعة 5': 'مفتوح حتى الساعة 5',
    });
  });

  group('the calendar', () {
    test('next Friday is in the next week, whatever day that starts on', () {
      final tuesday = DateTime(2026, 12, 22, 9);
      expect(_read('Report friday', now: tuesday), 'Report | 2026-12-25');
      for (final start in WeekStart.values) {
        // Friday the 1st is in the next week, also when it starts on Saturday.
        expect(
          _read('Report next friday', now: tuesday, weekStart: start),
          'Report | 2027-01-01',
        );
      }
      expect(
        _read('Report next week', now: tuesday, weekStart: WeekStart.monday),
        'Report | 2026-12-28',
      );
    });

    test('a month later keeps to the end of a shorter month', () {
      expect(
        _read('Pay in 1 month', now: DateTime(2027, 1, 31, 9)),
        'Pay | 2027-02-28',
      );
      expect(
        _read('Pay in 2 months', now: DateTime(2026, 12, 31, 9)),
        'Pay | 2027-02-28',
      );
    });

    test('a day without a year is the next one that comes', () {
      expect(_read('Party 26 dec'), 'Party | 2026-12-26');
      expect(_read('Party 25 dec'), 'Party | 2027-12-25');
      expect(
        _read('Party 29 feb', now: DateTime(2027, 5, 1)),
        'Party | 2028-02-29',
      );
    });

    test('a time that has just come is for tomorrow', () {
      final five = DateTime(2026, 12, 26, 17);
      expect(_read('Call 5pm', now: five), 'Call | 2026-12-27 17:00');
      expect(_read('Call at 5', now: five), 'Call | 2026-12-27 17:00');
    });
  });
}
