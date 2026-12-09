import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/ui/shared/lists/lists_home_page.dart';
import 'package:taskwise/ui/shared/lists/lists_skin.dart';
import 'package:taskwise/ui/shared/lists/lists_tab.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'lists_test_app.dart';

void main() {
  // The app's clock: Wednesday 9 December 2026, 20:00.
  final today = LocalDate(2026, 12, 9);

  Future<Semester> makeSemester(
    ListsTestApp app, {
    String name = 'Autumn',
    LocalDate? start,
    LocalDate? end,
    GradingSystem system = GradingSystem.semester,
  }) => app.run(
    () => app.lessons.createSemester(
      name: name,
      colorValue: 0xFF3949AB,
      start: start ?? LocalDate(2026, 11, 2),
      end: end ?? LocalDate(2027, 2, 26),
      grading: GradingScale.preset(system),
    ),
  );

  Future<Subject> makeSubject(
    ListsTestApp app,
    Semester semester, {
    String name = 'Maths',
    int absenceLimit = 15,
    List<ClassTime> classTimes = const [],
  }) => app.run(() async {
    final subject = await app.lessons.addSubject(
      semester.id,
      name,
      absenceLimit: absenceLimit,
    );
    if (classTimes.isEmpty) return subject;
    final withTimes = subject.copyWith(classTimes: classTimes);
    await app.lessons.saveSubject(withTimes);
    return withTimes;
  });

  const monday = ClassTime(
    id: 'mon',
    weekday: DateTime.monday,
    start: 9 * 60,
    end: 10 * 60 + 30,
  );

  Future<void> openSubject(
    ListsTestApp app,
    String semester,
    String subject,
  ) async {
    await app.tapText('Lessons');
    await app.tapText(semester);
    await app.tapText(subject);
  }

  testWidgets('add a semester, then a subject with class times, and mark '
      'today\'s class absent', (tester) async {
    final app = await ListsTestApp.start(tester);
    await app.tapText('Lessons');
    expect(find.textContaining('No semesters yet'), findsOneWidget);

    await app.tapText('New semester');
    await app.type(find.widgetWithText(TextField, 'Name'), 'Autumn 2026');
    await app.tapText('Save');
    expect(find.text('Autumn 2026'), findsOneWidget);

    await app.tapText('Autumn 2026');
    expect(find.text('No subjects yet.'), findsOneWidget);
    await app.tapText('New subject');
    await app.type(find.byKey(const ValueKey('subject-name')), 'Maths');
    await app.tap(find.byKey(const ValueKey('subject-save')));
    await app.tapText('Maths');
    expect(find.text('No classes yet'), findsWidgets);

    // A Wednesday class (today) and a Monday one.
    await app.tap(find.byKey(const ValueKey('add-class-time')));
    await app.tap(find.byKey(const ValueKey('class-day')));
    await app.tapText('Wednesday');
    await app.tap(find.byKey(const ValueKey('class-save')));
    await app.tap(find.byKey(const ValueKey('add-class-time')));
    await app.tap(find.byKey(const ValueKey('class-save')));
    expect(find.textContaining('Wednesday, 9:00'), findsWidgets);
    expect(find.textContaining('Monday, 9:00'), findsOneWidget);

    // The semester starts today: today's class is the only one so far.
    await app.tap(find.byTooltip('Absent').first);
    final semester = (await app.run(() => app.lessons.getSemesters())).single;
    final subject = (await app.run(() => app.lessons.getSubjects())).single;
    final total = classOccurrences(subject, semester).length;
    final percent = (100 / total * 10).round() / 10;
    expect(
      find.textContaining('Absent 1 of $total · $percent%'),
      findsOneWidget,
    );

    // Today's class is on the Lessons page too, already marked.
    await app.tester.pageBack();
    await app.settle();
    await app.tester.pageBack();
    await app.settle();
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Maths'), findsOneWidget);
  });

  testWidgets('the absence bar warns near the limit and at it', (tester) async {
    final app = await ListsTestApp.start(tester);
    final semester = await makeSemester(app);
    // 17 Mondays; a 14% limit warns from 11.2% (2 absences) and is over
    // from 14% (3).
    final subject = await makeSubject(
      app,
      semester,
      absenceLimit: 14,
      classTimes: [monday],
    );
    Future<void> absent(int day) => app.run(
      () => app.lessons.markClass(
        subject.id,
        LocalDate(2026, 11, day),
        'mon',
        MarkState.absent,
      ),
    );
    await absent(2);
    await app.settle();
    await app.tapText('Lessons');
    await app.tapText('Autumn');
    expect(find.textContaining('Absent 1 of 17'), findsOneWidget);
    expect(find.textContaining('Close to'), findsNothing);

    await absent(9);
    await app.settle();
    expect(find.textContaining('Close to your absence limit'), findsOneWidget);

    await absent(16);
    await app.settle();
    expect(find.textContaining('Over your absence limit'), findsOneWidget);
  });

  testWidgets('a mark whose class time moved is listed under Other marks', (
    tester,
  ) async {
    final app = await ListsTestApp.start(tester);
    final semester = await makeSemester(app);
    final subject = await makeSubject(app, semester, classTimes: [monday]);
    await app.run(
      () => app.lessons.markClass(
        subject.id,
        LocalDate(2026, 11, 2),
        'mon',
        MarkState.absent,
      ),
    );
    // The Monday class moves to Tuesday.
    await app.run(
      () => app.lessons.saveSubject(
        subject.copyWith(
          classTimes: [monday.copyWith(weekday: DateTime.tuesday)],
        ),
      ),
    );
    await app.settle();
    await openSubject(app, 'Autumn', 'Maths');
    expect(find.text('Other marks'), findsOneWidget);
    expect(find.textContaining('Absent 0 of'), findsOneWidget);

    await app.tap(find.byTooltip('Clear this mark'));
    expect(find.text('Other marks'), findsNothing);
  });

  testWidgets('a lecture steps through its status', (tester) async {
    final app = await ListsTestApp.start(tester);
    final semester = await makeSemester(app);
    final subject = await makeSubject(app, semester);
    await app.settle();
    await openSubject(app, 'Autumn', 'Maths');

    await app.tap(find.byKey(const ValueKey('add-lecture')));
    await app.type(find.byKey(const ValueKey('lecture-title')), 'Limits');
    await app.type(
      find.byKey(const ValueKey('lecture-link')),
      'example.org/limits.pdf',
    );
    await app.tap(find.byKey(const ValueKey('lecture-save')));
    expect(find.text('Limits'), findsOneWidget);
    expect(find.textContaining('1 link'), findsOneWidget);

    await app.tapText('Not yet');
    await app.tapText('Attended');
    expect(find.text('Studied'), findsOneWidget);
    expect(find.textContaining('Lectures 66.7%'), findsOneWidget);
    final lecture = await app.run(
      () => app.lessons.watchLectures(subject.id).first,
    );
    expect(lecture.single.status, LectureStatus.studied);
    expect(lecture.single.links, ['example.org/limits.pdf']);
  });

  testWidgets('grades, the grade so far and What do I need', (tester) async {
    final app = await ListsTestApp.start(tester);
    final semester = await makeSemester(app, system: GradingSystem.bologna);
    final subject = await makeSubject(app, semester);
    await app.run(() async {
      final midterm = await app.lessons.addGradeItem(
        subject.id,
        'Midterm',
        kind: GradeKind.midterm,
        fullMark: 40,
      );
      await app.lessons.saveGradeItem(midterm.copyWith(score: () => 30));
      await app.lessons.addGradeItem(
        subject.id,
        'Final',
        kind: GradeKind.finalExam,
        fullMark: 60,
      );
    });
    await app.settle();
    await openSubject(app, 'Autumn', 'Maths');
    expect(find.textContaining('So far 75% · C'), findsOneWidget);
    expect(find.textContaining('Passing'), findsOneWidget);
    expect(find.text('30 / 40'), findsOneWidget);
    expect(find.text('– / 60'), findsOneWidget);

    await app.tap(find.byKey(const ValueKey('grade-needed')));
    expect(
      find.text('You need 20 of the 60 marks left (33.3%).'),
      findsOneWidget,
    );
    await app.tapText('A (90%)');
    expect(
      find.text('You need 60 of the 60 marks left (100%).'),
      findsOneWidget,
    );
    await app.tapText('Close');

    // A quiz scored 8 / 10 joins the grade: 38 / 50 = 76%.
    await app.tap(find.byKey(const ValueKey('add-grade-item')));
    await app.type(find.byKey(const ValueKey('grade-name')), 'Quiz 1');
    await app.type(find.byKey(const ValueKey('grade-score')), '8');
    await app.type(find.byKey(const ValueKey('grade-full')), '10');
    await app.tap(find.byKey(const ValueKey('grade-save')));
    expect(find.textContaining('So far 76% · C'), findsOneWidget);
    final average = find.byKey(const ValueKey('semester-average'));
    await app.tester.pageBack();
    await app.settle();
    expect(
      find.descendant(of: average, matching: find.text('76%')),
      findsOneWidget,
    );
  });

  testWidgets('switch a semester to Bologna and change its pass mark', (
    tester,
  ) async {
    final app = await ListsTestApp.start(tester);
    final semester = await makeSemester(app);
    await app.settle();
    await app.tapText('Lessons');
    await app.tapText('Autumn');
    await app.tap(find.byTooltip('Edit semester'));
    await app.tapText('Bologna');
    await app.type(find.widgetWithText(TextField, 'Pass mark (%)'), '60');
    await app.tapText('Save');

    final saved = (await app.run(() => app.lessons.getSemesters())).single;
    expect(saved.id, semester.id);
    expect(saved.grading.system, GradingSystem.bologna);
    expect(saved.grading.passMark, 60);
    expect(
      saved.grading.bands.map((b) => b.label),
      GradingScale.preset(GradingSystem.bologna).bands.map((b) => b.label),
    );
  });

  testWidgets('the defaults apply to new semesters and subjects only', (
    tester,
  ) async {
    final app = await ListsTestApp.start(tester);
    final old = await makeSemester(app, name: 'Spring');
    final oldSubject = await makeSubject(app, old);
    await app.settle();

    await app.tapText('Lessons');
    await app.tap(find.byTooltip('Lesson defaults'));
    await app.tap(find.byKey(const ValueKey('defaults-system-bologna')));
    final bologna = find.byKey(const ValueKey('defaults-scale-bologna'));
    await app.tester.scrollUntilVisible(
      bologna,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await app.type(
      find.descendant(
        of: bologna,
        matching: find.widgetWithText(TextField, 'Pass mark (%)'),
      ),
      '60',
    );
    final absence = find.byKey(const ValueKey('defaults-absence'));
    await app.tester.scrollUntilVisible(
      absence,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await app.type(absence, '10');
    final defaults = (await app.run(() => app.settings.loadSettings()))
        .lessonDefaults;
    expect(defaults.system, GradingSystem.bologna);
    expect(defaults.scaleFor(GradingSystem.bologna).passMark, 60);
    expect(defaults.absenceLimit, 10);

    await app.tester.pageBack();
    await app.settle();
    await app.tapText('New semester');
    await app.type(find.widgetWithText(TextField, 'Name'), 'Autumn');
    await app.tapText('Save');
    await app.tapText('Autumn');
    await app.tapText('New subject');
    await app.type(find.byKey(const ValueKey('subject-name')), 'Physics');
    await app.tap(find.byKey(const ValueKey('subject-save')));

    final semesters = await app.run(() => app.lessons.getSemesters());
    final made = semesters.singleWhere((s) => s.name == 'Autumn');
    expect(made.grading.system, GradingSystem.bologna);
    expect(made.grading.passMark, 60);
    final kept = semesters.singleWhere((s) => s.id == old.id);
    expect(kept.grading, GradingScale.preset(GradingSystem.semester));

    final subjects = await app.run(() => app.lessons.getSubjects());
    expect(subjects.singleWhere((s) => s.name == 'Physics').absenceLimit, 10);
    expect(subjects.singleWhere((s) => s.id == oldSubject.id).absenceLimit, 15);
  });

  testWidgets('an exam with a date and a reminder', (tester) async {
    final app = await ListsTestApp.start(tester);
    final semester = await makeSemester(app);
    await makeSubject(app, semester);
    await app.settle();
    await openSubject(app, 'Autumn', 'Maths');

    await app.tap(find.byKey(const ValueKey('add-grade-item')));
    await app.type(find.byKey(const ValueKey('grade-name')), 'Final');
    await app.type(find.byKey(const ValueKey('grade-full')), '60');
    await app.tap(find.byKey(const ValueKey('grade-date')));
    await app.tapText('15');
    await app.tapText('OK');
    await app.tap(find.byKey(const ValueKey('grade-remind')));
    await app.tapText('1 day before');
    await app.tap(find.byKey(const ValueKey('grade-save')));

    final item = (await app.run(() => app.lessons.watchGradeItems().first))
        .single;
    expect(item.date, LocalDate(2026, 12, 15));
    expect(item.remindMinutes, 1440);
    expect(find.textContaining('1 day before'), findsOneWidget);

    await app.tester.pageBack();
    await app.settle();
    await app.tester.pageBack();
    await app.settle();
    expect(find.text('Upcoming exams'), findsOneWidget);
    expect(find.text('Final: Maths'), findsOneWidget);
  });

  testWidgets('deleting a semester can be undone', (tester) async {
    final app = await ListsTestApp.start(tester);
    final semester = await makeSemester(app);
    await makeSubject(app, semester);
    await app.settle();
    await app.tapText('Lessons');
    await app.tapText('Autumn');
    await app.tap(find.byTooltip('Delete semester'));
    await app.tapText('Delete');
    expect(find.text('Semester deleted'), findsOneWidget);
    expect(find.text('Autumn'), findsNothing);
    expect(await app.run(() => app.lessons.getSubjects()), isEmpty);

    await app.tapText('Undo');
    expect(find.text('Autumn'), findsOneWidget);
    expect(await app.run(() => app.lessons.getSubjects()), hasLength(1));
  });

  testWidgets('deleting a season can be undone', (tester) async {
    final app = await ListsTestApp.start(tester);
    // One write per run: several in one run never finish here.
    final list = await app.run(
      () => app.lists.createList('Series', ListType.series, 0xFF1E88E5),
    );
    final item = await app.run(() => app.lists.addItem(list.id, 'Dark'));
    await app.run(
      () => app.lists.savePart(item.id, season: 1, rating: () => 8),
    );
    await app.run(
      () => app.lists.savePart(item.id, season: 2, rating: () => 6),
    );
    await app.run(
      () =>
          app.lists.savePart(item.id, season: 2, episode: 3, rating: () => 10),
    );
    await app.settle();
    await app.tapText('Series');
    await app.tapText('Dark');
    expect(find.text('Season 2'), findsOneWidget);

    await app.tap(find.byKey(const ValueKey('season-2-menu')));
    await app.tapText('Delete season');
    expect(find.text('Season deleted'), findsOneWidget);
    expect(find.text('Season 2'), findsNothing);
    expect(find.text('Season 1'), findsOneWidget);

    await app.tapText('Undo');
    expect(find.text('Season 2'), findsOneWidget);
    final parts = await app.run(() => app.lists.watchParts(item.id).first);
    expect(parts, hasLength(3));
  });

  testWidgets('a class or an exam id opens the subject', (tester) async {
    final app = await ListsTestApp.start(tester);
    final semester = await makeSemester(app);
    final subject = await makeSubject(app, semester, classTimes: [monday]);
    final exam = await app.run(
      () => app.lessons.addGradeItem(subject.id, 'Final', fullMark: 60),
    );
    await app.settle();
    final context = tester.element(find.byType(ListsHomePage));

    expect(
      openListItemRequest(
        context,
        classTaskId(subject.id, 'mon'),
        const DefaultListsSkin(),
      ),
      isTrue,
    );
    await app.settle();
    expect(find.text('Class times'), findsOneWidget);
    await app.tester.pageBack();
    await app.settle();

    expect(
      openListItemRequest(
        context,
        examTaskId(exam.id),
        const DefaultListsSkin(),
      ),
      isTrue,
    );
    await app.settle();
    expect(find.widgetWithText(AppBar, 'Maths'), findsOneWidget);
    expect(
      openListItemRequest(context, 'a-task', const DefaultListsSkin()),
      isFalse,
    );
  });

  testWidgets('in Arabic, right to left', (tester) async {
    final app = await ListsTestApp.start(tester, locale: 'ar');
    final semester = await makeSemester(app, name: 'الخريف');
    await makeSubject(app, semester, name: 'الرياضيات', classTimes: [monday]);
    await app.settle();
    await app.tapText('الدروس');
    await app.tapText('الخريف');
    await app.tapText('الرياضيات');
    expect(find.text('المحاضرات'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a desktop window shows the same screens', (tester) async {
    final app = await ListsTestApp.start(tester, size: const Size(1400, 900));
    final semester = await makeSemester(app);
    await makeSubject(app, semester, classTimes: [monday]);
    await app.settle();
    await openSubject(app, 'Autumn', 'Maths');
    expect(find.text('Class times'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('the clock is a Wednesday', () {
    expect(today.weekday, DateTime.wednesday);
  });
}
