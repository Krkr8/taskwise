import { readFileSync } from 'node:fs';

import { describe, expect, it } from 'vitest';

import { atLocalTime, localTime, timeText } from '../src/mcp/dates.js';
import { toTask } from '../src/mcp/tasks.js';
import { planTask, reminderText, styleOf } from '../src/push/plan.js';
import type { SyncRecord } from '../src/sync/records.js';

/** Written by the app's rules; see shared/test/push_plan_fixtures_test.dart. */
const fixtures = JSON.parse(
  readFileSync(new URL('../../shared/test/fixtures/push_plan.json', import.meta.url), 'utf8'),
) as {
  plans: {
    name: string;
    now: string;
    allDayMinutes: number;
    task: SyncRecord;
    reminders: SyncRecord[];
    plan: { key: string; fireAt: string; occurrence: string }[];
  }[];
  texts: { task: SyncRecord; occurrence: string; fireAt: string; text: Record<string, string> }[];
};

/** "2026-10-20T08:00" on the clocks of [zone]. */
function instant(text: string, zone: string): number {
  const [date, time] = text.split('T') as [string, string];
  const [hours, minutes] = time.split(':').map(Number) as [number, number];
  return atLocalTime(date, hours * 60 + minutes, zone);
}

function clock(ms: number, zone: string): string {
  const { date, minutes } = localTime(ms, zone);
  return `${date}T${timeText(minutes)}`;
}

// Clocks change during these 60 days in the last two.
const zones = ['Asia/Baghdad', 'UTC', 'America/New_York', 'Europe/London'];

describe("the server's reminder plan is the app's", () => {
  it.each(fixtures.plans)('$name', ({ now, allDayMinutes, task, reminders, plan }) => {
    for (const zone of zones) {
      const records = reminders.map((r) =>
        typeof r['absoluteAt'] === 'string'
          ? { ...r, absoluteAt: new Date(instant(r['absoluteAt'], zone)).toISOString() }
          : r,
      );
      const made = planTask(toTask(task), records, { now: instant(now, zone), zone, allDayMinutes });
      expect(
        made.map(({ key, fireAt, occurrence }) => ({ key, fireAt: clock(fireAt, zone), occurrence })),
        zone,
      ).toEqual(plan);
    }
  });

  it.each(fixtures.texts)('due $occurrence, shown $fireAt', ({ task, occurrence, fireAt, text }) => {
    const planned = { key: '1', occurrence, fireAt: instant(fireAt, 'Asia/Baghdad') };
    const written = Object.fromEntries(
      Object.keys(text).map((name) => {
        const style = { arabic: name.startsWith('ar'), hours24: name.endsWith('h24') };
        return [name, reminderText(style, toTask(task), planned, 'Asia/Baghdad')];
      }),
    );
    expect(written).toEqual(text);
  });

  it('writes like the reminders an app planned', () => {
    const bodies = (name: string) => [fixtures.texts[3]!.text[name]!, fixtures.texts[0]!.text[name]!];
    expect(styleOf(bodies('en h12'), 'x')).toEqual({ arabic: false, hours24: false });
    expect(styleOf(bodies('en h24'), 'x')).toEqual({ arabic: false, hours24: true });
    expect(styleOf(bodies('ar h12'), 'x')).toEqual({ arabic: true, hours24: false });
    expect(styleOf(bodies('ar h24'), 'x')).toEqual({ arabic: true, hours24: true });
    expect(styleOf([], 'Pay rent')).toEqual({ arabic: false, hours24: false });
    expect(styleOf([], 'دفع الإيجار')).toEqual({ arabic: true, hours24: false });
  });
});
