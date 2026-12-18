import { z } from 'zod';

import { ToolError } from '../account_records.js';
import { addDays, isDate, weekdayNames, weekdayOf } from '../dates.js';
import {
  compareTasks,
  endOfWeek,
  namesOf,
  priorities,
  sorts,
  statusOf,
  taskDetails,
  taskLines,
  todayOf,
  toTask,
  type Position,
  type Sort,
  type Task,
} from '../tasks.js';
import { tool } from './tool.js';

export const idField = (what: string) => z.string().min(1).max(128).describe(what);

/** A date given by Claude, checked to exist. */
export function checkDate(date: string): string {
  if (!isDate(date)) throw new ToolError(`${date} is not a date that exists. Use YYYY-MM-DD.`);
  return date;
}

const look = { readOnly: true, destructive: false } as const;

/**
 * The place of a page's last task in the list. Not a number or the task
 * itself: Claude may well change the tasks of one page before it asks for the
 * next, and then the rest must still follow.
 */
const toCursor = (sort: Sort, last: Task) =>
  Buffer.from(
    JSON.stringify([
      sort,
      last.dueDate,
      last.dueTimeMinutes,
      last.priority,
      sort === 'title' ? last.title : '',
      last.createdAt,
      last.id,
    ]),
  ).toString('base64url');

const cursorParts = z.tuple([
  z.enum(sorts),
  z.string().nullable(),
  z.number().nullable(),
  z.enum(priorities),
  z.string(),
  z.string(),
  z.string(),
]);

function fromCursor(cursor: string, sort: Sort): Position {
  try {
    const [from, dueDate, dueTimeMinutes, priority, title, createdAt, id] = cursorParts.parse(
      JSON.parse(Buffer.from(cursor, 'base64url').toString()),
    );
    if (from !== sort) throw new Error();
    return { dueDate, dueTimeMinutes, priority, title, createdAt, id };
  } catch {
    throw new ToolError(
      'This cursor is not valid for this list. Use it with the same filters and sort, or start again without one.',
    );
  }
}

export const readTools = [
  tool({
    ...look,
    name: 'get_overview',
    title: 'Overview',
    description:
      "Today's date and time zone for this person, how many open tasks there are, and their categories and tags. A good first call.",
    input: z.strictObject({}),
    run: async (records) => {
      const [{ today, zone, zoneFrom }, all, categories, tags] = await Promise.all([
        todayOf(records),
        records.list('task'),
        namesOf(records, 'category'),
        namesOf(records, 'tag'),
      ]);
      const weekEnd = await endOfWeek(records, today);
      const open = all.map(toTask).filter((task) => !task.done);
      const count = (test: (due: string) => boolean) =>
        open.filter((task) => task.dueDate !== null && test(task.dueDate)).length;
      return {
        today,
        weekday: weekdayNames[weekdayOf(today) - 1],
        time_zone: zone,
        time_zone_from: zoneFrom,
        week_ends: weekEnd,
        open_tasks: {
          total: open.length,
          overdue: count((due) => due < today),
          today: count((due) => due === today),
          this_week: count((due) => due >= today && due <= weekEnd),
          no_date: open.filter((task) => task.dueDate === null).length,
        },
        categories,
        tags,
      };
    },
  }),

  tool({
    ...look,
    name: 'list_tasks',
    title: 'List tasks',
    description:
      'Finds tasks: the open ones unless `status` says otherwise. Filters combine (all must match); several tags or priorities match any of them. ' +
      'Long notes are cut short; get_task has all of a task. If there is a `next_cursor`, pass it as `cursor` with the same filters for more.',
    input: z.strictObject({
      status: z.enum(['open', 'done', 'skipped', 'all']).optional().describe('Default: open'),
      due: z
        .enum(['overdue', 'today', 'tomorrow', 'this_week', 'no_date'])
        .optional()
        .describe("overdue is before today; this_week is from today to the end of the person's week"),
      due_from: z.string().max(10).optional().describe('First due date, YYYY-MM-DD'),
      due_to: z.string().max(10).optional().describe('Last due date, YYYY-MM-DD'),
      category_id: idField('Only this category').optional(),
      tag_ids: z.array(idField('Tag id')).max(50).optional(),
      priority: z.array(z.enum(priorities)).max(4).optional(),
      text: z.string().max(200).optional().describe('Words to find in the title or notes'),
      sort: z.enum(sorts).optional().describe('Default: due. created is newest first'),
      limit: z.number().int().min(1).max(200).optional().describe('Default: 50'),
      cursor: z.string().max(50_000).optional(),
    }),
    run: async (records, input) => {
      const { status = 'open', due, sort = 'due', limit = 50 } = input;
      const from = input.due_from === undefined ? undefined : checkDate(input.due_from);
      const to = input.due_to === undefined ? undefined : checkDate(input.due_to);
      const [{ today, zone }, all, links] = await Promise.all([
        todayOf(records),
        records.list('task'),
        input.tag_ids?.length ? records.list('taskTag') : [],
      ]);
      const weekEnd = due === 'this_week' ? await endOfWeek(records, today) : today;
      const tagged = new Set(
        links.filter((l) => input.tag_ids?.includes(String(l['tagId']))).map((l) => l['taskId']),
      );
      const text = input.text?.trim().toLowerCase();
      const dueMatches = (date: string | null): boolean => {
        if (due === 'no_date') return date === null;
        if (date === null) return due === undefined && from === undefined && to === undefined;
        if (from !== undefined && date < from) return false;
        if (to !== undefined && date > to) return false;
        switch (due) {
          case undefined:
            return true;
          case 'overdue':
            return date < today;
          case 'today':
            return date === today;
          case 'tomorrow':
            return date === addDays(today, 1);
          case 'this_week':
            return date >= today && date <= weekEnd;
        }
      };
      const found = all
        .map(toTask)
        .filter(
          (task) =>
            (status === 'all' || statusOf(task) === status) &&
            dueMatches(task.dueDate) &&
            (input.category_id === undefined || task.categoryId === input.category_id) &&
            (!input.tag_ids?.length || tagged.has(task.id)) &&
            (!input.priority?.length || input.priority.includes(task.priority)) &&
            (!text ||
              task.title.toLowerCase().includes(text) ||
              task.notes.toLowerCase().includes(text)),
        )
        .sort((a, b) => compareTasks(a, b, sort));
      const after = input.cursor === undefined ? undefined : fromCursor(input.cursor, sort);
      const start = after ? found.filter((task) => compareTasks(task, after, sort) <= 0).length : 0;
      const page = found.slice(start, start + limit);
      const next = start + page.length;
      return {
        today,
        time_zone: zone,
        ...(due === 'this_week' ? { week_ends: weekEnd } : {}),
        total: found.length,
        tasks: await taskLines(records, page),
        ...(next < found.length && page.length
          ? { next_cursor: toCursor(sort, page.at(-1)!) }
          : {}),
      };
    },
  }),

  tool({
    ...look,
    name: 'get_task',
    title: 'Show a task',
    description:
      'Everything about one task: notes, dates, category, tags, subtasks, reminders. Location reminders are shown but can only be changed in Taskwise.',
    input: z.strictObject({ task_id: idField('From list_tasks') }),
    run: (records, { task_id }) => taskDetails(records, task_id),
  }),

  tool({
    ...look,
    name: 'list_categories_and_tags',
    title: 'List categories and tags',
    description: 'The categories (a task has at most one) and tags (a task can have many), with their ids.',
    input: z.strictObject({}),
    run: async (records) => ({
      categories: await namesOf(records, 'category'),
      tags: await namesOf(records, 'tag'),
    }),
  }),
];
