import { daysBetween, isDate, isoDate, weekdayNames, weekdayOf } from './dates.js';

/**
 * Repeat rules, as in shared/lib/src/logic/recurrence.dart: a small subset of
 * RFC 5545, kept in a task as text like
 * `DTSTART=20261020;FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE;COUNT=10`.
 *
 * Both sides are checked against shared/test/fixtures/recurrence.json. Change
 * one only together with the other.
 */

export const frequencies = ['daily', 'weekly', 'monthly', 'yearly'] as const;
export type Frequency = (typeof frequencies)[number];

/** "The [n]th [weekday] of the month": n is 1 to 4, or -1 for the last one. */
export interface NthWeekday {
  readonly n: number;
  /** ISO weekday: 1 (Monday) to 7 (Sunday). */
  readonly weekday: number;
}

export interface Rule {
  readonly frequency: Frequency;
  /** First possible date; the interval and the count are measured from it. */
  readonly start: string;
  readonly interval: number;
  /** Weekly only, in order. Empty: the weekday of [start]. */
  readonly weekdays: readonly number[];
  /** Monthly only. Null, with no [nthWeekday] either: the day of [start]. */
  readonly monthDay: number | null;
  readonly nthWeekday: NthWeekday | null;
  /** The last allowed date. */
  readonly until: string | null;
  /** How many dates there are in all, from [start]. */
  readonly count: number | null;
}

const keys = ['DTSTART', 'FREQ', 'INTERVAL', 'BYDAY', 'BYMONTHDAY', 'UNTIL', 'COUNT'];
const dayCodes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

/** Reads a rule; undefined if the app couldn't read it either. */
export function parseRule(text: string | null): Rule | undefined {
  if (text === null) return undefined;
  const fields = new Map<string, string>();
  for (const part of text.replace(/^RRULE:/, '').split(';')) {
    const eq = part.indexOf('=');
    if (eq <= 0 || !keys.includes(part.slice(0, eq))) return undefined;
    fields.set(part.slice(0, eq), part.slice(eq + 1));
  }

  /** NaN if it isn't a number, null if it isn't there. */
  const number = (key: string): number | null => {
    const value = fields.get(key);
    if (value === undefined) return null;
    return /^[+-]?\d+$/.test(value) && Number.isSafeInteger(Number(value)) ? Number(value) : NaN;
  };
  /** Empty if it isn't a date, null if it isn't there. */
  const date = (key: string): string | null => {
    const value = fields.get(key);
    if (value === undefined) return null;
    const [, year, month, day] = /^(\d{4})(\d{2})(\d{2})$/.exec(value) ?? [];
    const iso = `${year}-${month}-${day}`;
    return isDate(iso) ? iso : '';
  };

  const frequency = frequencies.find((f) => f.toUpperCase() === fields.get('FREQ'));
  const start = date('DTSTART');
  const until = date('UNTIL');
  const interval = number('INTERVAL') ?? 1;
  const count = number('COUNT');
  const monthDay = number('BYMONTHDAY');
  if (!frequency || !start || until === '') return undefined;
  if (!(interval >= 1) || (count !== null && !(count >= 1))) return undefined;
  if (count !== null && until !== null) return undefined;
  if (monthDay !== null && !(frequency === 'monthly' && monthDay >= 1 && monthDay <= 31)) {
    return undefined;
  }

  const weekdays = new Set<number>();
  let nthWeekday: NthWeekday | null = null;
  const byDay = fields.get('BYDAY');
  if (byDay !== undefined) {
    const items = byDay.split(',');
    for (const item of items) {
      const match = /^([+-]?\d)?([A-Z]{2})$/.exec(item);
      const weekday = dayCodes.indexOf(match?.[2] ?? '') + 1;
      if (weekday === 0) return undefined;
      if (match![1] === undefined) {
        if (frequency !== 'weekly') return undefined;
        weekdays.add(weekday);
      } else {
        const n = Number(match![1]);
        if (frequency !== 'monthly' || items.length > 1 || monthDay !== null) return undefined;
        if (n !== -1 && (n < 1 || n > 4)) return undefined;
        nthWeekday = { n, weekday };
      }
    }
  }
  return {
    frequency,
    start,
    interval,
    weekdays: [...weekdays].sort(),
    monthDay,
    nthWeekday,
    until,
    count,
  };
}

/** The text the app would store for this rule. */
export function formatRule(rule: Rule): string {
  const compact = (date: string) => date.replaceAll('-', '');
  const { weekdays, nthWeekday: nth } = rule;
  return [
    `DTSTART=${compact(rule.start)}`,
    `FREQ=${rule.frequency.toUpperCase()}`,
    ...(rule.interval === 1 ? [] : [`INTERVAL=${rule.interval}`]),
    ...(weekdays.length ? [`BYDAY=${weekdays.map((w) => dayCodes[w - 1]).join(',')}`] : []),
    ...(nth ? [`BYDAY=${nth.n}${dayCodes[nth.weekday - 1]}`] : []),
    ...(rule.monthDay === null ? [] : [`BYMONTHDAY=${rule.monthDay}`]),
    ...(rule.until === null ? [] : [`UNTIL=${compact(rule.until)}`]),
    ...(rule.count === null ? [] : [`COUNT=${rule.count}`]),
  ].join(';');
}

/** The same rule from another date on; a count starts over. */
export const withStart = (rule: Rule, start: string): Rule => ({ ...rule, start });

/** The first date of the series after [date], or null if it has ended by then. */
export function nextAfter(rule: Rule, date: string): string | null {
  // Without a count the periods before [date] can be skipped.
  const skip = rule.count === null && date > rule.start;
  let seen = 0;
  for (let period = skip ? Math.max(0, periodOf(rule, date) - 1) : 0; ; period++) {
    for (const candidate of datesOf(rule, period)) {
      if (candidate === null) return null;
      if (candidate < rule.start) continue;
      if (rule.until !== null && candidate > rule.until) return null;
      if (candidate > date) return candidate;
      if (++seen === rule.count) return null;
    }
  }
}

/** The first date of the series, or null if it ends before it has one. */
export const firstDate = (rule: Rule): string | null => nextAfter(rule, '');

/**
 * The date of the copy that follows a completed task (`_spawnNext` in the
 * app): the first one after the due date that isn't in the past, so a daily
 * task from last month doesn't come back once for every day.
 */
export function nextCopyDate(rule: Rule, dueDate: string | null, today: string): string | null {
  const yesterday = plusDays(today, -1)!;
  return nextAfter(rule, dueDate === null || dueDate < yesterday ? yesterday : dueDate);
}

/** Days later, or null past the year 9999, where dates as text end. */
function plusDays(date: string, days: number): string | null {
  const ms = Date.parse(`${date}T00:00:00.000Z`) + days * 86_400_000;
  return ms > Date.parse('9999-12-31T00:00:00.000Z') ? null : new Date(ms).toISOString().slice(0, 10);
}

const yearOf = (date: string) => Number(date.slice(0, 4));
const monthOf = (date: string) => Number(date.slice(5, 7));
const dayOf = (date: string) => Number(date.slice(8, 10));

/** Weeks are counted from Monday to Sunday. */
const daysIntoWeek = (date: string) => weekdayOf(date) - 1;

/** The period [date] is in. */
function periodOf({ frequency, start, interval }: Rule, date: string): number {
  const years = yearOf(date) - yearOf(start);
  const periods = {
    daily: () => daysBetween(start, date),
    weekly: () => (daysBetween(start, date) - daysIntoWeek(date) + daysIntoWeek(start)) / 7,
    monthly: () => years * 12 + monthOf(date) - monthOf(start),
    yearly: () => years,
  }[frequency]();
  return Math.floor(periods / interval);
}

/** The dates of one period, in order; null where the calendar ends. */
function datesOf(rule: Rule, period: number): (string | null)[] {
  const { frequency, start } = rule;
  const step = period * rule.interval;
  switch (frequency) {
    case 'daily':
      return [plusDays(start, step)];
    case 'weekly': {
      const days = rule.weekdays.length ? rule.weekdays : [weekdayOf(start)];
      return days.map((day) => plusDays(start, step * 7 - daysIntoWeek(start) + day - 1));
    }
    case 'monthly': {
      const months = monthOf(start) - 1 + step;
      const year = yearOf(start) + Math.floor(months / 12);
      const month = (months % 12) + 1;
      if (year > 9999) return [null];
      return [
        rule.nthWeekday
          ? nthWeekdayOf(year, month, rule.nthWeekday)
          : clamped(year, month, rule.monthDay ?? dayOf(start)),
      ];
    }
    case 'yearly': {
      const year = yearOf(start) + step;
      return [year > 9999 ? null : clamped(year, monthOf(start), dayOf(start))];
    }
  }
}

/** Day 31 of a shorter month is its last day, and so is February 29. */
function clamped(year: number, month: number, day: number): string {
  while (!isDate(isoDate(year, month, day))) day--;
  return isoDate(year, month, day);
}

function nthWeekdayOf(year: number, month: number, { n, weekday }: NthWeekday): string {
  if (n === -1) {
    const last = clamped(year, month, 31);
    return isoDate(year, month, dayOf(last) - ((weekdayOf(last) - weekday + 7) % 7));
  }
  const first = weekdayOf(isoDate(year, month, 1));
  return isoDate(year, month, 1 + ((weekday - first + 7) % 7) + (n - 1) * 7);
}

/** A rule the way the tools take it and show it. */
export interface Repeat {
  readonly frequency: Frequency;
  readonly interval?: number | undefined;
  readonly weekdays?: readonly (typeof weekdayNames)[number][] | undefined;
  readonly month_day?: number | undefined;
  readonly nth_weekday?: { n: number; weekday: (typeof weekdayNames)[number] } | undefined;
  readonly until?: string | undefined;
  readonly count?: number | undefined;
}

export function describeRule(rule: Rule): Repeat {
  const name = (weekday: number) => weekdayNames[weekday - 1]!;
  const { weekdays, monthDay, nthWeekday: nth, until, count } = rule;
  return {
    frequency: rule.frequency,
    ...(rule.interval === 1 ? {} : { interval: rule.interval }),
    ...(weekdays.length ? { weekdays: weekdays.map(name) } : {}),
    ...(monthDay === null ? {} : { month_day: monthDay }),
    ...(nth ? { nth_weekday: { n: nth.n, weekday: name(nth.weekday) } } : {}),
    ...(until === null ? {} : { until }),
    ...(count === null ? {} : { count }),
  };
}
