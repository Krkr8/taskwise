import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:taskwise/data/db/app_database.dart';
import 'package:taskwise/data/repositories/lesson_repository.dart';
import 'package:taskwise/data/repositories/settings_repository.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import 'test_db.dart';

void main() {
  late AppDatabase db;
  late FakeClock clock;
  late LessonRepository lessons;

  setUp(() {
    db = openTestDatabase();
    clock = FakeClock(DateTime(2026, 2, 9, 12));
    lessons = LessonRepository(db, deviceId: 'dev', clock: clock.call);
  });
  tearDown(() => db.close());

  Future<Set<(String, String)>> outbox() async => {
    for (final row in await db.select(db.syncOutbox).get())
      (row.recordType, row.recordId),
  };

  Future<Semester> spring() => lessons.createSemester(
    name: 'Spring',
    colorValue: 1,
    start: LocalDate(2026, 2, 1),
    end: LocalDate(2026, 2, 28),
    totalCredits: 30,
    grading: GradingScale.preset(GradingSystem.bologna),
  );

  const monday = ClassTime(id: 'mo', weekday: 1, start: 600, end: 690);

  test('semesters and subjects, queued for sync', () async {
    final semester = await spring();
    final subject = await lessons.addSubject(
      semester.id,
      '  Maths ',
      credits: 6,
      absenceLimit: 10,
      remindMinutes: 15,
    );
    expect(subject.name, 'Maths');
    await lessons.saveSubject(subject.copyWith(classTimes: [monday]));

    expect((await lessons.watchSemesters().first).single.totalCredits, 30);
    final shown = (await lessons.watchSubjects(semester.id).first).single;
    expect((shown.absenceLimit, shown.remindMinutes), (10, 15));
    expect(shown.classTimes.single.id, 'mo');
    expect(shown.updatedByDevice, 'dev');
    expect(
      await outbox(),
      containsAll([('semester', semester.id), ('subject', subject.id)]),
    );
  });

  test('marking a class: one record per class, cleared by null', () async {
    final semester = await spring();
    final subject = await lessons.addSubject(semester.id, 'Maths');
    final day = LocalDate(2026, 2, 9);
    await lessons.markClass(subject.id, day, 'mo', MarkState.absent);
    await lessons.markClass(subject.id, day, 'mo', MarkState.cancelled);
    final marks = await lessons.watchMarks(subject.id).first;
    expect(marks.single.state, MarkState.cancelled);
    expect(marks.single.id, lessons.markId(subject.id, day, 'mo'));

    await lessons.markClass(subject.id, day, 'mo', null);
    expect(await lessons.watchMarks(subject.id).first, isEmpty);
    await lessons.markClass(subject.id, day, 'mo', MarkState.attended);
    expect((await lessons.watchMarks().first).single.state, MarkState.attended);
  });

  test('lectures and grade items', () async {
    final semester = await spring();
    final subject = await lessons.addSubject(semester.id, 'Maths');
    final lecture = await lessons.addLecture(subject.id, 'Limits');
    await lessons.saveLecture(
      lecture.copyWith(
        status: LectureStatus.studied,
        links: ['https://example.com/a.pdf'],
      ),
    );
    final shown = (await lessons.watchLectures(subject.id).first).single;
    expect(
      (shown.status, shown.links.single),
      (LectureStatus.studied, 'https://example.com/a.pdf'),
    );

    final quiz = await lessons.addGradeItem(subject.id, 'Quiz', fullMark: 10);
    final final_ = await lessons.addGradeItem(
      subject.id,
      'Final',
      kind: GradeKind.finalExam,
      fullMark: 60,
    );
    await lessons.saveGradeItem(quiz.copyWith(score: () => 8));
    final items = await lessons.watchGradeItems(subject.id).first;
    expect(items.map((i) => i.name), ['Quiz', 'Final']);
    expect(items.first.score, 8);
    expect((await lessons.watchGradeItems().first), hasLength(2));
    expect(await outbox(), contains(('gradeItem', final_.id)));
  });

  test('deleting a semester removes everything in it; Undo brings back '
      'exactly that', () async {
    final semester = await spring();
    final other = await spring();
    final subject = await lessons.addSubject(semester.id, 'Maths');
    final kept = await lessons.addSubject(other.id, 'Physics');
    final lecture = await lessons.addLecture(subject.id, 'Limits');
    final gone = await lessons.addLecture(subject.id, 'Series');
    await lessons.addGradeItem(subject.id, 'Quiz', fullMark: 10);
    await lessons.markClass(
      subject.id,
      LocalDate(2026, 2, 9),
      'mo',
      MarkState.absent,
    );
    // Deleted earlier, in the same millisecond: stays deleted after Undo.
    await lessons.deleteLecture(gone.id);
    final at = await lessons.deleteSemester(semester.id);

    expect((await lessons.watchSemesters().first).map((s) => s.id), [other.id]);
    expect((await lessons.watchSubjects().first).map((s) => s.id), [kept.id]);
    expect(await lessons.watchLectures(subject.id).first, isEmpty);
    expect(await lessons.watchGradeItems().first, isEmpty);
    expect(await lessons.watchMarks().first, isEmpty);

    await lessons.restoreSemester(semester.id, at);
    expect(await lessons.watchSemesters().first, hasLength(2));
    expect((await lessons.watchLectures(subject.id).first).map((l) => l.id), [
      lecture.id,
    ]);
    expect(await lessons.watchGradeItems().first, hasLength(1));
    expect(await lessons.watchMarks().first, hasLength(1));
  });

  test('Undo wins over its own delete in sync when another device stamped '
      'a row ahead of this clock', () async {
    final semester = await spring();
    final subject = await lessons.addSubject(semester.id, 'Maths');
    // Another device, two minutes ahead, edited the subject just now.
    await db.customUpdate(
      'UPDATE subjects SET updated_at = ? WHERE id = ?',
      variables: [
        Variable.withInt(
          clock().add(const Duration(minutes: 2)).millisecondsSinceEpoch,
        ),
        Variable.withString(subject.id),
      ],
    );
    final at = await lessons.deleteSemester(semester.id);
    await lessons.restoreSemester(semester.id, at);

    final revived = (await lessons.watchSubjects().first).single;
    expect(revived.updatedAt.isAfter(at), isTrue);
    expect(
      (await lessons.watchSemesters().first).single.updatedAt.isAfter(at),
      isTrue,
    );
  });

  test('a subject whose semester is gone (deleted on another device) is '
      'not shown', () async {
    final semester = await spring();
    await lessons.addSubject(semester.id, 'Maths');
    await db.customStatement(
      "UPDATE semesters SET deleted = 1 WHERE id = '${semester.id}'",
    );
    expect(await lessons.watchSubjects().first, isEmpty);
    expect(await lessons.getSubject('nope'), isNull);
  });

  test('deleting a subject, and its Undo', () async {
    final semester = await spring();
    final subject = await lessons.addSubject(semester.id, 'Maths');
    await lessons.addGradeItem(subject.id, 'Quiz', fullMark: 10);
    final at = await lessons.deleteSubject(subject.id);
    expect(await lessons.getSubject(subject.id), isNull);
    expect(await lessons.watchGradeItems().first, isEmpty);
    await lessons.restoreSubject(subject.id, at);
    expect((await lessons.getSubject(subject.id))?.name, 'Maths');
    expect(await lessons.watchGradeItems().first, hasLength(1));
  });

  test('the defaults are a synced setting', () async {
    final settings = SettingsRepository(db, deviceId: 'dev');
    const defaults = LessonDefaults(absenceLimit: 10, remindMinutes: 15);
    await settings.setLessonDefaults(defaults);
    expect((await settings.loadSettings()).lessonDefaults, defaults);
    expect(await outbox(), contains(('setting', SettingKeys.lessonDefaults)));
  });
}
