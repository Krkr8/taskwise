import { z } from 'zod';

import { ToolError } from '../account_records.js';
import { addDays, daysBetween, timeText, weekdayNames, weekdayOf } from '../dates.js';
import {
  classOccurrences,
  semesterLines,
  semesterRecord,
  subjectDetails,
  subjectRecord,
  toGradeItem,
  toMark,
  toSemester,
  toSubject,
} from '../lessons.js';
import { todayOf } from '../tasks.js';
import { checkDate, idField } from './read.js';
import { tool } from './tool.js';

const look = { readOnly: true, destructive: false } as const;
/** The longest time list_classes shows at once. */
const mostDays = 92;

export const lessonReadTools = [
  tool({
    ...look,
    name: 'list_semesters',
    title: 'List semesters',
    description:
      "The person's semesters with their subjects: credits, grades so far, averages and absences. A good first call for anything about studying. " +
      '`now` tells which one is running.',
    input: z.strictObject({}),
    run: async (records) => {
      const { today } = await todayOf(records);
      return { today, semesters: await semesterLines(records, today) };
    },
  }),

  tool({
    ...look,
    name: 'get_subject',
    title: 'Show a subject',
    description:
      'Everything about one subject: class times, absences, exams and grades, the grade so far (of what is graded), and what the rest needs for the pass mark.',
    input: z.strictObject({
      subject_id: idField('From list_semesters'),
      target_percent: z
        .number()
        .min(0)
        .max(100)
        .optional()
        .describe('Also say what is needed to reach this percentage of all marks'),
    }),
    run: (records, { subject_id: id, target_percent: target }) =>
      subjectDetails(records, id, target),
  }),

  tool({
    ...look,
    name: 'list_classes',
    title: 'List classes and exams',
    description: `The classes and exams of a time, by day, with whether each class was attended, absent or cancelled (mark: null is not marked). At most ${mostDays} days at once.`,
    input: z.strictObject({
      from: z.string().max(10).optional().describe('First day, YYYY-MM-DD. Default: today'),
      to: z.string().max(10).optional().describe('Last day. Default: 6 days after the first'),
      subject_id: idField('Only this subject').optional(),
      semester_id: idField('Only this semester').optional(),
    }),
    run: async (records, input) => {
      const { today } = await todayOf(records);
      const from = input.from === undefined ? today : checkDate(input.from);
      const to = input.to === undefined ? addDays(from, 6) : checkDate(input.to);
      if (to < from) throw new ToolError(`to (${to}) is before from (${from}).`);
      if (daysBetween(from, to) >= mostDays) {
        throw new ToolError(`That is more than ${mostDays} days. Ask for less at once.`);
      }
      if (input.semester_id !== undefined) await semesterRecord(records, input.semester_id);
      if (input.subject_id !== undefined) await subjectRecord(records, input.subject_id);
      const semesters = new Map(
        (await records.list('semester')).map(toSemester).map((s) => [s.id, s]),
      );
      const subjects = (await records.list('subject'))
        .map(toSubject)
        .filter(
          (s) =>
            semesters.has(s.semesterId) &&
            (input.semester_id === undefined || s.semesterId === input.semester_id) &&
            (input.subject_id === undefined || s.id === input.subject_id),
        );
      const ids = subjects.map((s) => s.id);
      const [marks, items] = await Promise.all([
        records.childrenOf('classMark', 'subjectId', ids),
        records.childrenOf('gradeItem', 'subjectId', ids),
      ]);
      const states = new Map(
        marks.map(toMark).map((m) => [`${m.subjectId}/${m.date}/${m.slotId}`, m.state]),
      );
      const names = new Map(subjects.map((s) => [s.id, { id: s.id, name: s.name }]));
      const inOrder = <T extends { date: string; at: number }>(all: T[]) =>
        all
          .sort((a, b) => (a.date < b.date ? -1 : a.date > b.date ? 1 : a.at - b.at))
          .map(({ at: _, ...line }) => line);
      return {
        today,
        from,
        to,
        classes: inOrder(
          subjects.flatMap((subject) =>
            classOccurrences(subject, semesters.get(subject.semesterId)!, { from, to }).map(
              ({ date, slot }) => ({
                at: slot.start,
                date,
                weekday: weekdayNames[weekdayOf(date) - 1],
                start: timeText(slot.start),
                end: timeText(slot.end),
                subject: names.get(subject.id),
                ...(slot.room ? { room: slot.room } : {}),
                class_time_id: slot.id,
                mark: states.get(`${subject.id}/${date}/${slot.id}`) ?? null,
              }),
            ),
          ),
        ),
        exams: inOrder(
          items.map(toGradeItem).flatMap((item) =>
            item.date === null || item.date < from || item.date > to
              ? []
              : [
                  {
                    // All-day first, as in the calendar.
                    at: item.timeMinutes ?? -1,
                    date: item.date,
                    weekday: weekdayNames[weekdayOf(item.date) - 1],
                    time: item.timeMinutes === null ? null : timeText(item.timeMinutes),
                    name: item.name,
                    kind: item.kind,
                    subject: names.get(item.subjectId),
                    grade_item_id: item.id,
                  },
                ],
          ),
        ),
      };
    },
  }),
];
