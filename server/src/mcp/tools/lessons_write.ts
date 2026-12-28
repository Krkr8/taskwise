import { z } from 'zod';

import { ToolError, type AccountRecords } from '../account_records.js';
import { weekdayNames, weekdayOf } from '../dates.js';
import { cleanName, tombstone } from '../edits.js';
import { deleteEntry, restoreEntry } from '../entries.js';
import { newId } from '../ids.js';
import {
  absences,
  classOccurrences,
  gradeItemLine,
  gradeItemRecord,
  gradeKinds,
  gradingSystems,
  lessonDefaults,
  markId,
  markStates,
  nextOrder,
  semesterLines,
  semesterRecord,
  subjectDetails,
  subjectRecord,
  toGradeItem,
  toMark,
  toScale,
  toSemester,
  toSubject,
  type ClassTime,
} from '../lessons.js';
import { todayOf } from '../tasks.js';
import { checkDate, idField } from './read.js';
import { tool } from './tool.js';
import { adds, changes, checkTime, colors, notes } from './write.js';

const semesterId = idField('From list_semesters');
const subjectId = idField('From list_semesters');
const name = z.string().min(1).max(200);
const day = z.string().max(10);
const credits = z.number().min(0).max(1000);
const percent = z.number().min(0).max(100);
const limit = z
  .number()
  .int()
  .min(0)
  .max(100)
  .describe('Percent of the classes that may be missed. New subjects start with the person’s default');
const remind = z
  .number()
  .int()
  .min(0)
  .max(10_080)
  .nullable()
  .describe('The devices ring this many minutes before; null: no reminder');
const system = z
  .enum(gradingSystems)
  .describe(
    'custom: marks only; bologna: A to F; semester: Excellent to Fail. New semesters start with the person’s default',
  );
const mark = z.number().min(0).max(100_000);

const classTimes = z
  .array(
    z.strictObject({
      id: idField('Of a class time that is there already, from get_subject').optional(),
      weekday: z.enum(weekdayNames),
      start: z.string().max(5).describe('HH:MM, 24 hours'),
      end: z.string().max(5).describe('HH:MM'),
      room: z.string().max(100).nullable().optional(),
    }),
  )
  .max(40)
  .describe('Every class of a week');

const rings =
  'A browser with Taskwise notifications on rings for this by itself. The Windows, Linux and Android apps ring once Taskwise on them has synced.';

const nothing = (id: string) =>
  new ToolError(`Nothing to change: give at least one field besides ${id}.`);

function checkDates(start: string, end: string): void {
  if (end < start) throw new ToolError(`The last day (${end}) is before the first (${start}).`);
}

/**
 * The class times to store. One that stays keeps its id, also when it is
 * given without: the marks of its classes hang on that.
 */
function readClassTimes(
  records: AccountRecords,
  given: z.infer<typeof classTimes>,
  before: readonly ClassTime[] = [],
): ClassTime[] {
  const used = new Set(given.flatMap((slot) => slot.id ?? []));
  return given.map((slot, index) => {
    const start = checkTime(slot.start, 'start');
    const end = checkTime(slot.end, 'end');
    if (end <= start) throw new ToolError(`A class ends (${slot.end}) after it starts (${slot.start}).`);
    const weekday = weekdayNames.indexOf(slot.weekday) + 1;
    if (slot.id !== undefined && !before.some((old) => old.id === slot.id)) {
      throw new ToolError(`There is no class time ${slot.id}. Leave the id out for a new one.`);
    }
    if (given.findIndex((other) => other.id !== undefined && other.id === slot.id) < index && slot.id) {
      throw new ToolError(`The class time ${slot.id} is there twice.`);
    }
    const same = before.find(
      (old) => old.weekday === weekday && old.start === start && !used.has(old.id),
    );
    const id = slot.id ?? same?.id ?? newId(records.now());
    used.add(id);
    const old = before.find((o) => o.id === id);
    const room = slot.room === undefined ? (old?.room ?? null) : slot.room?.trim() || null;
    return { id, weekday, start, end, room };
  });
}

async function semesterAfter(records: AccountRecords, id: string) {
  return (await semesterLines(records, (await todayOf(records)).today, id))[0]!;
}

async function subjectAfter(records: AccountRecords, id: string, reminds: boolean) {
  return { ...(await subjectDetails(records, id)), ...(reminds ? { note: rings } : {}) };
}

/** The grade item after a change, with what it does to the subject's grade. */
async function gradeItemAfter(records: AccountRecords, id: string, reminds: boolean) {
  const { record, subject } = await gradeItemRecord(records, id, { deleted: true });
  const { grade_so_far, needed } = await subjectDetails(records, subject.id);
  return {
    ...gradeItemLine(toGradeItem(record)),
    ...(record.deleted ? { deleted: true } : {}),
    subject: { id: subject.id, name: String(subject['name'] ?? ''), grade_so_far, needed },
    ...(reminds ? { note: rings } : {}),
  };
}

const entryKind = z
  .enum(['semester', 'subject', 'grade_item'])
  .describe('grade_item: a quiz, exam or assignment');

export const lessonWriteTools = [
  tool({
    ...adds,
    name: 'create_semester',
    title: 'Add a semester',
    description: 'Adds a semester. Look at list_semesters first. Subjects are added with create_subject.',
    input: z.strictObject({
      name,
      start: day.describe('First day of classes, YYYY-MM-DD'),
      end: day.describe('Last day of classes, YYYY-MM-DD'),
      total_credits: credits.optional().describe('What its credits should add up to'),
      grading_system: system.optional(),
      pass_mark: percent.optional().describe('Percent needed to pass'),
    }),
    run: async (records, input) => {
      const [start, end] = [checkDate(input.start), checkDate(input.end)];
      checkDates(start, end);
      const defaults = await lessonDefaults(records);
      const scale = defaults.scaleFor(input.grading_system ?? defaults.system);
      const all = (await records.list('semester')).map(toSemester);
      const id = newId(records.now());
      await records.write([
        {
          type: 'semester',
          record: {
            id,
            name: cleanName(input.name, 'name'),
            colorValue: colors.teal,
            start,
            end,
            totalCredits: input.total_credits ?? null,
            grading: { ...scale, passMark: input.pass_mark ?? scale.passMark },
            sortOrder: nextOrder(all),
            deleted: false,
          },
        },
      ]);
      return semesterAfter(records, id);
    },
  }),

  tool({
    ...changes,
    name: 'update_semester',
    title: 'Change a semester',
    description:
      'Changes the given fields of a semester and leaves the others. Classes outside its dates disappear. Another grading system brings its own bands and pass mark.',
    input: z.strictObject({
      semester_id: semesterId,
      name: name.optional(),
      start: day.optional().describe('First day of classes, YYYY-MM-DD'),
      end: day.optional().describe('Last day of classes, YYYY-MM-DD'),
      total_credits: credits.nullable().optional(),
      grading_system: system.optional(),
      pass_mark: percent.optional().describe('Percent needed to pass'),
    }),
    run: async (records, { semester_id: id, ...input }) => {
      const record = await semesterRecord(records, id);
      if (Object.values(input).every((value) => value === undefined)) throw nothing('semester_id');
      const semester = toSemester(record);
      const start = input.start === undefined ? semester.start : checkDate(input.start);
      const end = input.end === undefined ? semester.end : checkDate(input.end);
      checkDates(start, end);
      const other = input.grading_system !== undefined && input.grading_system !== semester.grading.system;
      const scale = other
        ? (await lessonDefaults(records)).scaleFor(input.grading_system!)
        : (record['grading'] ?? toScale(null));
      await records.write([
        {
          type: 'semester',
          record: {
            ...record,
            ...(input.name === undefined ? {} : { name: cleanName(input.name, 'name') }),
            start,
            end,
            ...(input.total_credits === undefined ? {} : { totalCredits: input.total_credits }),
            ...(other || input.pass_mark !== undefined
              ? {
                  grading: {
                    ...(scale as object),
                    ...(input.pass_mark === undefined ? {} : { passMark: input.pass_mark }),
                  },
                }
              : {}),
          },
        },
      ]);
      return semesterAfter(records, id);
    },
  }),

  tool({
    ...adds,
    name: 'create_subject',
    title: 'Add a subject',
    description: 'Adds a subject to a semester, with its weekly class times if they are known.',
    input: z.strictObject({
      semester_id: semesterId,
      name,
      credits: credits.optional(),
      class_times: classTimes.optional(),
      absence_limit_percent: limit.optional(),
      remind_minutes_before_class: remind.optional(),
      notes: notes.optional(),
    }),
    run: async (records, input) => {
      await semesterRecord(records, input.semester_id);
      const defaults = await lessonDefaults(records);
      const others = await records.childrenOf('subject', 'semesterId', [input.semester_id]);
      const reminder =
        input.remind_minutes_before_class === undefined
          ? defaults.remindMinutes
          : input.remind_minutes_before_class;
      const slots = readClassTimes(records, input.class_times ?? []);
      const id = newId(records.now());
      await records.write([
        {
          type: 'subject',
          record: {
            id,
            semesterId: input.semester_id,
            name: cleanName(input.name, 'name'),
            credits: input.credits ?? 0,
            classTimes: slots,
            absenceLimit: input.absence_limit_percent ?? defaults.absenceLimit,
            remindMinutes: reminder,
            notes: input.notes ?? '',
            sortOrder: nextOrder(others.map(toSubject)),
            deleted: false,
          },
        },
      ]);
      return subjectAfter(records, id, reminder !== null && slots.length > 0);
    },
  }),

  tool({
    ...changes,
    name: 'update_subject',
    title: 'Change a subject',
    description:
      'Changes the given fields of a subject and leaves the others. `class_times` replaces all of them: give the ones that stay too, with their id, or the attendance of their classes no longer counts.',
    input: z.strictObject({
      subject_id: subjectId,
      name: name.optional(),
      credits: credits.optional(),
      class_times: classTimes.optional(),
      absence_limit_percent: limit.optional(),
      remind_minutes_before_class: remind.optional(),
      notes: notes.nullable().optional(),
    }),
    run: async (records, { subject_id: id, ...input }) => {
      const { record } = await subjectRecord(records, id);
      if (Object.values(input).every((value) => value === undefined)) throw nothing('subject_id');
      const before = toSubject(record).classTimes;
      const raw = Array.isArray(record['classTimes']) ? (record['classTimes'] as object[]) : [];
      await records.write([
        {
          type: 'subject',
          record: {
            ...record,
            ...(input.name === undefined ? {} : { name: cleanName(input.name, 'name') }),
            ...(input.credits === undefined ? {} : { credits: input.credits }),
            ...(input.class_times === undefined
              ? {}
              : {
                  // What a newer app stored in one stays.
                  classTimes: readClassTimes(records, input.class_times, before).map((slot) => ({
                    ...raw.find((old) => 'id' in old && old.id === slot.id),
                    ...slot,
                  })),
                }),
            ...(input.absence_limit_percent === undefined
              ? {}
              : { absenceLimit: input.absence_limit_percent }),
            ...(input.remind_minutes_before_class === undefined
              ? {}
              : { remindMinutes: input.remind_minutes_before_class }),
            ...(input.notes === undefined ? {} : { notes: input.notes ?? '' }),
          },
        },
      ]);
      return subjectAfter(records, id, typeof input.remind_minutes_before_class === 'number');
    },
  }),

  tool({
    ...changes,
    name: 'mark_class',
    title: 'Mark a class',
    description:
      'Says whether the person attended one class, was absent, or it was cancelled (then it does not count, and does not ring). null takes the mark away.',
    input: z.strictObject({
      subject_id: subjectId,
      date: day.describe('The day of the class, YYYY-MM-DD'),
      class_time_id: idField(
        'From list_classes; needed only if the subject has several classes that day',
      ).optional(),
      mark: z.enum(markStates).nullable(),
    }),
    run: async (records, input) => {
      const { record, semester } = await subjectRecord(records, input.subject_id);
      const subject = toSubject(record);
      const date = checkDate(input.date);
      const that = classOccurrences(subject, toSemester(semester), { from: date, to: date });
      const found = that.filter(
        ({ slot }) => input.class_time_id === undefined || slot.id === input.class_time_id,
      );
      if (found.length === 0) {
        throw new ToolError(
          `${subject.name} has no ${that.length > 0 ? 'such ' : ''}class on ${weekdayNames[weekdayOf(date) - 1]}, ${date}. list_classes shows when it has.`,
        );
      }
      if (found.length > 1) {
        throw new ToolError(
          `${subject.name} has ${found.length} classes that day: give the class_time_id, from list_classes.`,
        );
      }
      const slotId = found[0]!.slot.id;
      const id = markId(subject.id, date, slotId);
      const old = await records.get('classMark', id);
      if (input.mark !== null) {
        await records.write([
          {
            type: 'classMark',
            record: {
              ...old,
              id,
              subjectId: subject.id,
              date,
              slotId,
              state: input.mark,
              deleted: false,
            },
          },
        ]);
      } else if (old && !old.deleted) {
        await records.write([tombstone('classMark', old)]);
      }
      const marks = await records.childrenOf('classMark', 'subjectId', [subject.id]);
      const { absent, total, percent: missed, level } = absences(
        subject,
        toSemester(semester),
        marks.map(toMark),
      );
      return {
        subject: { id: subject.id, name: subject.name },
        date,
        class_time_id: slotId,
        mark: input.mark,
        absent,
        of_classes: total,
        percent: missed === null ? null : Math.round(missed * 100) / 100,
        limit_percent: subject.absenceLimit,
        ...(level === 'ok'
          ? {}
          : { note: level === 'over' ? 'The absence limit is reached.' : 'Close to the absence limit.' }),
      };
    },
  }),

  tool({
    ...adds,
    name: 'create_grade_item',
    title: 'Add an exam or grade',
    description:
      'Adds a quiz, an exam or an assignment to a subject, with its full mark, and the score once it is graded. With a date it is in the calendar as an exam.',
    input: z.strictObject({
      subject_id: subjectId,
      name,
      kind: z.enum(gradeKinds).optional().describe('Default: other'),
      full_mark: mark.gt(0).describe('The most it can give, in marks of the whole subject'),
      score: mark.nullable().optional().describe('Only when it is graded'),
      date: day.optional().describe('YYYY-MM-DD'),
      time: z.string().max(5).optional().describe('HH:MM; needs a date. Without it: all day'),
      remind_minutes_before: remind.optional().describe('Needs a date. Default: no reminder'),
    }),
    run: async (records, input) => {
      await subjectRecord(records, input.subject_id);
      const date = input.date === undefined ? null : checkDate(input.date);
      if (date === null && (input.time !== undefined || typeof input.remind_minutes_before === 'number')) {
        throw new ToolError('time and remind_minutes_before need a date.');
      }
      const others = await records.childrenOf('gradeItem', 'subjectId', [input.subject_id]);
      const id = newId(records.now());
      const reminder = input.remind_minutes_before ?? null;
      await records.write([
        {
          type: 'gradeItem',
          record: {
            id,
            subjectId: input.subject_id,
            name: cleanName(input.name, 'name'),
            kind: input.kind ?? 'other',
            score: input.score ?? null,
            fullMark: input.full_mark,
            date,
            timeMinutes: input.time === undefined ? null : checkTime(input.time, 'time'),
            remindMinutes: reminder,
            sortOrder: nextOrder(others.map(toGradeItem)),
            deleted: false,
          },
        },
      ]);
      return gradeItemAfter(records, id, reminder !== null);
    },
  }),

  tool({
    ...changes,
    name: 'update_grade_item',
    title: 'Change an exam or grade',
    description:
      'Changes the given fields of a quiz, exam or assignment and leaves the others: also its score, once it is graded. null clears a field; without a date there is no time and no reminder either.',
    input: z.strictObject({
      grade_item_id: idField('From get_subject or list_classes'),
      name: name.optional(),
      kind: z.enum(gradeKinds).optional(),
      full_mark: mark.gt(0).optional(),
      score: mark.nullable().optional(),
      date: day.nullable().optional().describe('YYYY-MM-DD'),
      time: z.string().max(5).nullable().optional().describe('HH:MM; null: all day'),
      remind_minutes_before: remind.optional(),
    }),
    run: async (records, { grade_item_id: id, ...input }) => {
      const { record } = await gradeItemRecord(records, id);
      if (Object.values(input).every((value) => value === undefined)) throw nothing('grade_item_id');
      const item = toGradeItem(record);
      const date =
        input.date === undefined ? item.date : input.date === null ? null : checkDate(input.date);
      if (date === null && (input.time || typeof input.remind_minutes_before === 'number')) {
        throw new ToolError('time and remind_minutes_before need a date.');
      }
      await records.write([
        {
          type: 'gradeItem',
          record: {
            ...record,
            ...(input.name === undefined ? {} : { name: cleanName(input.name, 'name') }),
            ...(input.kind === undefined ? {} : { kind: input.kind }),
            ...(input.full_mark === undefined ? {} : { fullMark: input.full_mark }),
            ...(input.score === undefined ? {} : { score: input.score }),
            date,
            timeMinutes:
              date === null || input.time === null
                ? null
                : input.time === undefined
                  ? item.timeMinutes
                  : checkTime(input.time, 'time'),
            remindMinutes:
              date === null
                ? null
                : input.remind_minutes_before === undefined
                  ? item.remindMinutes
                  : input.remind_minutes_before,
          },
        },
      ]);
      return gradeItemAfter(records, id, typeof input.remind_minutes_before === 'number');
    },
  }),

  tool({
    ...changes,
    name: 'delete_semester_entry',
    title: 'Delete a semester, subject or grade',
    description:
      'Deletes a semester, a subject or a grade item, with everything in it (subjects, attendance, grades), on every device. restore_semester_entry brings it back for 90 days; keep its id for that.',
    input: z.strictObject({ kind: entryKind, id: idField('From list_semesters or get_subject') }),
    run: async (records, { kind, id }) => {
      const { type, record } = await entry(records, kind, id);
      if (!record.deleted) await deleteEntry(records, type, record);
      return { id, name: String(record['name'] ?? ''), deleted: true };
    },
  }),

  tool({
    ...adds,
    name: 'restore_semester_entry',
    title: 'Restore a deleted semester, subject or grade',
    description:
      'Brings back a semester, a subject or a grade item deleted in the last 90 days, with everything that was deleted together with it.',
    input: z.strictObject({ kind: entryKind, id: idField('The id it had') }),
    run: async (records, { kind, id }) => {
      const { type, record, inside } = await entry(records, kind, id);
      const gone = inside.find((parent) => parent.record.deleted);
      if (gone) {
        throw new ToolError(
          `The ${gone.kind} it was in is deleted too. Restore that one first (id ${gone.record.id}).`,
        );
      }
      if (record.deleted) await restoreEntry(records, type, record);
      return kind === 'semester'
        ? semesterAfter(records, id)
        : kind === 'subject'
          ? subjectAfter(records, id, false)
          : gradeItemAfter(records, id, false);
    },
  }),
];

/** Something in the semesters by its kind and id, deleted or not, with what it is in. */
async function entry(records: AccountRecords, kind: z.infer<typeof entryKind>, id: string) {
  const deleted = { deleted: true };
  switch (kind) {
    case 'semester':
      return {
        type: 'semester' as const,
        record: await semesterRecord(records, id, deleted),
        inside: [],
      };
    case 'subject': {
      const { record, semester } = await subjectRecord(records, id, deleted);
      return {
        type: 'subject' as const,
        record,
        inside: [{ kind: 'semester', record: semester }],
      };
    }
    case 'grade_item': {
      const { record, subject, semester } = await gradeItemRecord(records, id, deleted);
      return {
        type: 'gradeItem' as const,
        record,
        inside: [
          { kind: 'semester', record: semester },
          { kind: 'subject', record: subject },
        ],
      };
    }
  }
}
