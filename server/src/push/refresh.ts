import type { Client } from '@libsql/client';

import { DeviceStore } from '../devices.js';
import { log } from '../log.js';
import { AccountRecords } from '../mcp/account_records.js';
import { addDays, isZone, localTime } from '../mcp/dates.js';
import {
  classOccurrences,
  toGradeItem,
  toMark,
  toSemester,
  toSubject,
  type ClassMark,
  type GradeItem,
  type Semester,
  type Subject,
} from '../mcp/lessons.js';
import { toItem, type Item } from '../mcp/lists.js';
import { formatRule, nextAfter, parseRule } from '../mcp/recurrence.js';
import { toTask, type Task } from '../mcp/tasks.js';
import type { SyncRecord } from '../sync/records.js';
import { planTask, reminderText, styleOf, type TextStyle } from './plan.js';
import { queueDueItems, type PushScheduler } from './schedule.js';
import { plannedBodies, plannedTaskIds, replacePlan } from './store.js';

/** What was changed, by id. */
export interface Changed {
  readonly tasks?: Iterable<string>;
  /** Items of the Lists tab. */
  readonly items?: Iterable<string>;
  readonly semesters?: Iterable<string>;
  /** Also those of a class mark. */
  readonly subjects?: Iterable<string>;
  readonly gradeItems?: Iterable<string>;
}

/** Something to plan for a device: a task, or what stands for one. */
interface Source {
  readonly task: Task;
  readonly reminders: readonly SyncRecord[];
  readonly title: (style: TextStyle) => string;
  /** The dates that don't ring (cancelled classes). */
  readonly skip?: ReadonlySet<string>;
}

/**
 * Plans the reminders of what the server changed itself, for every browser
 * of the account that gets them. The apps do this for their own changes, and
 * for these too once they have synced; until then only the server knows them.
 *
 * Not for encrypted accounts, whose records the server can't read. Never
 * throws: the change is stored already.
 */
export async function refreshReminders(
  db: Client,
  scheduler: PushScheduler,
  now: number,
  accountId: number,
  changed: Changed,
): Promise<void> {
  const [taskIds, itemIds] = [[...(changed.tasks ?? [])], [...(changed.items ?? [])]];
  const lessonIds = [changed.semesters, changed.subjects, changed.gradeItems].map((ids) => [
    ...(ids ?? []),
  ]);
  if (taskIds.length + itemIds.length + lessonIds.flat().length === 0) return;
  try {
    const devices = (await new DeviceStore(db, () => now, accountId).list()).filter(
      (d) => d.type === 'web' && d.revokedAt === null && d.pushEnabled,
    );
    if (devices.length === 0) return;
    const records = new AccountRecords(db, accountId, '', () => now);
    const [tasks, reminders, targets, series, lessons] = await Promise.all([
      records.getAll('task', taskIds),
      records.ofTasks('reminder', taskIds),
      records.ofTasks('taskTargetDevice', taskIds),
      seriesWithReminder(records, itemIds),
      readLessons(records, lessonIds),
    ]);
    for (const device of devices) {
      const { timeZone: zone, allDayMinutes } = device;
      // Without these the apps don't plan for it either.
      if (zone === null || !isZone(zone) || allDayMinutes === null) continue;
      const bodies = await plannedBodies(db, device);
      const planned = [
        ...taskIds,
        ...itemIds.map(listTaskId),
        ...lessons.gradeItems.map((item) => examTaskId(item.id)),
        // By what is planned: a class time may be gone from its subject.
        ...(await plannedTaskIds(db, device, lessons.subjects.map((s) => classTaskId(s.id, '')))),
      ];
      const sources: Source[] = [
        ...tasks
          .filter(
            (task) =>
              task['notifyAllDevices'] !== false ||
              targets.some((t) => t['taskId'] === task.id && t['deviceId'] === device.id),
          )
          .map(toTask)
          .map((task) => ({ task, reminders, title: () => task.title })),
        ...series.flatMap((item) => seriesSource(item, localTime(now, zone).date)),
        ...lessonSources(lessons, localTime(now, zone).date),
      ];
      const items = sources.flatMap(({ task, reminders: own, title, skip }) => {
        const style = styleOf(bodies, task.title);
        const plan = planTask(task, own, { now, zone, allDayMinutes });
        return plan.filter(({ occurrence }) => !skip?.has(occurrence)).map((reminder) => ({
          key: reminder.key,
          fireAt: reminder.fireAt,
          taskId: task.id,
          title: title(style),
          body: reminderText(style, task, reminder, zone),
        }));
      });
      await replacePlan(db, device, null, items, planned);
      await queueDueItems(db, scheduler, now, device);
    }
  } catch (error) {
    // Only the kind of error: its message could quote a task.
    log('error', 'push_refresh_failed', {
      account: accountId,
      error: error instanceof Error ? error.name : 'unknown',
    });
  }
}

/** `listTaskId` in shared: what the reminders of a list item have for a task id. */
const listTaskId = (itemId: string): string => `list:${itemId}`;

/** Those of these items that have a reminder for new episodes, on lists that are there. */
async function seriesWithReminder(records: AccountRecords, ids: readonly string[]): Promise<Item[]> {
  const items = (await records.getAll('listItem', ids))
    .map(toItem)
    .filter((item) => !item.deleted && item.schedule?.remind);
  const lists = await records.getAll('list', [...new Set(items.map((item) => item.listId))]);
  return items.filter((item) => lists.some((list) => list.id === item.listId && !list.deleted));
}

/**
 * A series with new episodes, as the task and reminder that the planner
 * understands: `listReminderSources` in shared.
 */
export function seriesSource(item: Item, today: string): Source[] {
  const { schedule } = item;
  const rule = parseRule(schedule?.rule ?? null);
  const next = rule && nextAfter(rule, addDays(today, -1));
  if (!schedule || !next) return [];
  const id = listTaskId(item.id);
  const at = { updatedAt: item.createdAt, deleted: false };
  return [
    {
      task: toTask({
        id,
        title: item.title,
        dueDate: next,
        dueTimeMinutes: schedule.minutes,
        recurrenceRule: schedule.rule,
        ...at,
      }),
      reminders: [{ id: `${id}:r`, taskId: id, kind: 'time', minutesBeforeDue: 0, ...at }],
      // `listsNewEpisode` in the app.
      title: ({ arabic }) =>
        arabic ? `حلقة جديدة: ${item.title}` : `New episode: ${item.title}`,
    },
  ];
}

/** `classTaskId` and `examTaskId` in shared. */
const classTaskId = (subjectId: string, slotId: string): string =>
  `list:class:${subjectId}:${slotId}`;
const examTaskId = (gradeItemId: string): string => `list:exam:${gradeItemId}`;

interface Lessons {
  readonly semesters: readonly Semester[];
  readonly subjects: readonly Subject[];
  readonly marks: readonly ClassMark[];
  readonly gradeItems: readonly GradeItem[];
}

/**
 * The subjects and exams that a change of these semesters, subjects and grade
 * items can move, deleted ones too: a semester's dates move its classes, and
 * a subject's name is in the title of its exams.
 */
async function readLessons(
  records: AccountRecords,
  [semesterIds = [], subjectIds = [], itemIds = []]: readonly (readonly string[])[],
): Promise<Lessons> {
  const deleted = { deleted: true };
  const byId = (all: readonly SyncRecord[]) => [...new Map(all.map((r) => [r.id, r])).values()];
  const changed = byId([
    ...(await records.childrenOf('subject', 'semesterId', semesterIds, deleted)),
    ...(await records.getAll('subject', subjectIds)),
  ]);
  const changedIds = changed.map((s) => s.id);
  const gradeItems = byId([
    ...(await records.childrenOf('gradeItem', 'subjectId', changedIds, deleted)),
    ...(await records.getAll('gradeItem', itemIds)),
  ]).map(toGradeItem);
  // The exams' own subjects, for their names.
  const others = gradeItems.map((item) => item.subjectId).filter((id) => !changedIds.includes(id));
  const subjects = [...changed, ...(await records.getAll('subject', [...new Set(others)]))].map(
    toSubject,
  );
  const [semesters, marks] = await Promise.all([
    records.getAll('semester', [...new Set(subjects.map((s) => s.semesterId))]),
    records.childrenOf('classMark', 'subjectId', subjects.map((s) => s.id)),
  ]);
  return { semesters: semesters.map(toSemester), subjects, marks: marks.map(toMark), gradeItems };
}

/**
 * Classes and exams with a reminder, as tasks and reminders that the planner
 * understands: `lessonReminderSources` in shared.
 */
export function lessonSources(
  { semesters, subjects, marks, gradeItems }: Lessons,
  today: string,
): Source[] {
  const live = subjects.flatMap((subject) => {
    const semester = semesters.find((s) => s.id === subject.semesterId);
    return subject.deleted || !semester || semester.deleted ? [] : [{ subject, semester }];
  });
  const source = (
    id: string,
    title: string,
    before: number,
    due: { dueDate: string; dueTimeMinutes: number | null; recurrenceRule?: string },
  ): Source => {
    const at = { updatedAt: new Date(0).toISOString(), deleted: false };
    return {
      task: toTask({ id, title, ...due, ...at }),
      reminders: [{ id: `${id}:r`, taskId: id, kind: 'time', minutesBeforeDue: before, ...at }],
      title: () => title,
    };
  };
  const classes = live.flatMap(({ subject, semester }) =>
    subject.remindMinutes === null || semester.end < today
      ? []
      : subject.classTimes.flatMap((slot) => {
          const next = classOccurrences({ classTimes: [slot] }, semester, { from: today })[0];
          if (!next) return [];
          const room = slot.room?.trim();
          const rule = formatRule({
            frequency: 'weekly',
            start: next.date,
            interval: 1,
            weekdays: [slot.weekday],
            monthDay: null,
            nthWeekday: null,
            until: semester.end,
            count: null,
          });
          return [
            {
              // `lessonsClassTitle` in the app, the same in both languages.
              ...source(
                classTaskId(subject.id, slot.id),
                room ? `${subject.name} · ${room}` : subject.name,
                subject.remindMinutes!,
                { dueDate: next.date, dueTimeMinutes: slot.start, recurrenceRule: rule },
              ),
              skip: new Set(
                marks
                  .filter(
                    (mark) =>
                      mark.state === 'cancelled' &&
                      mark.subjectId === subject.id &&
                      mark.slotId === slot.id,
                  )
                  .map((mark) => mark.date),
              ),
            },
          ];
        }),
  );
  const exams = gradeItems.flatMap((item) => {
    const subject = live.find((one) => one.subject.id === item.subjectId)?.subject;
    return item.deleted || !subject || item.date === null || item.remindMinutes === null
      ? []
      : [
          // `lessonsExamTitle` in the app.
          source(examTaskId(item.id), `${item.name}: ${subject.name}`, item.remindMinutes, {
            dueDate: item.date,
            dueTimeMinutes: item.timeMinutes,
          }),
        ];
  });
  return [...classes, ...exams];
}
