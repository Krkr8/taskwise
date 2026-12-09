import 'package:taskwise_shared/taskwise_shared.dart';
import 'package:test/test.dart';

final _stamp = DateTime.utc(2026, 12, 9, 10);

// A semester from Sunday 1 February to Saturday 28 February 2026: four
// Mondays (2, 9, 16, 23) and four Wednesdays (4, 11, 18, 25).
final _semester = Semester(
  id: 'sem',
  name: 'Spring',
  colorValue: 1,
  start: LocalDate(2026, 2, 1),
  end: LocalDate(2026, 2, 28),
  totalCredits: 30,
  grading: GradingScale.preset(GradingSystem.bologna),
  updatedAt: _stamp,
);

const _monday = ClassTime(id: 'mo', weekday: 1, start: 600, end: 690);
const _wednesday = ClassTime(
  id: 'we',
  weekday: 3,
  start: 840,
  end: 930,
  room: '12',
);

Subject _subject({int? remind, int limit = 15, List<ClassTime>? times}) =>
    Subject(
      id: 'math',
      semesterId: 'sem',
      name: 'Maths',
      credits: 6,
      classTimes: times ?? const [_monday, _wednesday],
      absenceLimit: limit,
      remindMinutes: remind,
      updatedAt: _stamp,
    );

ClassMark _mark(LocalDate date, String slot, MarkState state) => ClassMark(
  id: '${date.toIso()}/$slot',
  subjectId: 'math',
  date: date,
  slotId: slot,
  state: state,
  updatedAt: _stamp,
);

GradeItem _item(String name, num full, {num? score, GradeKind? kind}) =>
    GradeItem(
      id: name,
      subjectId: 'math',
      name: name,
      kind: kind ?? GradeKind.quiz,
      score: score?.toDouble(),
      fullMark: full.toDouble(),
      updatedAt: _stamp,
    );

void main() {
  group('records', () {
    test('every type survives JSON, unknown values fall back', () {
      final subject = _subject(remind: 15);
      expect(Subject.fromJson(subject.toJson()), subject);
      expect(Semester.fromJson(_semester.toJson()), _semester);
      final mark = _mark(LocalDate(2026, 2, 2), 'mo', MarkState.absent);
      expect(ClassMark.fromJson(mark.toJson()), mark);
      final lecture = Lecture(
        id: 'l1',
        subjectId: 'math',
        title: 'Limits',
        date: LocalDate(2026, 2, 2),
        status: LectureStatus.studied,
        links: const ['https://example.com/limits.pdf'],
        updatedAt: _stamp,
      );
      expect(Lecture.fromJson(lecture.toJson()), lecture);
      final exam = _item('Final', 60, kind: GradeKind.finalExam).copyWith(
        date: () => LocalDate(2026, 2, 27),
        timeMinutes: () => 540,
        remindMinutes: () => 24 * 60,
      );
      expect(GradeItem.fromJson(exam.toJson()), exam);
      expect(exam.toJson()['kind'], 'final');

      final newer = {...mark.toJson(), 'state': 'excused'};
      expect(ClassMark.fromJson(newer).state, MarkState.attended);
      expect(
        GradingSystem.parse('gpa'),
        GradingSystem.custom,
        reason: 'a system from a newer app reads as custom',
      );
    });
  });

  group('defaults', () {
    test('missing scales are the presets; broken JSON gives the presets', () {
      final custom = GradingScale.preset(GradingSystem.bologna)
          .copyWith(passMark: 60);
      final defaults = LessonDefaults(
        system: GradingSystem.bologna,
        scales: {GradingSystem.bologna: custom},
        absenceLimit: 10,
        remindMinutes: 15,
      );
      final back = LessonDefaults.parse(defaults.encode());
      expect(back, defaults);
      expect(back.scaleFor(GradingSystem.bologna).passMark, 60);
      expect(
        back.scaleFor(GradingSystem.semester),
        GradingScale.preset(GradingSystem.semester),
      );
      expect(LessonDefaults.parse('{oops'), const LessonDefaults());
      expect(LessonDefaults.parse(null).absenceLimit, 15);
    });
  });

  group('classes and absences', () {
    test('class times fill every week of the semester', () {
      final all = classOccurrences(_subject(), _semester);
      expect(all, hasLength(8));
      expect(all.first.date, LocalDate(2026, 2, 2));
      expect(all.first.slot.id, 'mo');
      expect(all.last.date, LocalDate(2026, 2, 25));
      final week = classOccurrences(
        _subject(),
        _semester,
        from: LocalDate(2026, 2, 9),
        to: LocalDate(2026, 2, 15),
      );
      expect(week.map((o) => o.date), [
        LocalDate(2026, 2, 9),
        LocalDate(2026, 2, 11),
      ]);
    });

    test('absent of all classes minus cancelled ones, with levels', () {
      final marks = [
        _mark(LocalDate(2026, 2, 2), 'mo', MarkState.absent),
        _mark(LocalDate(2026, 2, 4), 'we', MarkState.cancelled),
        _mark(LocalDate(2026, 2, 9), 'mo', MarkState.attended),
        // A mark whose class moved to another day doesn't count.
        _mark(LocalDate(2026, 2, 3), 'mo', MarkState.absent),
      ];
      final summary = absences(_subject(limit: 20), _semester, marks);
      expect(summary.absent, 1);
      expect(summary.attended, 1);
      expect(summary.total, 7);
      expect(summary.percent, closeTo(14.29, 0.01));
      expect(summary.level, AbsenceLevel.ok);
      expect(summary.other.single.date, LocalDate(2026, 2, 3));

      // 1 of 7 is 14.3%: at 80% of a 15% limit (12%) it's a warning…
      expect(absences(_subject(), _semester, marks).level, AbsenceLevel.warn);
      // …and over a 10% limit.
      expect(
        absences(_subject(limit: 10), _semester, marks).level,
        AbsenceLevel.over,
      );
    });

    test('a subject without classes has no percent', () {
      final summary = absences(_subject(times: const []), _semester, const []);
      expect(summary.total, 0);
      expect(summary.percent, isNull);
      expect(summary.level, AbsenceLevel.ok);
    });

    test('deleted marks are ignored', () {
      final gone = _mark(
        LocalDate(2026, 2, 2),
        'mo',
        MarkState.absent,
      ).copyWith(deleted: true);
      expect(absences(_subject(), _semester, [gone]).absent, 0);
    });
  });

  group('lectures', () {
    Lecture lecture(LectureStatus status, {bool deleted = false}) => Lecture(
      id: '${status.name}$deleted',
      subjectId: 'math',
      title: 'L',
      status: status,
      updatedAt: _stamp,
      deleted: deleted,
    );

    test('progress is the mean stage out of three', () {
      expect(lectureProgress(const []), 0);
      expect(
        lectureProgress([
          lecture(LectureStatus.revised),
          lecture(LectureStatus.none),
          lecture(LectureStatus.attended, deleted: true),
        ]),
        0.5,
      );
    });
  });

  group('grades', () {
    final bologna = GradingScale.preset(GradingSystem.bologna);
    final semester = GradingScale.preset(GradingSystem.semester);

    test('the grade so far, its band and pass', () {
      final grade = subjectGrade([
        _item('Quiz', 10, score: 9),
        _item('Midterm', 30, score: 21),
        _item('Final', 60, kind: GradeKind.finalExam),
      ], bologna)!;
      expect(grade.percent, 75);
      expect(grade.band!.label, 'C');
      expect(grade.passed, isTrue);
      expect(grade.scored, 30);
      expect(grade.full, 100);
      expect(subjectGrade([_item('Final', 60)], bologna), isNull);
    });

    test('a score above its full mark counts as full; a 0 full mark is '
        'skipped', () {
      final grade = subjectGrade([
        _item('Quiz', 10, score: 12),
        _item('Bonus', 0, score: 5),
      ], semester)!;
      expect(grade.percent, 100);
      expect(grade.band!.label, 'excellent');
    });

    test('Bologna fails below 50 with FX, then F', () {
      expect(
        subjectGrade([_item('A', 100, score: 47)], bologna)!.band!.label,
        'FX',
      );
      final f = subjectGrade([_item('A', 100, score: 20)], bologna)!;
      expect((f.band!.label, f.passed), ('F', false));
    });

    test('a custom scale has no bands', () {
      final custom = GradingScale.preset(GradingSystem.custom);
      final grade = subjectGrade([_item('A', 20, score: 15)], custom)!;
      expect((grade.percent, grade.band, grade.passed), (75, null, true));
    });

    test('averages weigh by credits, or plainly without credits', () {
      SubjectGrade g(num score) =>
          subjectGrade([_item('A', 100, score: score)], semester)!;
      expect(
        average([(credits: 6, grade: g(90)), (credits: 3, grade: g(60))]),
        80,
      );
      expect(
        average([(credits: 0, grade: g(90)), (credits: 0, grade: g(70))]),
        80,
      );
      expect(average([(credits: 3, grade: null)]), isNull);
    });

    test('what do I need on what is left', () {
      final items = [
        _item('Coursework', 40, score: 30),
        _item('Final', 60, kind: GradeKind.finalExam),
      ];
      final pass = needed(items, target: 50)! as NeedPoints;
      expect((pass.points, pass.ofRemaining), (20, 60));
      expect(needed(items, target: 25), isA<AlreadyThere>());
      expect(needed(items, target: 95), isA<OutOfReach>());
      expect(needed(const [], target: 50), isNull);
    });
  });

  group('reminders and the calendar', () {
    final now = DateTime(2026, 2, 8, 12); // Sunday.
    final today = LocalDate(2026, 2, 8);

    ({List<Task> tasks, List<Reminder> reminders, LessonSkip skip}) sources({
      int? remind = 15,
      List<ClassMark> marks = const [],
      List<GradeItem> exams = const [],
      Semester? semester,
    }) => lessonReminderSources(
      semesters: [semester ?? _semester],
      subjects: [_subject(remind: remind)],
      marks: marks,
      gradeItems: exams,
      today: today,
      classTitle: (s, slot) => '${s.name} ${slot.room ?? ''}'.trim(),
      examTitle: (item, s) => '${item.name}: ${s.name}',
    );

    List<PlannedNotification> plan(
      ({List<Task> tasks, List<Reminder> reminders, LessonSkip skip}) s,
    ) => planNotifications(
      tasks: s.tasks,
      reminders: s.reminders,
      now: now,
      horizon: const Duration(days: 60),
      skip: s.skip,
    );

    test('a class rings before it starts, on its weekday, until the end', () {
      final planned = plan(sources());
      final mondays = planned.where(
        (p) => p.taskId == classTaskId('math', 'mo'),
      );
      expect(mondays.map((p) => p.fireAt), [
        DateTime(2026, 2, 9, 9, 45),
        DateTime(2026, 2, 16, 9, 45),
        DateTime(2026, 2, 23, 9, 45),
      ]);
      expect(planned.every((p) => p.projected), isTrue);
      expect(planned, hasLength(6));
    });

    test('a cancelled class does not ring, in the push plan neither', () {
      final s = sources(
        marks: [_mark(LocalDate(2026, 2, 16), 'mo', MarkState.cancelled)],
      );
      expect(
        plan(s).where((p) => p.occurrence == LocalDate(2026, 2, 16)),
        isEmpty,
      );
      final push = buildPushPlan(
        tasks: s.tasks,
        reminders: s.reminders,
        notifiesDevice: (_) => true,
        now: now,
        body: (_) => '',
        skip: s.skip,
      );
      expect(push, hasLength(5));
    });

    test('reminders off, or a semester that ended, plan nothing', () {
      expect(plan(sources(remind: null)), isEmpty);
      final ended = _semester.copyWith(end: LocalDate(2026, 2, 7));
      expect(plan(sources(semester: ended)), isEmpty);
    });

    test('an exam a day before', () {
      final exam = _item('Final', 60, kind: GradeKind.finalExam).copyWith(
        date: () => LocalDate(2026, 2, 27),
        timeMinutes: () => 540,
        remindMinutes: () => 24 * 60,
      );
      final planned = plan(sources(remind: null, exams: [exam]));
      expect(planned.single.taskId, examTaskId('Final'));
      expect(planned.single.fireAt, DateTime(2026, 2, 26, 9));
      expect(planned.single.title, 'Final: Maths');
    });

    test('the calendar shows classes, minus cancelled ones, and exams', () {
      final exam = _item(
        'Final',
        60,
      ).copyWith(date: () => LocalDate(2026, 2, 11), timeMinutes: () => 540);
      final items = lessonCalendarItems(
        semesters: [_semester],
        subjects: [_subject()],
        marks: [_mark(LocalDate(2026, 2, 9), 'mo', MarkState.cancelled)],
        gradeItems: [exam],
        from: LocalDate(2026, 2, 8),
        to: LocalDate(2026, 2, 14),
        classTitle: (s, slot) => s.name,
        examTitle: (item, s) => item.name,
      );
      expect(items.keys, [LocalDate(2026, 2, 11)]);
      expect(items[LocalDate(2026, 2, 11)]!.map((i) => i.task.title), [
        'Final',
        'Maths',
      ]);
      expect(items.values.expand((i) => i).every((i) => i.projected), isTrue);
    });
  });

  group('ids', () {
    test('every list id tells what it stands for', () {
      expect(parseListTarget('list:abc'), const ItemTarget('abc'));
      expect(
        parseListTarget(classTaskId('s1', 'slot1')),
        const ClassTarget('s1', 'slot1'),
      );
      expect(parseListTarget(examTaskId('g1')), const ExamTarget('g1'));
      expect(parseListTarget('0199a3c0-task'), isNull);
      expect(listItemIdOf(classTaskId('s1', 'slot1')), isNull);
      expect(listItemIdOf('list:abc'), 'abc');
      expect(isListTaskId(examTaskId('g1')), isTrue);
    });
  });
}
