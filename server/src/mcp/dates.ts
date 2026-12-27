/**
 * Calendar dates as `YYYY-MM-DD` text, like `LocalDate` in shared: no time
 * and no zone, so adding days is exact and comparing the text compares the
 * dates. Plus the few places where a time zone matters.
 */

const dayMs = 24 * 60 * 60 * 1000;

const utc = (date: string) => Date.parse(`${date}T00:00:00.000Z`);

export const isoDate = (year: number, month: number, day: number): string =>
  `${String(year).padStart(4, '0')}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`;

/** Whether [text] is a date that exists (2026-02-30 doesn't). */
export function isDate(text: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(text)) return false;
  const ms = utc(text);
  return !Number.isNaN(ms) && new Date(ms).toISOString().startsWith(text);
}

export const addDays = (date: string, days: number): string =>
  new Date(utc(date) + days * dayMs).toISOString().slice(0, 10);

/** Whole days from [from] to [to]. */
export const daysBetween = (from: string, to: string): number =>
  Math.round((utc(to) - utc(from)) / dayMs);

/** ISO weekday: 1 (Monday) to 7 (Sunday). */
export const weekdayOf = (date: string): number => new Date(utc(date)).getUTCDay() || 7;

export const weekdayNames = [
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
  'sunday',
] as const;

export const timeText = (minutes: number): string =>
  `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`;

/** Minutes after midnight in `HH:MM`. */
export const minutesOf = (time: string): number =>
  Number(time.slice(0, 2)) * 60 + Number(time.slice(3, 5));

export function isZone(name: string): boolean {
  try {
    new Intl.DateTimeFormat('en-US', { timeZone: name });
    return true;
  } catch {
    return false;
  }
}

/** The date and the minutes after midnight that clocks in [zone] show at [ms]. */
export function localTime(ms: number, zone: string): { date: string; minutes: number } {
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat('en-US', {
      timeZone: zone,
      calendar: 'gregory',
      numberingSystem: 'latn',
      hourCycle: 'h23',
      year: 'numeric',
      month: 'numeric',
      day: 'numeric',
      hour: 'numeric',
      minute: 'numeric',
    })
      .formatToParts(ms)
      .map(({ type, value }) => [type, Number(value)]),
  );
  return {
    date: isoDate(parts['year']!, parts['month']!, parts['day']!),
    minutes: parts['hour']! * 60 + parts['minute']!,
  };
}

/**
 * [days] later at the same time on the clocks in [zone], to the minute, like
 * `_shiftDays` in the app. Around a clock change it counts with the offset
 * from before it, so a time that is skipped moves on by an hour and of one
 * that comes twice it is the first.
 */
export const shiftDays = (ms: number, days: number, zone: string): number =>
  whenClocksShow(onClock(ms, zone) + days * dayMs, zone);

/**
 * When clocks in [zone] show [minutes] after midnight on [date]; fewer than 0
 * or more than a day's are on another date, like `DateTime` in Dart does it.
 */
export const atLocalTime = (date: string, minutes: number, zone: string): number =>
  whenClocksShow(utc(date) + minutes * 60_000, zone);

/** What clocks in [zone] show at [ms], to the minute, as if it were UTC. */
function onClock(ms: number, zone: string): number {
  const { date, minutes } = localTime(ms, zone);
  return utc(date) + minutes * 60_000;
}

/** The reverse of [onClock]; [shiftDays] says what happens around a clock change. */
function whenClocksShow(wanted: number, zone: string): number {
  const atOffsetOf = (at: number) => wanted - (onClock(at, zone) - Math.floor(at / 60_000) * 60_000);
  const before = atOffsetOf(wanted - dayMs);
  const after = atOffsetOf(wanted + dayMs);
  return onClock(before, zone) !== wanted && onClock(after, zone) === wanted ? after : before;
}
