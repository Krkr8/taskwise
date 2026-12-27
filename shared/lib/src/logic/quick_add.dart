import 'dart:math';

import '../models/enums.dart';
import '../models/local_date.dart';
import 'task_grouping.dart';
import 'text_fold.dart';

/// What quick add made of a typed line: the title, and when the task is due
/// if the line said so.
final class QuickAdd {
  const QuickAdd({required this.title, this.dueDate, this.dueTimeMinutes});

  final String title;
  final LocalDate? dueDate;

  /// Minutes after local midnight; null means all day (or no due date).
  final int? dueTimeMinutes;
}

/// Reads a date and a time out of a quick-add line, in English and Arabic:
/// "Math homework tomorrow 5pm" is "Math homework", due tomorrow at 17:00.
///
/// The words are only taken from where people put them: at the end, or at the
/// start for the plain ones ("Tomorrow call Sam"). Once one half is found
/// there, the other half may stand in the middle ("Lunch at 1pm with Sam
/// tomorrow"). Anything unsure stays in the title, and the app shows what was
/// read before the task is added.
///
/// [now] is the local time. A weekday is the coming one, never today; "next
/// Friday" is the one in the next week, which starts on [weekStart].
QuickAdd readQuickAdd(
  String text, {
  required DateTime now,
  WeekStart weekStart = WeekStart.sunday,
}) => _Reader(text, now, weekStart).read();

/// One word of the line: where it is, and how it's compared.
typedef _Word = ({int start, int end, String text});

/// A date in the line. [minutes] is set when it brings its own time ("in 2
/// hours").
final class _Day {
  const _Day(
    this.date, {
    this.minutes,
    this.evening = false,
    this.weak = false,
    this.opens = true,
  });

  final LocalDate date;
  final int? minutes;

  /// "Tonight": its hours are the evening's.
  final bool evening;

  /// Too short to count without a time next to it ("sat", "sun").
  final bool weak;

  /// Whether it may stand at the start of the line. A bare weekday may not:
  /// "Sunday roast recipe".
  final bool opens;
}

enum _Half { morning, afternoon, night }

/// A clock time in the line.
final class _Clock {
  const _Clock(
    this.hour,
    this.minute, {
    this.half,
    this.exact = false,
    this.weak = false,
    this.clear = true,
  });

  final int hour;
  final int minute;
  final _Half? half;

  /// Typed the 24-hour way ("17:30", "05:30").
  final bool exact;

  /// Only a time when a date stands next to it: "3:16" can be many things.
  final bool weak;

  /// Whether it's a time wherever it stands. "At 5" isn't.
  final bool clear;

  /// Minutes after midnight. Without am or pm, 7 to 11 are in the morning and
  /// the rest in the afternoon, unless that has passed ([after], for today).
  int minutesOfDay({int? after, bool evening = false}) {
    if (exact) return hour * 60 + minute;
    final early = hour % 12 * 60 + minute;
    final late = early + 12 * 60;
    switch (half) {
      case _Half.morning:
        return early;
      case _Half.afternoon:
        return late;
      case _Half.night:
        return hour % 12 >= 5 ? late : early;
      case null:
        if (evening) return hour % 12 >= 5 ? late : early;
        final usual = hour >= 7 && hour < 12 ? early : late;
        return after != null && usual <= after && late > after ? late : usual;
    }
  }
}

typedef _Phrase = ({int start, int end, _Day? day, _Clock? clock});

final class _Reader {
  _Reader(this.line, this.now, this.weekStart)
    : words = [
        for (final m in _wordPattern.allMatches(line))
          (start: m.start, end: m.end, text: _comparable(m[0]!)),
      ];

  final String line;
  final DateTime now;
  final WeekStart weekStart;
  final List<_Word> words;

  late final LocalDate today = LocalDate.fromDateTime(now);

  static String _comparable(String word) =>
      foldText(word)
          .replaceFirst(_punctuation, '')
          .replaceFirstMapped(_dottedHalf, (m) => '${m[1]}m');

  static final _wordPattern = RegExp(r'\S+');
  static final _punctuation = RegExp(r'[,.;!?،؛؟]+$');
  static final _dottedHalf = RegExp(r'([ap])\.m$');

  /// No phrase has more words, so a long pasted line stays quick to read.
  static const _longest = 12;

  /// The word at [i], or '' past the end.
  String at(int i) => i < words.length ? words[i].text : '';

  QuickAdd read() {
    final all = words.length;
    final asTyped = QuickAdd(title: line.trim());

    var found = _phraseBefore(all);
    if (found != null && _belongsToTitle(found)) found = null;
    found ??= _phraseAtStart();
    if (found == null) return asTyped;

    // The other half may stand elsewhere in the line.
    _Phrase? other;
    if (found.clock == null && found.day?.minutes == null) {
      other = _elsewhere(found, (p) => p.day == null && p.clock!.clear);
      if (other != null && _belongsToTitle(other)) other = null;
    } else if (found.day == null) {
      other = _elsewhere(found, (p) => p.clock == null);
      // "Food for Friday, order at 5pm": not today, so better not to guess.
      if (other != null && _belongsToTitle(other)) return asTyped;
    }

    final title = _without(found, other);
    if (title.isEmpty) return asTyped;
    final (date, minutes) = _settle(
      found.day ?? other?.day,
      found.clock ?? other?.clock,
    );
    return QuickAdd(title: title, dueDate: date, dueTimeMinutes: minutes);
  }

  /// The longest phrase that ends just before word [end], leaving a title.
  _Phrase? _phraseBefore(int end) {
    for (var i = max(1, end - _longest); i < end; i++) {
      if (_phrase(i, end) case final phrase?) return phrase;
    }
    return null;
  }

  /// The longest phrase at the start of the line, leaving a title.
  _Phrase? _phraseAtStart() {
    for (var end = min(words.length - 1, _longest); end > 0; end--) {
      if (_phrase(0, end) case final phrase? when phrase.day?.opens ?? false) {
        return phrase;
      }
    }
    return null;
  }

  /// The first, longest phrase [wanted] in the rest of the line.
  _Phrase? _elsewhere(_Phrase found, bool Function(_Phrase) wanted) {
    final from = found.start == 0 ? found.end : 0;
    final to = found.start == 0 ? words.length : found.start;
    for (var i = from; i < to; i++) {
      for (var end = min(to, i + _longest); end > i; end--) {
        if (_phrase(i, end) case final phrase? when wanted(phrase)) {
          return phrase;
        }
      }
    }
    return null;
  }

  /// Whether the words before [phrase] make it part of the title: "every
  /// Monday", "notes from today", "Black Friday", "Monday - Friday".
  bool _belongsToTitle(_Phrase phrase) {
    if (phrase.start == 0) return false;
    final before = at(phrase.start - 1);
    if (_ties.contains(before)) return true;
    if (_weekdays.containsKey(at(phrase.start))) {
      if (_namedDays.contains(before)) return true;
    }
    return _dashes.contains(before) &&
        _phraseBefore(phrase.start - 1)?.day != null;
  }

  /// The line without the phrases, and without the comma or dash that led to
  /// them.
  String _without(_Phrase found, _Phrase? other) {
    final cuts = [found, ?other]..sort((a, b) => a.start.compareTo(b.start));
    final parts = <String>[];
    var from = 0;
    for (final cut in cuts) {
      if (cut.start > from) {
        parts.add(line.substring(words[from].start, words[cut.start - 1].end));
      }
      from = cut.end;
    }
    if (from < words.length) {
      parts.add(line.substring(words[from].start, words.last.end));
    }
    return parts
        .join(' ')
        .replaceFirst(RegExp(r'[\s,;:،؛–—-]+$'), '')
        .replaceFirst(RegExp(r'^[\s,;:،؛–—-]+'), '');
  }

  (LocalDate, int?) _settle(_Day? day, _Clock? clock) {
    if (clock == null) return (day!.date, day.minutes);
    final passed = now.hour * 60 + now.minute;
    final evening = day?.evening ?? false;
    final minutes = clock.minutesOfDay(
      after: day == null || day.date == today ? passed : null,
      evening: evening,
    );
    if (day == null) {
      return (minutes > passed ? today : today.addDays(1), minutes);
    }
    // "Tonight at 1am" is after midnight.
    if (evening && minutes < 5 * 60) return (day.date.addDays(1), minutes);
    return (day.date, minutes);
  }

  /// The words from [start] to [end] as a date, a time, or both, if they are
  /// nothing else.
  _Phrase? _phrase(int start, int end) {
    _Phrase phrase(_Day? day, _Clock? clock) =>
        (start: start, end: end, day: day, clock: clock);
    for (final (day, next) in _days(start)) {
      if (next == end && !day.weak) return phrase(day, null);
      if (next >= end || day.minutes != null) continue;
      for (final (clock, last) in _clocks(next)) {
        if (last == end) return phrase(day, clock);
      }
    }
    for (final (clock, next) in _clocks(start)) {
      if (next == end && !clock.weak) return phrase(null, clock);
      if (next >= end) continue;
      for (final (day, last) in _days(next)) {
        if (last == end && day.minutes == null) return phrase(day, clock);
      }
    }
    return null;
  }

  /// The dates that start at word [from], each with the word after it.
  Iterable<(_Day, int)> _days(int from) sync* {
    var i = from;
    if (at(i) == 'due') i++;
    if (const {'on', 'by', 'في', 'بتاريخ'}.contains(at(i))) i++;
    final next = at(i) == 'next';
    if (next || at(i) == 'this') i++;
    if (at(i) == 'يوم') i++;
    // "Fri" and a weekday at the start of the line need such a word.
    final led = i > from;
    final word = at(i);

    if (_weekdays[word] ?? _shortWeekdays[word] case final weekday?) {
      final coming = _comingWords.contains(at(i + 1));
      final weekStartsOn = startOfWeek(today, weekStart);
      final date = next
          ? weekStartsOn.addDays(7 + (weekday - weekStart.weekday) % 7)
          : today.addDays(1 + (weekday - today.weekday - 1) % 7);
      yield (
        _Day(
          date,
          weak: !led && _shortWeekdays.containsKey(word),
          opens: led || coming,
        ),
        coming ? i + 2 : i + 1,
      );
    }
    if (next && word == 'week' ||
        word == 'الاسبوع' && _comingWords.contains(at(i + 1))) {
      final date = startOfWeek(today, weekStart).addDays(7);
      yield (_Day(date), next ? i + 1 : i + 2);
    }
    if (next && word == 'month' ||
        word == 'الشهر' && _comingWords.contains(at(i + 1))) {
      final date = _monthsAhead(1);
      yield (_Day(LocalDate(date.year, date.month, 1)), next ? i + 1 : i + 2);
    }
    if (next) return;

    if (_todayWords.contains(word)) yield (_Day(today), i + 1);
    if (_tonightWords.contains(word)) {
      yield (_Day(today, evening: true), i + 1);
    }
    if (_tomorrowWords.contains(word)) yield (_Day(today.addDays(1)), i + 1);
    final the = word == 'the' ? 1 : 0;
    if (at(i + the) == 'day' &&
        at(i + the + 1) == 'after' &&
        _tomorrowWords.contains(at(i + the + 2))) {
      yield (_Day(today.addDays(2)), i + the + 3);
    }
    if (word == 'بعد' &&
        (_tomorrowWords.contains(at(i + 1)) ||
            const {'غد', 'الغد'}.contains(at(i + 1)))) {
      yield (_Day(today.addDays(2)), i + 2);
    }
    if (!led) yield* _ahead(i);
    yield* _calendarDates(i + the, opens: led);
  }

  /// "In 3 days", "in an hour", "بعد يومين".
  Iterable<(_Day, int)> _ahead(int i) sync* {
    final count = int.tryParse(at(i + 1)) ?? _counts[at(i + 1)];
    if (at(i) != 'in' && at(i) != 'بعد') return;
    if (count != null && count > 0 && count < 1000) {
      if (_units[at(i + 2)] case final unit?) yield (_in(count, unit), i + 3);
    }
    if (at(i) == 'in') return;
    if (_units[at(i + 1)] case final unit?) yield (_in(1, unit), i + 2);
    if (_pairs[at(i + 1)] case final unit?) yield (_in(2, unit), i + 2);
    if (at(i + 1) == 'نصف' && at(i + 2) == 'ساعه') {
      yield (_in(30, _Unit.minute), i + 3);
    }
  }

  _Day _in(int count, _Unit unit) {
    switch (unit) {
      case _Unit.day:
        return _Day(today.addDays(count));
      case _Unit.week:
        return _Day(today.addDays(7 * count));
      case _Unit.month:
        return _Day(_monthsAhead(count));
      case _Unit.hour || _Unit.minute:
        final at = now.add(
          unit == _Unit.hour
              ? Duration(hours: count)
              : Duration(minutes: count),
        );
        return _Day(
          LocalDate.fromDateTime(at),
          minutes: at.hour * 60 + at.minute,
        );
    }
  }

  /// This day of the month [count] months later, or that month's last day.
  LocalDate _monthsAhead(int count) {
    final last = DateTime.utc(today.year, today.month + count + 1, 0);
    return LocalDate(
      last.year,
      last.month,
      today.day < last.day ? today.day : last.day,
    );
  }

  /// "26 December", "Dec 26th 2027", "٢٦ كانون الأول", "2026-12-26".
  Iterable<(_Day, int)> _calendarDates(int i, {required bool opens}) sync* {
    if (_isoDate.hasMatch(at(i))) {
      final [year, month, day] = [...at(i).split('-').map(int.parse)];
      if (_date(year, month, day) case final date?) {
        yield (_Day(date, opens: opens), i + 1);
      }
      return;
    }
    var day = _dayOfMonth(at(i));
    int? month;
    var end = i;
    if (day != null) {
      end = at(i + 1) == 'of' ? i + 2 : i + 1;
      month = _months[at(end)];
      if (month == null) {
        month = _months['${at(end)} ${at(end + 1)}'];
        end++;
      }
      end++;
    } else {
      month = _months[at(i)];
      // Arabic says the day first.
      if (month != null && !_latin.hasMatch(at(i))) return;
      day = _dayOfMonth(at(i + 1));
      end = i + 2;
    }
    if (day == null || month == null) return;
    if (_year.hasMatch(at(end))) {
      if (_date(int.parse(at(end)), month, day) case final date?) {
        yield (_Day(date, opens: opens), end + 1);
      }
      return;
    }
    // Without a year: the next one that comes.
    final date =
        _date(today.year, month, day) ?? _date(today.year + 1, month, day);
    if (date != null) yield (_Day(date, opens: opens), end);
  }

  static int? _dayOfMonth(String word) {
    final m = _dayPattern.firstMatch(word);
    return m == null ? null : int.parse(m[1]!);
  }

  static final _isoDate = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static final _dayPattern = RegExp(r'^(\d{1,2})(?:st|nd|rd|th)?$');
  static final _year = RegExp(r'^20\d\d$');
  static final _latin = RegExp('^[a-z]');

  /// The date, or null if it doesn't exist or has passed: an old date in a
  /// title names something, it isn't when the task is due.
  LocalDate? _date(int year, int month, int day) {
    final last = DateTime.utc(year, month + 1, 0).day;
    if (month < 1 || month > 12 || day < 1 || day > last) return null;
    final date = LocalDate(year, month, day);
    return date.isBefore(today) ? null : date;
  }

  /// The clock times that start at word [from], each with the word after it.
  Iterable<(_Clock, int)> _clocks(int from) sync* {
    var i = from;
    // "At 5" is an hour; "by 5" may be anything.
    var hours = at(i) == 'at';
    if (const {'at', 'by', 'في', 'عند', 'ع', 'علي'}.contains(at(i))) i++;
    if (at(i) == 'الساعه') {
      hours = true;
      i++;
    }
    var word = at(i);
    if (word.startsWith('@')) {
      hours = true;
      word = word.length == 1 ? at(++i) : word.substring(1);
    }
    final led = hours || i > from;
    if (word == 'noon') {
      yield (const _Clock(12, 0, exact: true), i + 1);
      return;
    }

    final m = _clockPattern.firstMatch(word);
    if (m == null) return;
    final hour = int.parse(m[1]!);
    final minute = int.parse(m[3] ?? '0');
    if (hour > 23 || minute > 59) return;
    var end = i + 1;
    var half = _halves[m[4]];
    if (half == null) {
      if (const {"o'clock", 'oclock', 'o’clock'}.contains(at(end))) {
        hours = true;
        end++;
      }
      half = _halves[at(end)];
      if (half != null) end++;
    }
    final exact = hour == 0 || hour > 12 || m[1]!.startsWith('0');
    if (half != null) {
      // "17:30 م" is said twice, "17am" is no time.
      if (exact && (half == _Half.morning ? hour > 12 : hour == 0)) return;
      yield (_Clock(hour, minute, half: half, exact: hour > 12), end);
    } else if (m[3] == null) {
      if (hours) {
        yield (_Clock(hour, 0, exact: exact, clear: false), end);
      }
    } else if (m[2] == ':' || led) {
      yield (
        _Clock(hour, minute, exact: exact, weak: !led && m[1]!.length == 1),
        end,
      );
    }
  }

  static final _clockPattern = RegExp(
    r'^(\d{1,2})(?:([:.])(\d{2}))?(am|pm|ص|م)?$',
  );
}

enum _Unit { minute, hour, day, week, month }

// Every word below is written the way [foldText] leaves it: lower case, ا for
// أإآ, ه for ة, ي for ى and ئ, no vowel marks.

const _todayWords = {'today', 'اليوم'};
const _tonightWords = {'tonight', 'الليله'};
const _tomorrowWords = {
  'tomorrow', 'tmrw', 'tmr', //
  'غدا', 'بكره', 'بكرا', 'باجر', 'باچر',
};

const _weekdays = {
  'monday': 1, 'tuesday': 2, 'wednesday': 3, 'thursday': 4, //
  'friday': 5, 'saturday': 6, 'sunday': 7,
  'الاثنين': 1, 'الاتنين': 1, 'الثلاثاء': 2, 'الثلاثا': 2, //
  'الاربعاء': 3, 'الاربعا': 3, 'الخميس': 4, 'الجمعه': 5, 'السبت': 6,
  'الاحد': 7,
};

const _shortWeekdays = {
  'mon': 1, 'tue': 2, 'tues': 2, 'wed': 3, 'thu': 4, 'thur': 4, //
  'thurs': 4, 'fri': 5, 'sat': 6, 'sun': 7,
};

/// "The coming" after an Arabic weekday, week or month.
const _comingWords = {
  'القادم', 'القادمه', 'المقبل', 'المقبله', 'الجاي', 'الجايه', //
};

/// Words that tie a date to the words before it, so it isn't the due date:
/// "every Monday", "food for tomorrow", "notes from today".
const _ties = {
  'every', 'each', 'for', 'of', 'until', 'till', 'til', 'from', 'since', //
  'before', 'after', 'past', 'last', 'except', 'between', 'and', 'or', 'to',
  'than', 'vs', 'the', 'a', 'an',
  'كل', 'حتي', 'لغايه', 'لحد', 'من', 'منذ', 'قبل', 'بعد', 'الي', 'ليوم',
  'بيوم', 'بين', 'او', 'و',
};

/// Days with a name of their own: Black Friday, Good Friday, صلاة الجمعة.
const _namedDays = {
  'black', 'good', 'cyber', 'easter', 'palm', 'super', 'ash', //
  'صلاه', 'خطبه', 'سوره',
};

const _dashes = {'-', '–', '—'};

const _counts = {
  'a': 1, 'an': 1, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, //
  'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10,
};

const _units = {
  'minute': _Unit.minute, 'minutes': _Unit.minute, 'min': _Unit.minute, //
  'mins': _Unit.minute, 'hour': _Unit.hour, 'hours': _Unit.hour,
  'day': _Unit.day, 'days': _Unit.day, 'week': _Unit.week,
  'weeks': _Unit.week, 'month': _Unit.month, 'months': _Unit.month,
  'دقيقه': _Unit.minute, 'دقايق': _Unit.minute, 'ساعه': _Unit.hour,
  'ساعات': _Unit.hour, 'يوم': _Unit.day, 'يوما': _Unit.day,
  'ايام': _Unit.day, 'اسبوع': _Unit.week, 'اسبوعا': _Unit.week,
  'اسابيع': _Unit.week, 'شهر': _Unit.month, 'شهرا': _Unit.month,
  'اشهر': _Unit.month, 'شهور': _Unit.month,
};

/// Arabic says "two days" in one word.
const _pairs = {
  'دقيقتين': _Unit.minute, 'ساعتين': _Unit.hour, 'يومين': _Unit.day, //
  'اسبوعين': _Unit.week, 'شهرين': _Unit.month,
};

const _halves = {
  'am': _Half.morning, 'pm': _Half.afternoon, //
  'ص': _Half.morning, 'صباحا': _Half.morning, 'الصبح': _Half.morning,
  'فجرا': _Half.morning, 'الفجر': _Half.morning,
  'م': _Half.afternoon, 'مساء': _Half.afternoon, 'المساء': _Half.afternoon,
  'ظهرا': _Half.afternoon, 'الظهر': _Half.afternoon,
  'عصرا': _Half.afternoon, 'العصر': _Half.afternoon,
  'ليلا': _Half.night, 'بالليل': _Half.night,
};

/// Both sets of Arabic month names: the Levant's and Iraq's, and Egypt's.
const _months = {
  'january': 1, 'jan': 1, 'february': 2, 'feb': 2, 'march': 3, 'mar': 3, //
  'april': 4, 'apr': 4, 'may': 5, 'june': 6, 'jun': 6, 'july': 7, 'jul': 7,
  'august': 8, 'aug': 8, 'september': 9, 'sep': 9, 'sept': 9, 'october': 10,
  'oct': 10, 'november': 11, 'nov': 11, 'december': 12, 'dec': 12,
  'كانون الثاني': 1, 'شباط': 2, 'اذار': 3, 'نيسان': 4, 'ايار': 5,
  'حزيران': 6, 'تموز': 7, 'اب': 8, 'ايلول': 9, 'تشرين الاول': 10,
  'تشرين الثاني': 11, 'كانون الاول': 12,
  'يناير': 1, 'فبراير': 2, 'مارس': 3, 'ابريل': 4, 'مايو': 5, 'يونيو': 6,
  'يوليو': 7, 'اغسطس': 8, 'سبتمبر': 9, 'اكتوبر': 10, 'نوفمبر': 11,
  'ديسمبر': 12,
};
