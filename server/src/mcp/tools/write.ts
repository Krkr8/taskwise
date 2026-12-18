import { z } from 'zod';

import { ToolError, type AccountRecords, type RecordChange } from '../account_records.js';
import { minutesOf, weekdayNames, weekdayOf } from '../dates.js';
import {
  cleanName,
  defaultReminders,
  findOrCreateTags,
  latestCopy,
  newSubtasks,
  nextCopy,
  reminderChanges,
  tagLinkChanges,
  tombstone,
} from '../edits.js';
import { newId } from '../ids.js';
import {
  firstDate,
  formatRule,
  frequencies,
  parseRule,
  withStart,
  type Repeat,
} from '../recurrence.js';
import {
  namesOf,
  priorities,
  repeatOf,
  taskDetails,
  taskRecord,
  toTask,
  type Task,
} from '../tasks.js';
import { checkDate, idField } from './read.js';
import { tool } from './tool.js';

const adds = { readOnly: false, destructive: false } as const;
const changes = { readOnly: false, destructive: true } as const;

const taskId = idField('From list_tasks');
const title = z.string().min(1).max(500);
const notes = z.string().max(50_000).describe('Plain text or simple markdown');
const dueDate = z.string().max(10).describe("YYYY-MM-DD, in the person's time zone");
const dueTime = z.string().max(5).describe('HH:MM, 24 hours; needs a due date. Without it the task is all-day');
const priority = z.enum(priorities);
const categoryId = idField('From list_categories_and_tags');
const tagNames = z.array(z.string().max(100)).max(20).describe('Tag names; new ones are made');
const reminders = z
  .array(z.number().int().min(0).max(525_600))
  .max(10)
  .describe('Minutes before the due time (0: at that time). Needs a due date');
const weekday = z.enum(weekdayNames);
const repeat = z
  .strictObject({
    frequency: z.enum(frequencies),
    interval: z.number().int().min(1).max(999).optional().describe('2 with weekly: every two weeks'),
    weekdays: z
      .array(weekday)
      .min(1)
      .max(7)
      .optional()
      .describe('Only with weekly. Default: the weekday of the due date'),
    month_day: z
      .number()
      .int()
      .min(1)
      .max(31)
      .optional()
      .describe('Only with monthly; 31 is the last day of shorter months. Default: the day of the due date'),
    nth_weekday: z
      .strictObject({ n: z.number().int().min(-1).max(4), weekday })
      .optional()
      .describe('Only with monthly, instead of month_day: n is 1 to 4, or -1 for the last one of the month'),
    until: z.string().max(10).optional().describe('Last possible date, YYYY-MM-DD'),
    count: z
      .number()
      .int()
      .min(1)
      .max(9999)
      .optional()
      .describe('How many times in all, from the due date on; instead of until'),
  })
  .describe('Needs a due date, the first time. Completing the task makes the next one');

/** The text a task keeps for a repeat rule that starts on its due date. */
function checkRepeat(given: Repeat, start: string): string {
  const { frequency, nth_weekday: nth } = given;
  if (given.weekdays && frequency !== 'weekly') {
    throw new ToolError('repeat.weekdays only goes with weekly.');
  }
  if ((given.month_day !== undefined || nth) && frequency !== 'monthly') {
    throw new ToolError('repeat.month_day and repeat.nth_weekday only go with monthly.');
  }
  if (given.month_day !== undefined && nth) {
    throw new ToolError('Use repeat.month_day or repeat.nth_weekday, not both.');
  }
  if (nth?.n === 0) {
    throw new ToolError('repeat.nth_weekday.n must be 1 to 4, or -1 for the last one.');
  }
  if (given.until !== undefined && given.count !== undefined) {
    throw new ToolError('Use repeat.until or repeat.count, not both.');
  }
  const until = given.until === undefined ? null : checkDate(given.until);
  if (until !== null && until < start) {
    throw new ToolError(`repeat.until (${until}) is before the due date (${start}).`);
  }
  const number = (name: (typeof weekdayNames)[number]) => weekdayNames.indexOf(name) + 1;
  return formatRule({
    frequency,
    start,
    interval: given.interval ?? 1,
    weekdays: [...new Set(given.weekdays?.map(number))].sort(),
    monthDay: given.month_day ?? null,
    nthWeekday: nth ? { n: nth.n, weekday: number(nth.weekday) } : null,
    until,
    count: given.count ?? null,
  });
}

/** Minutes after midnight of a time given by Claude. */
function checkTime(time: string): number {
  if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(time)) {
    throw new ToolError(`${time} is not a due_time. Use HH:MM from 00:00 to 23:59.`);
  }
  return minutesOf(time);
}

async function checkCategory(records: AccountRecords, id: string): Promise<string> {
  const category = await records.get('category', id);
  if (!category || category.deleted) {
    throw new ToolError('No such category. list_categories_and_tags has the ids.');
  }
  return id;
}

const needsDate = (what: string) => new ToolError(`${what} needs a due_date.`);

/** The task after a change, with what is worth knowing about it. */
async function changed(
  records: AccountRecords,
  id: string,
  { written = [], more = {}, notes = [] }: {
    written?: readonly RecordChange[];
    more?: object;
    notes?: readonly (string | undefined)[];
  } = {},
) {
  const reminded = written.some(({ type, record }) => type === 'reminder' && !record.deleted);
  const note = [
    ...notes,
    reminded
      ? 'A device rings for this once Taskwise on it has synced. A reminder that is due very soon can be late or missed, above all on an iPhone.'
      : undefined,
  ]
    .filter((text) => text !== undefined)
    .join(' ');
  return { ...(await taskDetails(records, id)), ...more, ...(note ? { note } : {}) };
}

/** Something to say about a rule that was just set on a task due on its start. */
function repeatNote(text: string | null): string | undefined {
  const rule = parseRule(text);
  if (!rule) return undefined;
  const first = firstDate(rule);
  if (first === rule.start) return undefined;
  const due = `The due date (${weekdayNames[weekdayOf(rule.start) - 1]}, ${rule.start})`;
  return first === null
    ? `${due} is after the end of the repeat, so there will be no next copy.`
    : `${due} is not one of the repeat's own days; the first of those is ${first}. Tell the person, in case that is not what they meant.`;
}

const copyLine = (copy: Task) => ({ id: copy.id, due_date: copy.dueDate, repeat: repeatOf(copy) });

async function subtaskRecord(records: AccountRecords, id: string) {
  const subtask = await records.get('subtask', id);
  if (!subtask || subtask.deleted) throw new ToolError('No such subtask.');
  const parent = String(subtask['taskId']);
  await taskRecord(records, parent);
  return { subtask, taskId: parent };
}

/** The app's category colours (`categoryPalette`), as ARGB. */
const colors = {
  red: 0xffe53935,
  pink: 0xffd81b60,
  purple: 0xff8e24aa,
  indigo: 0xff3949ab,
  blue: 0xff1e88e5,
  teal: 0xff00897b,
  green: 0xff43a047,
  orange: 0xfff4511e,
  amber: 0xffffb300,
  brown: 0xff6d4c41,
  grey: 0xff546e7a,
} as const;
const colorNames = Object.keys(colors) as (keyof typeof colors)[];

export const writeTools = [
  tool({
    ...adds,
    name: 'create_task',
    title: 'Add a task',
    description:
      "Adds a task. Only the title is needed. A task with a time gets the person's default reminder unless `reminders_minutes_before` is given ([] for none).",
    input: z.strictObject({
      title,
      notes: notes.optional(),
      due_date: dueDate.optional(),
      due_time: dueTime.optional(),
      repeat: repeat.optional(),
      priority: priority.optional(),
      category_id: categoryId.optional(),
      tags: tagNames.optional(),
      subtasks: z.array(title).max(50).optional().describe('Titles, in order'),
      reminders_minutes_before: reminders.optional(),
    }),
    run: async (records, input) => {
      const id = newId(records.now());
      const date = input.due_date === undefined ? null : checkDate(input.due_date);
      const minutes = input.due_time === undefined ? null : checkTime(input.due_time);
      if (date === null && minutes !== null) throw needsDate('due_time');
      if (date === null && input.reminders_minutes_before?.length) {
        throw needsDate('reminders_minutes_before');
      }
      if (date === null && input.repeat) throw needsDate('repeat');
      const rule = date !== null && input.repeat ? checkRepeat(input.repeat, date) : null;
      const name = cleanName(input.title);
      const category =
        input.category_id === undefined ? null : await checkCategory(records, input.category_id);
      const tags = await findOrCreateTags(records, input.tags ?? []);
      const before =
        input.reminders_minutes_before ??
        (minutes === null ? [] : await defaultReminders(records));
      const written: RecordChange[] = [
        {
          type: 'task',
          record: {
            id,
            title: name,
            notes: input.notes ?? '',
            dueDate: date,
            dueTimeMinutes: minutes,
            priority: input.priority ?? 'none',
            categoryId: category,
            done: false,
            skipped: false,
            completedAt: null,
            recurrenceRule: rule,
            notifyAllDevices: true,
            createdAt: new Date(records.now()).toISOString(),
            deleted: false,
          },
        },
        ...newSubtasks(records, id, input.subtasks ?? []),
        ...tags.changes,
        ...tagLinkChanges(records, id, [], tags.ids),
        ...reminderChanges(records, id, [], before),
      ];
      await records.write(written);
      return changed(records, id, { written, notes: [repeatNote(rule)] });
    },
  }),

  tool({
    ...changes,
    name: 'update_task',
    title: 'Change a task',
    description:
      'Changes the given fields of a task and leaves the others. null clears a field; without a due date there is no time and no repeat either. ' +
      '`tags` and `reminders_minutes_before` replace the ones there are. Use complete_task to finish a task.',
    input: z.strictObject({
      task_id: taskId,
      title: title.optional(),
      notes: notes.nullable().optional(),
      due_date: dueDate.nullable().optional(),
      due_time: dueTime.nullable().optional(),
      repeat: repeat.nullable().optional(),
      priority: priority.optional(),
      category_id: categoryId.nullable().optional(),
      tags: tagNames.nullable().optional(),
      reminders_minutes_before: reminders.nullable().optional(),
    }),
    run: async (records, { task_id: id, ...input }) => {
      const record = await taskRecord(records, id);
      if (Object.values(input).every((value) => value === undefined)) {
        throw new ToolError('Nothing to change: give at least one field besides task_id.');
      }
      const task = toTask(record);
      if (input.repeat && task.done) {
        throw new ToolError('This task is finished, so it cannot repeat. Use reopen_task first.');
      }
      const date =
        input.due_date === undefined || input.due_date === null
          ? input.due_date
          : checkDate(input.due_date);
      const newDate = date === undefined ? task.dueDate : date;
      const time =
        input.due_time === undefined || input.due_time === null
          ? input.due_time
          : checkTime(input.due_time);
      if (newDate === null && typeof time === 'number') throw needsDate('due_time');
      if (newDate === null && input.reminders_minutes_before?.length) {
        throw needsDate('reminders_minutes_before');
      }
      if (newDate === null && input.repeat) throw needsDate('repeat');
      const oldRule = parseRule(task.recurrenceRule);
      const newRule =
        newDate === null || input.repeat === null
          ? null
          : input.repeat
            ? checkRepeat(input.repeat, newDate)
            : // Moved: the series goes on from the new date, as in the app.
              oldRule && newDate !== task.dueDate
              ? formatRule(withStart(oldRule, newDate))
              : task.recurrenceRule;
      const newTime = newDate === null ? null : time === undefined ? task.dueTimeMinutes : time;

      const fields: Record<string, unknown> = {
        ...(input.title === undefined ? {} : { title: cleanName(input.title) }),
        ...(input.notes === undefined ? {} : { notes: input.notes ?? '' }),
        ...(input.priority === undefined ? {} : { priority: input.priority }),
        ...(input.category_id === undefined
          ? {}
          : {
              categoryId:
                input.category_id === null ? null : await checkCategory(records, input.category_id),
            }),
        ...(date === undefined ? {} : { dueDate: newDate }),
        ...(date === undefined && time === undefined ? {} : { dueTimeMinutes: newTime }),
        ...(newRule === task.recurrenceRule ? {} : { recurrenceRule: newRule }),
      };

      const written: RecordChange[] = [];
      if (Object.keys(fields).length > 0) {
        written.push({ type: 'task', record: { ...record, ...fields } });
      }
      if (input.tags !== undefined) {
        const tags = await findOrCreateTags(records, input.tags ?? []);
        const links = await records.ofTasks('taskTag', [id], { deleted: true });
        written.push(...tags.changes, ...tagLinkChanges(records, id, links, tags.ids));
      }
      const existing = await records.ofTasks('reminder', [id]);
      if (input.reminders_minutes_before !== undefined) {
        written.push(...reminderChanges(records, id, existing, input.reminders_minutes_before ?? []));
      } else if (task.dueTimeMinutes === null && newTime !== null && existing.length === 0) {
        // The first time a task gets a time, as in the app.
        written.push(...reminderChanges(records, id, [], await defaultReminders(records)));
      }
      await records.write(written);
      const notes = newRule === task.recurrenceRule ? [] : [repeatNote(newRule)];
      return changed(records, id, { written, notes });
    },
  }),

  tool({
    ...changes,
    name: 'complete_task',
    title: 'Complete a task',
    description:
      'Marks a task done, or with `skipped` finished without being done. A repeating task stays as a done one, and its next copy is made: see `next_copy` (null: that was the last one).',
    input: z.strictObject({
      task_id: taskId,
      skipped: z.boolean().optional().describe('Finished, but not done'),
    }),
    run: async (records, { task_id: id, skipped = false }) => {
      const record = await taskRecord(records, id);
      const task = toTask(record);
      if (task.done && task.skipped === skipped) return changed(records, id);
      // A rule that can't be read stays, without a next copy, as in the app.
      const rule = parseRule(task.recurrenceRule);
      const next = rule && (await nextCopy(records, record, rule));
      await records.write([
        {
          type: 'task',
          record: {
            ...record,
            done: true,
            skipped,
            completedAt: new Date(records.now()).toISOString(),
            ...(rule ? { recurrenceRule: null } : {}),
          },
        },
        ...(next?.changes ?? []),
      ]);
      if (!rule) return changed(records, id);
      return changed(records, id, {
        more: { next_copy: next ? copyLine(next.copy) : null },
        notes: [
          next
            ? 'The repeat went on to next_copy, so this finished one shows none.'
            : 'This was the last one of the repeat, so there is no next copy.',
        ],
      });
    },
  }),

  tool({
    ...adds,
    name: 'reopen_task',
    title: 'Reopen a task',
    description:
      'Makes a done or skipped task open again. If completing it made a next copy, that stays (see `next_copy`), and the reopened task no longer repeats.',
    input: z.strictObject({ task_id: taskId }),
    run: async (records, { task_id: id }) => {
      const record = await taskRecord(records, id);
      if (!toTask(record).done) return changed(records, id);
      await records.write([
        { type: 'task', record: { ...record, done: false, skipped: false, completedAt: null } },
      ]);
      const copy = await latestCopy(records, id);
      if (!copy) return changed(records, id);
      if (copy.done) {
        return changed(records, id, {
          notes: ['This task repeated once, but its last copy is finished, so nothing repeats any more.'],
        });
      }
      const repeats = copy.recurrenceRule !== null ? ', and the repeat is on that one' : '';
      return changed(records, id, {
        more: { next_copy: copyLine(copy) },
        notes: [
          `The copy made when this was completed is still there (next_copy)${repeats}. Offer the person to delete the one they do not need.`,
        ],
      });
    },
  }),

  tool({
    ...changes,
    name: 'delete_task',
    title: 'Delete a task',
    description:
      'Deletes one task on every device. restore_task brings it back for 90 days; keep its id for that. To finish a task, use complete_task.',
    input: z.strictObject({ task_id: taskId }),
    run: async (records, { task_id: id }) => {
      const record = await taskRecord(records, id, { deleted: true });
      // Its subtasks and links stay as they are, for restore_task.
      if (!record.deleted) await records.write([tombstone('task', record)]);
      return changed(records, id);
    },
  }),

  tool({
    ...adds,
    name: 'restore_task',
    title: 'Restore a deleted task',
    description: 'Brings back a task deleted in the last 90 days, with its subtasks, tags and reminders.',
    input: z.strictObject({ task_id: idField('The id it had') }),
    run: async (records, { task_id: id }) => {
      const record = await taskRecord(records, id, { deleted: true });
      if (record.deleted) {
        await records.write([{ type: 'task', record: { ...record, deleted: false } }]);
      }
      return changed(records, id);
    },
  }),

  tool({
    ...adds,
    name: 'add_subtasks',
    title: 'Add subtasks',
    description: "Adds steps to the end of a task's checklist.",
    input: z.strictObject({ task_id: taskId, titles: z.array(title).min(1).max(50) }),
    run: async (records, { task_id: id, titles }) => {
      await taskRecord(records, id);
      const existing = await records.ofTasks('subtask', [id], { deleted: true });
      const last = Math.max(-1, ...existing.map((s) => Number(s['sortOrder'] ?? 0)));
      await records.write(newSubtasks(records, id, titles, last + 1));
      return changed(records, id);
    },
  }),

  tool({
    ...changes,
    name: 'update_subtask',
    title: 'Change a subtask',
    description: 'Renames a step of a checklist, or ticks it (done: true) or unticks it.',
    input: z.strictObject({
      subtask_id: idField('From get_task'),
      title: title.optional(),
      done: z.boolean().optional(),
    }),
    run: async (records, { subtask_id: id, title: name, done }) => {
      const { subtask, taskId: parent } = await subtaskRecord(records, id);
      if (name === undefined && done === undefined) {
        throw new ToolError('Nothing to change: give a title or done.');
      }
      await records.write([
        {
          type: 'subtask',
          record: {
            ...subtask,
            ...(name === undefined ? {} : { title: cleanName(name) }),
            ...(done === undefined ? {} : { done }),
          },
        },
      ]);
      return changed(records, parent);
    },
  }),

  tool({
    ...changes,
    name: 'delete_subtask',
    title: 'Delete a subtask',
    description: "Removes a step from a task's checklist.",
    input: z.strictObject({ subtask_id: idField('From get_task') }),
    run: async (records, { subtask_id: id }) => {
      const { subtask, taskId: parent } = await subtaskRecord(records, id);
      await records.write([tombstone('subtask', subtask)]);
      return changed(records, parent);
    },
  }),

  tool({
    ...adds,
    name: 'create_category',
    title: 'Add a category',
    description: 'Adds a category for tasks. Look at list_categories_and_tags first.',
    input: z.strictObject({
      name: z.string().min(1).max(100),
      color: z.enum(colorNames).optional().describe('Default: red'),
    }),
    run: async (records, input) => {
      const name = cleanName(input.name, 'name');
      const same = (await namesOf(records, 'category')).find(
        (category) => category.name.toLowerCase() === name.toLowerCase(),
      );
      if (same) throw new ToolError(`There is already a category "${same.name}" (id ${same.id}).`);
      const color = input.color ?? 'red';
      const id = newId(records.now());
      await records.write([
        { type: 'category', record: { id, name, colorValue: colors[color], deleted: false } },
      ]);
      return { id, name, color };
    },
  }),
];
