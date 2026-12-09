import 'package:drift/drift.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../db/app_database.dart';
import 'json_records.dart';
import 'list_repository.dart';
import 'repository_base.dart';

/// Reads and writes Lessons: semesters, their subjects, and each subject's
/// class marks, lectures and grade items.
///
/// Like the lists, each row keeps its record as JSON, a save merges into
/// what's stored, and every write lands in the sync outbox through the
/// database triggers. A subject counts only while it and its semester do,
/// and a subject's records only while the subject does: deleting tombstones
/// what this device knows, and a record another device added meanwhile
/// stays out of sight without writing anything.
class LessonRepository extends RepositoryBase with JsonRecords {
  LessonRepository(super.db, {required super.deviceId, super.clock});

  // ----------------------------------------------------------- reading

  Stream<List<Semester>> watchSemesters() =>
      (db.select(db.semesters)..where((s) => s.deleted.not())).watch().map(
        (rows) => rows.map(toSemester).toList()..sort(_semesterOrder),
      );

  Future<List<Semester>> getSemesters() async =>
      (await (db.select(
          db.semesters,
        )..where((s) => s.deleted.not())).get()).map(toSemester).toList()
        ..sort(_semesterOrder);

  Stream<Semester?> watchSemester(String id) =>
      (db.select(db.semesters)..where((s) => s.id.equals(id) & s.deleted.not()))
          .watchSingleOrNull()
          .map((row) => row == null ? null : toSemester(row));

  Selectable<Subject> _liveSubjects({String? id, String? semesterId}) => db
      .customSelect(
        'SELECT s.* FROM subjects s '
        'JOIN semesters m ON m.id = s.semester_id AND m.deleted = 0 '
        'WHERE s.deleted = 0'
        '${id == null ? '' : ' AND s.id = ?'}'
        '${semesterId == null ? '' : ' AND s.semester_id = ?'}',
        variables: [
          if (id != null) Variable.withString(id),
          if (semesterId != null) Variable.withString(semesterId),
        ],
        readsFrom: {db.subjects, db.semesters},
      )
      .asyncMap((row) async => toSubject(await db.subjects.mapFromRow(row)));

  /// Live subjects of live semesters (of [semesterId] when given).
  Stream<List<Subject>> watchSubjects([String? semesterId]) =>
      _liveSubjects(semesterId: semesterId)
          .watch()
          .map((s) => s..sort(_subjectOrder));

  Future<List<Subject>> getSubjects([String? semesterId]) async =>
      (await _liveSubjects(semesterId: semesterId).get())..sort(_subjectOrder);

  Future<Subject?> getSubject(String id) =>
      _liveSubjects(id: id).getSingleOrNull();

  Stream<Subject?> watchSubject(String id) =>
      _liveSubjects(id: id).watchSingleOrNull();

  /// Live rows of [table] (a subject's child) whose subject and semester
  /// are live, of [subjectId] when given.
  Selectable<R> _liveChildren<R>(
    TableInfo<Table, R> table, {
    String? subjectId,
  }) {
    final name = table.actualTableName;
    return db
        .customSelect(
          'SELECT c.* FROM $name c '
          'JOIN subjects s ON s.id = c.subject_id AND s.deleted = 0 '
          'JOIN semesters m ON m.id = s.semester_id AND m.deleted = 0 '
          'WHERE c.deleted = 0'
          '${subjectId == null ? '' : ' AND c.subject_id = ?'}',
          variables: [if (subjectId != null) Variable.withString(subjectId)],
          readsFrom: {table, db.subjects, db.semesters},
        )
        .asyncMap(table.mapFromRow);
  }

  /// Marks, oldest class first.
  Stream<List<ClassMark>> watchMarks([String? subjectId]) =>
      _liveChildren(db.classMarks, subjectId: subjectId).watch().map(
        (rows) =>
            rows.map(toMark).toList()..sort((a, b) => a.date.compareTo(b.date)),
      );

  Stream<List<Lecture>> watchLectures(String subjectId) => _liveChildren(
    db.lectures,
    subjectId: subjectId,
  ).watch().map((rows) => rows.map(toLecture).toList()..sort(_lectureOrder));

  Stream<List<Lecture>> watchAllLectures() =>
      _liveChildren(db.lectures)
          .watch()
          .map((rows) => rows.map(toLecture).toList()..sort(_lectureOrder));

  Stream<List<GradeItem>> watchGradeItems([String? subjectId]) => _liveChildren(
    db.gradeItems,
    subjectId: subjectId,
  ).watch().map((rows) => rows.map(toGradeItem).toList()..sort(_gradeOrder));

  Future<GradeItem?> getGradeItem(String id) async {
    final row = await (db.select(
      db.gradeItems,
    )..where((g) => g.id.equals(id) & g.deleted.not())).getSingleOrNull();
    return row == null ? null : toGradeItem(row);
  }

  // ----------------------------------------------------------- semesters

  Future<Semester> createSemester({
    required String name,
    required int colorValue,
    required LocalDate start,
    required LocalDate end,
    double? totalCredits,
    required GradingScale grading,
  }) => db.transaction(() async {
    final all = await getSemesters();
    final semester = Semester(
      id: newId(),
      name: Task.validateTitle(name),
      colorValue: colorValue,
      start: start,
      end: end,
      totalCredits: totalCredits,
      grading: grading,
      sortOrder: all.isEmpty ? 0 : all.map((s) => s.sortOrder).reduce(_max) + 1,
      updatedAt: now(),
      updatedByDevice: deviceId,
    );
    await putJson(db.semesters, semester.toJson());
    return semester;
  });

  Future<void> saveSemester(Semester semester) => putJson(
    db.semesters,
    semester
        .copyWith(
          name: Task.validateTitle(semester.name),
          updatedAt: now(),
          updatedByDevice: () => deviceId,
        )
        .toJson(),
  );

  static const _subjectsOf = 'SELECT id FROM subjects WHERE semester_id = ?';

  /// Tombstones the semester with everything in it; returns the time to
  /// pass to [restoreSemester] for Undo.
  Future<DateTime> deleteSemester(String id) => db.transaction(() async {
    final vars = [Variable.withString(id)];
    final at = await deleteTime(
      'SELECT updated_at AS t FROM semesters WHERE id = ?1 '
      'UNION ALL SELECT updated_at FROM subjects WHERE semester_id = ?1 '
      "${_childTimes('IN (SELECT id FROM subjects WHERE semester_id = ?1)')}",
      vars,
    );
    await tombstoneWhere(db.semesters, 'id = ?', vars, at);
    await tombstoneWhere(db.subjects, 'semester_id = ?', vars, at);
    for (final table in _childTables) {
      await tombstoneWhere(table, 'subject_id IN ($_subjectsOf)', vars, at);
    }
    return at;
  });

  /// Brings back what [deleteSemester] removed at [deletedAt].
  Future<void> restoreSemester(String id, DateTime deletedAt) =>
      db.transaction(() async {
        final vars = [Variable.withString(id)];
        await reviveWhere(db.semesters, 'id = ?', vars, deletedAt);
        await reviveWhere(db.subjects, 'semester_id = ?', vars, deletedAt);
        for (final table in _childTables) {
          await reviveWhere(
            table,
            'subject_id IN ($_subjectsOf)',
            vars,
            deletedAt,
          );
        }
      });

  // ----------------------------------------------------------- subjects

  Future<Subject> addSubject(
    String semesterId,
    String name, {
    double credits = 0,
    int absenceLimit = 15,
    int? remindMinutes,
  }) => db.transaction(() async {
    final all = await getSubjects(semesterId);
    final subject = Subject(
      id: newId(),
      semesterId: semesterId,
      name: Task.validateTitle(name),
      credits: credits,
      absenceLimit: absenceLimit,
      remindMinutes: remindMinutes,
      sortOrder: all.isEmpty ? 0 : all.map((s) => s.sortOrder).reduce(_max) + 1,
      updatedAt: now(),
      updatedByDevice: deviceId,
    );
    await _putSubject(subject);
    return subject;
  });

  Future<void> saveSubject(Subject subject) => _putSubject(
    subject.copyWith(
      name: Task.validateTitle(subject.name),
      updatedAt: now(),
      updatedByDevice: () => deviceId,
    ),
  );

  Future<void> _putSubject(Subject subject) => putJson(
    db.subjects,
    subject.toJson(),
    parentColumn: 'semester_id',
    parentField: 'semesterId',
  );

  /// Tombstones the subject with its marks, lectures and grades; returns
  /// the time to pass to [restoreSubject] for Undo.
  Future<DateTime> deleteSubject(String id) => db.transaction(() async {
    final vars = [Variable.withString(id)];
    final at = await deleteTime(
      'SELECT updated_at AS t FROM subjects WHERE id = ?1 '
      '${_childTimes('= ?1')}',
      vars,
    );
    await tombstoneWhere(db.subjects, 'id = ?', vars, at);
    for (final table in _childTables) {
      await tombstoneWhere(table, 'subject_id = ?', vars, at);
    }
    return at;
  });

  Future<void> restoreSubject(String id, DateTime deletedAt) =>
      db.transaction(() async {
        final vars = [Variable.withString(id)];
        await reviveWhere(db.subjects, 'id = ?', vars, deletedAt);
        for (final table in _childTables) {
          await reviveWhere(table, 'subject_id = ?', vars, deletedAt);
        }
      });

  // ----------------------------------------------------------- classes

  /// The id of the mark of one class: the same on every device, so two
  /// devices marking it write one record.
  String markId(String subjectId, LocalDate date, String slotId) =>
      derivedId('mark/$subjectId/${date.toIso()}/$slotId');

  /// Marks a class attended, absent or cancelled; null clears the mark.
  Future<void> markClass(
    String subjectId,
    LocalDate date,
    String slotId,
    MarkState? state,
  ) {
    final id = markId(subjectId, date, slotId);
    if (state == null) {
      return tombstoneWhere(db.classMarks, 'id = ?', [
        Variable.withString(id),
      ], now());
    }
    return putJson(
      db.classMarks,
      ClassMark(
        id: id,
        subjectId: subjectId,
        date: date,
        slotId: slotId,
        state: state,
        updatedAt: now(),
        updatedByDevice: deviceId,
      ).toJson(),
      parentColumn: 'subject_id',
      parentField: 'subjectId',
    );
  }

  // ----------------------------------------------------------- lectures

  Future<Lecture> addLecture(String subjectId, String title) =>
      db.transaction(() async {
        final lecture = Lecture(
          id: newId(),
          subjectId: subjectId,
          title: Task.validateTitle(title),
          sortOrder: await _nextOrder(db.lectures, subjectId),
          updatedAt: now(),
          updatedByDevice: deviceId,
        );
        await _putChild(db.lectures, lecture.toJson());
        return lecture;
      });

  Future<void> saveLecture(Lecture lecture) => _putChild(
    db.lectures,
    lecture
        .copyWith(
          title: Task.validateTitle(lecture.title),
          updatedAt: now(),
          updatedByDevice: () => deviceId,
        )
        .toJson(),
  );

  Future<DateTime> deleteLecture(String id) => _deleteChild(db.lectures, id);

  Future<void> restoreLecture(String id, DateTime deletedAt) =>
      reviveWhere(db.lectures, 'id = ?', [Variable.withString(id)], deletedAt);

  // ----------------------------------------------------------- grades

  Future<GradeItem> addGradeItem(
    String subjectId,
    String name, {
    GradeKind kind = GradeKind.other,
    required double fullMark,
  }) => db.transaction(() async {
    final item = GradeItem(
      id: newId(),
      subjectId: subjectId,
      name: Task.validateTitle(name),
      kind: kind,
      fullMark: fullMark,
      sortOrder: await _nextOrder(db.gradeItems, subjectId),
      updatedAt: now(),
      updatedByDevice: deviceId,
    );
    await _putChild(db.gradeItems, item.toJson());
    return item;
  });

  Future<void> saveGradeItem(GradeItem item) => _putChild(
    db.gradeItems,
    item
        .copyWith(
          name: Task.validateTitle(item.name),
          updatedAt: now(),
          updatedByDevice: () => deviceId,
        )
        .toJson(),
  );

  Future<DateTime> deleteGradeItem(String id) =>
      _deleteChild(db.gradeItems, id);

  Future<void> restoreGradeItem(String id, DateTime deletedAt) => reviveWhere(
    db.gradeItems,
    'id = ?',
    [Variable.withString(id)],
    deletedAt,
  );

  // ----------------------------------------------------------- helpers

  List<TableInfo<Table, Object?>> get _childTables => [
    db.classMarks,
    db.lectures,
    db.gradeItems,
  ];

  /// `UNION ALL` the change times of the children whose subject_id [match]es.
  static String _childTimes(String match) => [
    for (final table in ['class_marks', 'lectures', 'grade_items'])
      'UNION ALL SELECT updated_at FROM $table WHERE subject_id $match',
  ].join(' ');

  Future<void> _putChild(
    TableInfo<Table, Object?> table,
    Map<String, Object?> json,
  ) => putJson(
    table,
    json,
    parentColumn: 'subject_id',
    parentField: 'subjectId',
  );

  Future<DateTime> _deleteChild(TableInfo<Table, Object?> table, String id) =>
      db.transaction(() async {
        final vars = [Variable.withString(id)];
        final at = await deleteTime(
          'SELECT updated_at AS t FROM ${table.actualTableName} WHERE id = ?1',
          vars,
        );
        await tombstoneWhere(table, 'id = ?', vars, at);
        return at;
      });

  Future<int> _nextOrder(
    TableInfo<Table, Object?> table,
    String subjectId,
  ) async {
    final row = await db
        .customSelect(
          "SELECT MAX(json_extract(data, '\$.sortOrder')) AS m "
          'FROM ${table.actualTableName} WHERE subject_id = ? AND deleted = 0',
          variables: [Variable.withString(subjectId)],
        )
        .getSingle();
    final max = row.read<int?>('m');
    return max == null ? 0 : max + 1;
  }

  static int _max(int a, int b) => a > b ? a : b;

  static int _semesterOrder(Semester a, Semester b) {
    final byOrder = a.sortOrder.compareTo(b.sortOrder);
    return byOrder != 0 ? byOrder : a.start.compareTo(b.start);
  }

  static int _subjectOrder(Subject a, Subject b) {
    final byOrder = a.sortOrder.compareTo(b.sortOrder);
    return byOrder != 0 ? byOrder : a.name.compareTo(b.name);
  }

  static int _lectureOrder(Lecture a, Lecture b) {
    final byOrder = a.sortOrder.compareTo(b.sortOrder);
    return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
  }

  static int _gradeOrder(GradeItem a, GradeItem b) {
    final byOrder = a.sortOrder.compareTo(b.sortOrder);
    return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
  }

  // ----------------------------------------------------------- rows

  static Map<String, Object?> _json(
    String data,
    String id,
    DateTime updatedAt,
    bool deleted,
    String? updatedByDevice,
  ) => ListRepository.recordOf(
    data: data,
    id: id,
    updatedAt: updatedAt,
    deleted: deleted,
    updatedByDevice: updatedByDevice,
  );

  static Map<String, Object?> semesterJson(SemesterRow r) =>
      _json(r.data, r.id, r.updatedAt, r.deleted, r.updatedByDevice);
  static Map<String, Object?> subjectJson(SubjectRow r) =>
      _json(r.data, r.id, r.updatedAt, r.deleted, r.updatedByDevice);
  static Map<String, Object?> markJson(ClassMarkRow r) =>
      _json(r.data, r.id, r.updatedAt, r.deleted, r.updatedByDevice);
  static Map<String, Object?> lectureJson(LectureRow r) =>
      _json(r.data, r.id, r.updatedAt, r.deleted, r.updatedByDevice);
  static Map<String, Object?> gradeItemJson(GradeItemRow r) =>
      _json(r.data, r.id, r.updatedAt, r.deleted, r.updatedByDevice);

  static Semester toSemester(SemesterRow r) =>
      Semester.fromJson(semesterJson(r));
  static Subject toSubject(SubjectRow r) => Subject.fromJson(subjectJson(r));
  static ClassMark toMark(ClassMarkRow r) => ClassMark.fromJson(markJson(r));
  static Lecture toLecture(LectureRow r) => Lecture.fromJson(lectureJson(r));
  static GradeItem toGradeItem(GradeItemRow r) =>
      GradeItem.fromJson(gradeItemJson(r));

  static DateTime _at(Map<String, Object?> json) =>
      JsonFields.parseRequiredDateTime(json['updatedAt']);
  static Value<bool> _deleted(Map<String, Object?> json) =>
      Value(json['deleted'] as bool? ?? false);
  static Value<String?> _by(Map<String, Object?> json) =>
      Value(json['updatedByDevice'] as String?);
  static String _subjectIdOf(Map<String, Object?> json) =>
      json['subjectId'] as String? ?? '';

  static Insertable<SemesterRow> semesterCompanion(Map<String, Object?> j) =>
      SemestersCompanion.insert(
        id: j['id']! as String,
        updatedAt: _at(j),
        deleted: _deleted(j),
        updatedByDevice: _by(j),
        data: ListRepository.dataOf(j),
      );

  static Insertable<SubjectRow> subjectCompanion(Map<String, Object?> j) =>
      SubjectsCompanion.insert(
        id: j['id']! as String,
        semesterId: j['semesterId'] as String? ?? '',
        updatedAt: _at(j),
        deleted: _deleted(j),
        updatedByDevice: _by(j),
        data: ListRepository.dataOf(j),
      );

  static Insertable<ClassMarkRow> markCompanion(Map<String, Object?> j) =>
      ClassMarksCompanion.insert(
        id: j['id']! as String,
        subjectId: _subjectIdOf(j),
        updatedAt: _at(j),
        deleted: _deleted(j),
        updatedByDevice: _by(j),
        data: ListRepository.dataOf(j),
      );

  static Insertable<LectureRow> lectureCompanion(Map<String, Object?> j) =>
      LecturesCompanion.insert(
        id: j['id']! as String,
        subjectId: _subjectIdOf(j),
        updatedAt: _at(j),
        deleted: _deleted(j),
        updatedByDevice: _by(j),
        data: ListRepository.dataOf(j),
      );

  static Insertable<GradeItemRow> gradeItemCompanion(Map<String, Object?> j) =>
      GradeItemsCompanion.insert(
        id: j['id']! as String,
        subjectId: _subjectIdOf(j),
        updatedAt: _at(j),
        deleted: _deleted(j),
        updatedByDevice: _by(j),
        data: ListRepository.dataOf(j),
      );
}
