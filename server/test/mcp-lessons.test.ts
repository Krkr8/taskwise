import { readFileSync } from 'node:fs';

import { describe, expect, it } from 'vitest';

import { atLocalTime, localTime, timeText } from '../src/mcp/dates.js';
import {
  absences,
  average,
  markId,
  needed,
  subjectGrade,
  toGradeItem,
  toMark,
  toScale,
  toSemester,
  toSubject,
} from '../src/mcp/lessons.js';
import { planTask } from '../src/push/plan.js';
import { lessonSources } from '../src/push/refresh.js';
import { record } from './helpers.js';
import { connectorApp } from './mcp-helpers.js';

const json = (path: string) =>
  JSON.parse(readFileSync(new URL(`../../shared/test/fixtures/${path}`, import.meta.url), 'utf8'));
const samples = json('sync/records.json').records as Record<string, Record<string, unknown>>;
/** Written by the app's rules; see shared/test/lessons_fixtures_test.dart. */
const fixtures = json('lessons.json');

/** One person with a phone in Baghdad (15:00 on Saturday 2026-10-31) and Claude, with the semesters. */
async function claudeAndPhone() {
  const t = await connectorApp();
  const phone = await t.login('phone', 'android', { timeZone: 'Asia/Baghdad' });
  const { access_token } = await t.connect('owner', 'write', true);
  const claude = (name: string, args: object = {}) => t.call(access_token, name, args);
  const at = (ms = t.clock.now) => new Date(ms).toISOString();
  const push = async (...changes: [type: string, id: string, fields: object, updatedAt?: string][]) => {
    const { status } = await t.request('POST', '/sync', {
      token: phone,
      body: {
        changes: changes.map(([type, id, fields, updatedAt = at()]) => ({
          type,
          record: record(id, updatedAt, fields),
        })),
      },
    });
    expect(status).toBe(200);
  };
  const pull = async (type: string): Promise<any[]> =>
    (await t.request('GET', '/sync?since=0&limit=1000', { token: phone })).body.changes
      .filter((c: any) => c.type === type)
      .map((c: any) => c.record);
  const live = async (type: string) => (await pull(type)).filter((r) => !r.deleted);
  const stored = async (type: string, id: string) => (await pull(type)).find((r) => r.id === id);
  return { ...t, phone, claude, push, pull, live, stored, at };
}

const autumn = { name: 'Autumn', start: '2026-10-01', end: '2027-01-31' };
const monday = { weekday: 'monday', start: '10:00', end: '11:30', room: '12' };
const wednesday = { weekday: 'wednesday', start: '08:30', end: '10:00' };

/** The same with a semester and a subject, both made by Claude. */
async function maths() {
  const t = await claudeAndPhone();
  const semester = await t.claude('create_semester', autumn);
  const subject = await t.claude('create_subject', {
    semester_id: semester.id,
    name: 'Maths',
    credits: 6,
    class_times: [monday, wednesday],
  });
  const mark = (date: string, state: string | null, extra: object = {}) =>
    t.claude('mark_class', { subject_id: subject.id, date, mark: state, ...extra });
  const update = (args: object) => t.claude('update_subject', { subject_id: subject.id, ...args });
  const grade = (args: object) => t.claude('create_grade_item', { subject_id: subject.id, ...args });
  const show = (args: object = {}) => t.claude('get_subject', { subject_id: subject.id, ...args });
  return { ...t, semester, subject, mark, update, grade, show };
}

describe("the rules are the app's", () => {
  const env = { updatedAt: '2026-01-01T00:00:00.000Z', deleted: false };
  const subjectOf = (f: any) =>
    toSubject({
      id: 'math',
      semesterId: 'sem',
      name: 'Maths',
      classTimes: f.classTimes,
      absenceLimit: f.absenceLimit,
      remindMinutes: f.remind,
      ...env,
    });
  const semesterOf = (f: any) => toSemester({ id: 'sem', name: 'Spring', start: f.start, end: f.end, ...env });
  const marksOf = (f: any) =>
    f.marks.map((m: any, i: number) => toMark({ id: `m${i}`, subjectId: 'math', ...m, ...env }));

  it('ids', () => {
    for (const { subject, date, slot, id } of fixtures.ids) expect(markId(subject, date, slot)).toBe(id);
  });

  it('the scales systems start with, for a person without own defaults', async () => {
    const t = await claudeAndPhone();
    for (const { system, scale } of fixtures.scales) {
      const made = await t.claude('create_semester', { ...autumn, grading_system: system });
      expect((await t.stored('semester', made.id)).grading).toEqual(scale);
      expect(toScale(scale)).toEqual(scale);
    }
  });

  it.each(fixtures.absences as any[])('absences: $name', (f) => {
    expect(absences(subjectOf(f), semesterOf(f), marksOf(f))).toEqual(f.result);
  });

  it.each(fixtures.grades as any[])('grades: $name', (f) => {
    const scale = toScale(fixtures.scales.find((s: any) => s.system === f.system).scale);
    const grade = subjectGrade(f.items, scale);
    expect(grade ? { ...grade, band: grade.band ?? null } : null).toEqual(f.grade);
    expect(
      [scale.passMark, 70, 100].map((target) => {
        const found = needed(f.items, target);
        if (!found) return null;
        return found.result === 'points' ? [found.points, found.ofRemaining] : found.result;
      }),
    ).toEqual(f.needed);
  });

  it('averages', () => {
    for (const f of fixtures.averages) {
      const subjects = f.subjects.map(([credits, percent]: [number, number | null]) => ({
        credits,
        percent: percent ?? undefined,
      }));
      expect(average(subjects) ?? null).toBe(f.average);
    }
  });

  it.each(fixtures.plans as any[])('reminders: $name', (f) => {
    for (const zone of ['Asia/Baghdad', 'UTC', 'America/New_York', 'Europe/London']) {
      const [date, time] = f.now.split('T');
      const [h, m] = time.split(':').map(Number);
      const now = atLocalTime(date, h * 60 + m, zone);
      const gradeItems = f.items.map((g: any) =>
        toGradeItem({ ...g, subjectId: 'math', fullMark: 10, timeMinutes: g.time, remindMinutes: g.remind, ...env }),
      );
      const sources = lessonSources(
        { semesters: [semesterOf(f)], subjects: [subjectOf(f)], marks: marksOf(f), gradeItems },
        localTime(now, zone).date,
      );
      const made = sources
        .flatMap(({ task, reminders, title, skip }) =>
          planTask(task, reminders, { now, zone, allDayMinutes: 540 })
            .filter((p) => !skip?.has(p.occurrence))
            .map((p) => ({ ...p, taskId: task.id, title: title({ arabic: false, hours24: false }) })),
        )
        .sort((a, b) => a.fireAt - b.fireAt)
        .map(({ key, taskId, title, fireAt, occurrence }) => {
          const at = localTime(fireAt, zone);
          return { key, taskId, title, fireAt: `${at.date}T${timeText(at.minutes)}`, occurrence };
        });
      expect(made, zone).toEqual(f.plan);
    }
  });
});

describe('semesters and subjects', () => {
  it('writes the records the app itself would write', async () => {
    const t = await maths();
    await t.mark('2026-11-02', 'absent');
    await t.grade({ name: 'Final', full_mark: 60 });
    for (const type of ['semester', 'subject', 'classMark', 'gradeItem']) {
      const [made] = await t.live(type);
      expect(Object.keys(made).sort(), type).toEqual(Object.keys(samples[type]!).sort());
    }
    const [subject] = await t.live('subject');
    expect(Object.keys(subject.classTimes[0])).toEqual(
      Object.keys((samples['subject']!['classTimes'] as object[])[0]!),
    );
    expect(subject).toMatchObject({ semesterId: t.semester.id, credits: 6, absenceLimit: 15, remindMinutes: null });
  });

  it("starts from the person's own defaults", async () => {
    const t = await claudeAndPhone();
    const bands = [{ label: 'Top', min: 85 }, { label: 'Rest', min: 0 }];
    const value = JSON.stringify({
      system: 'bologna',
      scales: { bologna: { system: 'bologna', passMark: 60, bands } },
      absenceLimit: 10,
      remindMinutes: 20,
    });
    await t.push(['setting', 'lesson_defaults', { value }]);
    const semester = await t.claude('create_semester', autumn);
    expect(semester.grading).toEqual({
      system: 'bologna',
      pass_mark: 60,
      bands: [{ name: 'Top', from_percent: 85 }, { name: 'Rest', from_percent: 0 }],
    });
    expect(await t.claude('create_subject', { semester_id: semester.id, name: 'Maths' })).toMatchObject({
      absences: { limit_percent: 10 },
      remind_minutes_before_class: 20,
    });
    // Without a reminder if the person says so.
    expect(
      await t.claude('create_subject', { semester_id: semester.id, name: 'Physics', remind_minutes_before_class: null }),
    ).toMatchObject({ remind_minutes_before_class: null });
    expect((await t.live('subject')).map((s) => s.sortOrder).sort()).toEqual([0, 1]);
  });

  it('changes only what it is given, and keeps fields it does not know', async () => {
    const t = await claudeAndPhone();
    await t.push(
      ['semester', 's', { ...autumn, colorValue: 7, totalCredits: 30, grading: { system: 'custom', passMark: 50, bands: [], extra: 1 }, sortOrder: 0, fromTheFuture: 1 }],
      ['subject', 'm', { semesterId: 's', name: 'Maths', credits: 6, classTimes: [{ id: 'mo', weekday: 1, start: 600, end: 690, room: '12', extra: 1 }], absenceLimit: 15, remindMinutes: 15, notes: '', sortOrder: 0, fromTheFuture: 1 }],
    );
    await t.claude('update_semester', { semester_id: 's', pass_mark: 60 });
    expect(await t.stored('semester', 's')).toMatchObject({
      colorValue: 7,
      totalCredits: 30,
      grading: { system: 'custom', passMark: 60, extra: 1 },
      fromTheFuture: 1,
    });
    await t.claude('update_subject', { subject_id: 'm', class_times: [{ ...monday, start: '10:15' , id: 'mo' }] });
    expect(await t.stored('subject', 'm')).toMatchObject({
      credits: 6,
      remindMinutes: 15,
      classTimes: [{ id: 'mo', start: 615, extra: 1 }],
      fromTheFuture: 1,
    });
    expect(await t.claude('update_semester', { semester_id: 's', grading_system: 'bologna' })).toMatchObject({
      grading: { system: 'bologna', pass_mark: 50 },
    });
  });

  it('a class time that stays keeps its id, so its attendance still counts', async () => {
    const t = await maths();
    await t.mark('2026-11-02', 'absent');
    const [mondayId, wednesdayId] = t.subject.class_times.map((c: any) => c.id);
    // Given without ids: the same day and time is the same class.
    const same = await t.update({ class_times: [wednesday, { ...monday, room: null, end: '12:00' }] });
    expect(same.class_times.map((c: any) => [c.id, c.end, c.room])).toEqual([
      [wednesdayId, '10:00', null],
      [mondayId, '12:00', null],
    ]);
    expect(same.absences).toMatchObject({ absent: 1 });
    // Another day under its id: marks of the old day don't count any more.
    const moved = await t.update({ class_times: [{ ...monday, id: mondayId, weekday: 'tuesday' }] });
    expect(moved.absences).toMatchObject({ absent: 0, marks_of_classes_that_moved: 1 });
    expect((await t.update({ class_times: [{ ...monday, id: 'nope' }] })).error).toContain('no class time');
    expect((await t.update({ class_times: [{ ...monday, id: mondayId }, { ...wednesday, id: mondayId }] })).error).toContain('twice');
    expect((await t.update({ class_times: [{ ...monday, end: '09:00' }] })).error).toContain('ends');
  });

  it('refuses what makes no sense, and then writes nothing', async () => {
    const t = await maths();
    const before = await t.rows('records', 1);
    for (const [tool, args] of [
      ['create_semester', { ...autumn, end: '2026-09-01' }],
      ['create_semester', { ...autumn, start: '2026-02-30' }],
      ['create_semester', { ...autumn, name: ' ' }],
      ['update_semester', { semester_id: t.semester.id }],
      ['update_semester', { semester_id: t.semester.id, start: '2027-03-01' }],
      ['update_semester', { semester_id: 'nope', name: 'x' }],
      ['create_subject', { semester_id: 'nope', name: 'x' }],
      ['update_subject', { subject_id: t.subject.id }],
      ['create_grade_item', { subject_id: t.subject.id, name: 'x', full_mark: 0 }],
      ['create_grade_item', { subject_id: t.subject.id, name: 'x', full_mark: 5, time: '09:00' }],
      ['create_grade_item', { subject_id: t.subject.id, name: 'x', full_mark: 5, remind_minutes_before: 5 }],
      ['mark_class', { subject_id: t.subject.id, date: '2026-11-03', mark: 'absent' }],
      ['mark_class', { subject_id: t.subject.id, date: '2027-03-01', mark: 'absent' }],
      ['list_classes', { from: '2026-11-03', to: '2026-11-02' }],
      ['list_classes', { from: '2026-01-01', to: '2026-12-31' }],
    ] as const) {
      expect(await t.claude(tool, args), `${tool} ${JSON.stringify(args)}`).toHaveProperty('error');
    }
    expect(await t.rows('records', 1)).toEqual(before);
  });
});

describe('classes', () => {
  it('are marked under the id every device gives, and the mark can be changed and taken away', async () => {
    const t = await maths();
    const slot = t.subject.class_times[0].id;
    // 17 Mondays and 17 Wednesdays.
    expect(await t.mark('2026-11-02', 'absent')).toMatchObject({ class_time_id: slot, mark: 'absent', absent: 1, of_classes: 34 });
    const id = markId(t.subject.id, '2026-11-02', slot);
    expect(await t.stored('classMark', id)).toMatchObject({ state: 'absent', date: '2026-11-02', slotId: slot });
    expect(await t.mark('2026-11-02', 'cancelled')).toMatchObject({ absent: 0, of_classes: 33 });
    await t.mark('2026-11-02', null);
    expect((await t.stored('classMark', id)).deleted).toBe(true);
    await t.mark('2026-11-02', 'attended');
    expect(await t.live('classMark')).toMatchObject([{ id, state: 'attended' }]);
  });

  it('two on one day: asks which', async () => {
    const t = await maths();
    const { class_times } = await t.update({ class_times: [monday, { ...monday, start: '13:00', end: '14:00' }] });
    expect((await t.mark('2026-11-02', 'attended')).error).toContain('class_time_id');
    expect(await t.mark('2026-11-02', 'attended', { class_time_id: class_times[1].id })).toMatchObject({ mark: 'attended' });
  });

  it('says when the absence limit is near', async () => {
    const t = await maths();
    await t.claude('update_semester', { semester_id: t.semester.id, end: '2026-10-31' });
    // 9 classes: one absence is 11%, two are 22%.
    await t.update({ absence_limit_percent: 20 });
    expect(await t.mark('2026-10-05', 'absent')).not.toHaveProperty('note');
    expect((await t.mark('2026-10-07', 'absent')).note).toContain('reached');
  });

  it('are listed by day with exams, for one week by default', async () => {
    const t = await maths();
    await t.mark('2026-11-04', 'cancelled');
    await t.grade({ name: 'Midterm', kind: 'midterm', full_mark: 30, date: '2026-11-04', time: '12:00' });
    await t.grade({ name: 'Quiz', kind: 'quiz', full_mark: 5, date: '2026-11-04' });
    await t.grade({ name: 'Final', kind: 'final', full_mark: 60, date: '2027-01-30' });
    const week = await t.claude('list_classes');
    expect(week).toMatchObject({ today: '2026-10-31', from: '2026-10-31', to: '2026-11-06' });
    expect(week.classes).toMatchObject([
      { date: '2026-11-02', weekday: 'monday', start: '10:00', end: '11:30', room: '12', subject: { name: 'Maths' }, mark: null },
      { date: '2026-11-04', start: '08:30', mark: 'cancelled' },
    ]);
    expect(week.exams).toMatchObject([
      { name: 'Quiz', time: null },
      { name: 'Midterm', time: '12:00', kind: 'midterm' },
    ]);
    expect((await t.claude('list_classes', { from: '2027-01-30', to: '2027-03-01' })).classes).toEqual([]);
  });
});

describe('grades', () => {
  it('the grade so far, what the rest needs, and the average', async () => {
    const t = await maths();
    await t.grade({ name: 'Quiz', kind: 'quiz', full_mark: 10, score: 8.5 });
    const midterm = await t.grade({ name: 'Midterm', full_mark: 30, score: 24 });
    expect(midterm.subject.grade_so_far).toEqual({ percent: 81.25, band: 'very good', passed: true });
    const { id } = await t.grade({ name: 'Final', kind: 'final', full_mark: 60 });
    expect(await t.show({ target_percent: 90 })).toMatchObject({
      needed: [
        { percent: 50, result: 'points', points: 17.5, of_marks_not_graded_yet: 60 },
        { percent: 90, result: 'points', points: 57.5, of_marks_not_graded_yet: 60 },
      ],
    });
    await t.claude('create_subject', { semester_id: t.semester.id, name: 'Physics', credits: 3 });
    expect((await t.claude('list_semesters')).semesters).toMatchObject([
      {
        name: 'Autumn',
        now: true,
        credits: { of_subjects: 9, planned: null },
        average: { percent: 81.25, band: 'very good' },
        subjects: [{ name: 'Maths', grade: { percent: 81.25 } }, { name: 'Physics', grade: null }],
      },
    ]);
    expect(await t.claude('update_grade_item', { grade_item_id: id, score: 30 })).toMatchObject({
      score: 30,
      subject: { grade_so_far: { percent: 62.5, band: 'fair' } },
    });
  });

  it('an exam: without a date there is no time and no reminder', async () => {
    const t = await maths();
    const { id } = await t.grade({ name: 'Final', full_mark: 60, date: '2027-01-30', time: '09:00', remind_minutes_before: 1440 });
    const change = (args: object) => t.claude('update_grade_item', { grade_item_id: id, ...args });
    expect(await change({ date: '2027-01-29' })).toMatchObject({ date: '2027-01-29', time: '09:00', remind_minutes_before: 1440 });
    expect(await change({ time: null })).toMatchObject({ time: null });
    expect(await change({ date: null })).not.toHaveProperty('time');
    expect(await t.stored('gradeItem', id)).toMatchObject({ date: null, timeMinutes: null, remindMinutes: null });
    expect(await change({ time: '10:00' })).toHaveProperty('error');
  });
});

describe('deleting and bringing back', () => {
  it('a semester with everything in it; what was deleted before stays deleted', async () => {
    const t = await maths();
    await t.mark('2026-11-02', 'absent');
    await t.grade({ name: 'Final', full_mark: 60 });
    const quiz = await t.grade({ name: 'Quiz', full_mark: 5 });
    await t.push(['lecture', 'l', { subjectId: t.subject.id, title: 'Old lecture' }]);
    const act = (what: string, kind: string, id: string) => {
      t.clock.now += 1000;
      return t.claude(`${what}_semester_entry`, { kind, id });
    };
    await act('delete', 'grade_item', quiz.id);
    expect(await act('delete', 'semester', t.semester.id)).toEqual({ id: t.semester.id, name: 'Autumn', deleted: true });
    const types = ['semester', 'subject', 'classMark', 'lecture', 'gradeItem'];
    for (const type of types) expect(await t.live(type), type).toEqual([]);
    expect((await t.claude('list_semesters')).semesters).toEqual([]);
    expect(await t.show()).toMatchObject({ deleted: true });
    expect((await act('restore', 'subject', t.subject.id)).error).toContain(t.semester.id);
    expect(await act('restore', 'semester', t.semester.id)).toMatchObject({
      subjects: [{ name: 'Maths', absences: { absent: 1 } }],
    });
    for (const type of types) expect(await t.live(type), type).toHaveLength(1);
    expect(await act('restore', 'grade_item', quiz.id)).toMatchObject({ name: 'Quiz' });
    expect(await t.live('gradeItem')).toHaveLength(2);
  });

  it('a subject on its own', async () => {
    const t = await maths();
    await t.claude('delete_semester_entry', { kind: 'subject', id: t.subject.id });
    expect((await t.claude('list_semesters')).semesters).toMatchObject([{ name: 'Autumn', subjects: [] }]);
    expect((await t.update({ name: 'x' })).error).toContain('restore_semester_entry');
    expect(await t.claude('restore_semester_entry', { kind: 'subject', id: t.subject.id })).toMatchObject({ name: 'Maths' });
  });
});
