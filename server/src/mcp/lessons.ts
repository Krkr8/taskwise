import type { SyncRecord } from '../sync/records.js';
import { ToolError, type AccountRecords } from './account_records.js';
import { addDays, timeText, weekdayNames, weekdayOf } from './dates.js';
import { derivedId } from './ids.js';

/**
 * Semesters as the connector sees them. The app's rules live in Dart
 * (`LessonRepository` in the app, `lessons.dart` in shared); what is needed
 * of them is mirrored here and checked against
 * shared/test/fixtures/lessons.json.
 */

const text = (record: object, name: string): string => {
  const value = (record as Record<string, unknown>)[name];
  return typeof value === 'string' ? value : '';
};
const number = (record: object, name: string): number | null => {
  const value = (record as Record<string, unknown>)[name];
  return typeof value === 'number' ? value : null;
};

// ------------------------------------------------------------ grading

export const gradingSystems = ['custom', 'bologna', 'semester'] as const;
export type GradingSystem = (typeof gradingSystems)[number];

export interface GradeBand {
  readonly label: string;
  /** From this percentage up. */
  readonly min: number;
}
export interface GradingScale {
  readonly system: GradingSystem;
  /** Percent needed to pass. */
  readonly passMark: number;
  readonly bands: readonly GradeBand[];
}

const bands = (given: Record<string, number>): GradeBand[] =>
  Object.entries(given).map(([label, min]) => ({ label, min }));

/** `GradingScale.preset` in shared. */
const presets: Readonly<Record<GradingSystem, GradingScale>> = {
  custom: { system: 'custom', passMark: 50, bands: [] },
  bologna: {
    system: 'bologna',
    passMark: 50,
    bands: bands({ A: 90, B: 80, C: 70, D: 60, E: 50, FX: 45, F: 0 }),
  },
  semester: {
    system: 'semester',
    passMark: 50,
    bands: bands({ excellent: 90, veryGood: 80, good: 70, fair: 60, pass: 50, fail: 0 }),
  },
};

const isObject = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value);
const systemOf = (value: unknown, otherwise: GradingSystem): GradingSystem =>
  gradingSystems.find((system) => system === value) ?? otherwise;

/** Reads a stored scale with the same fallbacks as `GradingScale.fromJson`. */
export function toScale(value: unknown): GradingScale {
  if (!isObject(value)) return presets.custom;
  const list = Array.isArray(value['bands']) ? value['bands'].filter(isObject) : [];
  return {
    system: systemOf(value['system'], 'custom'),
    passMark: number(value, 'passMark') ?? 50,
    bands: list.map((band) => ({ label: text(band, 'label'), min: number(band, 'min') ?? 0 })),
  };
}

/** `GradingScale.bandFor`: the highest band that [percent] reaches. */
export const bandFor = (scale: GradingScale, percent: number): GradeBand | undefined =>
  scale.bands
    .filter((band) => percent >= band.min)
    .reduce<GradeBand | undefined>((best, band) => (!best || band.min > best.min ? band : best), undefined);

/** What new semesters and subjects start with: the person's own defaults (`LessonDefaults`). */
export async function lessonDefaults(records: AccountRecords) {
  let stored: unknown;
  try {
    stored = JSON.parse((await records.setting('lesson_defaults')) ?? '');
  } catch {
    stored = undefined;
  }
  const own = isObject(stored) ? stored : {};
  const scales = isObject(own['scales']) ? own['scales'] : {};
  return {
    // A system that isn't known is `custom`; without one it is `semester`.
    system: 'system' in own ? systemOf(own['system'], 'custom') : ('semester' as const),
    scaleFor: (system: GradingSystem): GradingScale =>
      isObject(scales[system]) ? toScale(scales[system]) : presets[system],
    absenceLimit: number(own, 'absenceLimit') ?? 15,
    remindMinutes: number(own, 'remindMinutes'),
  };
}

// ------------------------------------------------------------ records

export interface Semester {
  readonly id: string;
  readonly name: string;
  /** First and last day of classes. */
  readonly start: string;
  readonly end: string;
  readonly totalCredits: number | null;
  readonly grading: GradingScale;
  readonly sortOrder: number;
  readonly deleted: boolean;
}

export const toSemester = (record: SyncRecord): Semester => ({
  id: record.id,
  name: text(record, 'name'),
  start: text(record, 'start'),
  end: text(record, 'end'),
  totalCredits: number(record, 'totalCredits'),
  grading: toScale(record['grading']),
  sortOrder: number(record, 'sortOrder') ?? 0,
  deleted: record.deleted,
});

export interface ClassTime {
  readonly id: string;
  /** 1 (Monday) to 7. */
  readonly weekday: number;
  /** Minutes after midnight. */
  readonly start: number;
  readonly end: number;
  readonly room: string | null;
}

export interface Subject {
  readonly id: string;
  readonly semesterId: string;
  readonly name: string;
  readonly credits: number;
  readonly classTimes: readonly ClassTime[];
  /** Percent of the classes that may be missed. */
  readonly absenceLimit: number;
  readonly remindMinutes: number | null;
  readonly notes: string;
  readonly sortOrder: number;
  readonly deleted: boolean;
}

export const toSubject = (record: SyncRecord): Subject => ({
  id: record.id,
  semesterId: text(record, 'semesterId'),
  name: text(record, 'name'),
  credits: number(record, 'credits') ?? 0,
  classTimes: (Array.isArray(record['classTimes']) ? record['classTimes'] : [])
    .filter(isObject)
    .map((slot) => ({
      id: text(slot, 'id'),
      weekday: number(slot, 'weekday') ?? 0,
      start: number(slot, 'start') ?? 0,
      end: number(slot, 'end') ?? 0,
      room: text(slot, 'room') || null,
    })),
  absenceLimit: number(record, 'absenceLimit') ?? 15,
  remindMinutes: number(record, 'remindMinutes'),
  notes: text(record, 'notes'),
  sortOrder: number(record, 'sortOrder') ?? 0,
  deleted: record.deleted,
});

export const markStates = ['attended', 'absent', 'cancelled'] as const;
export type MarkState = (typeof markStates)[number];

export interface ClassMark {
  readonly subjectId: string;
  readonly date: string;
  /** The id of the class time. */
  readonly slotId: string;
  readonly state: MarkState;
}

export const toMark = (record: SyncRecord): ClassMark => ({
  subjectId: text(record, 'subjectId'),
  date: text(record, 'date'),
  slotId: text(record, 'slotId'),
  state: markStates.find((state) => state === record['state']) ?? 'attended',
});

export const gradeKinds = ['quiz', 'midterm', 'final', 'assignment', 'other'] as const;

export interface GradeItem {
  readonly id: string;
  readonly subjectId: string;
  readonly name: string;
  readonly kind: (typeof gradeKinds)[number];
  /** Null until graded. */
  readonly score: number | null;
  readonly fullMark: number;
  /** The exam's day, and its time (null: all day). */
  readonly date: string | null;
  readonly timeMinutes: number | null;
  readonly remindMinutes: number | null;
  readonly sortOrder: number;
  readonly deleted: boolean;
}

export const toGradeItem = (record: SyncRecord): GradeItem => ({
  id: record.id,
  subjectId: text(record, 'subjectId'),
  name: text(record, 'name'),
  kind: gradeKinds.find((kind) => kind === record['kind']) ?? 'other',
  score: number(record, 'score'),
  fullMark: number(record, 'fullMark') ?? 0,
  date: text(record, 'date') || null,
  timeMinutes: number(record, 'timeMinutes'),
  remindMinutes: number(record, 'remindMinutes'),
  sortOrder: number(record, 'sortOrder') ?? 0,
  deleted: record.deleted,
});

/** The id of the mark of one class (`LessonRepository.markId`). */
export const markId = (subjectId: string, date: string, slotId: string): string =>
  derivedId(`mark/${subjectId}/${date}/${slotId}`);

export const bySortOrder = (a: { sortOrder: number; id: string }, b: { sortOrder: number; id: string }) =>
  a.sortOrder - b.sortOrder || (a.id < b.id ? -1 : 1);

export const nextOrder = (all: readonly { sortOrder: number }[]): number =>
  Math.max(-1, ...all.map((one) => one.sortOrder)) + 1;

// ------------------------------------------------------------ the maths

export interface ClassOccurrence {
  readonly date: string;
  readonly slot: ClassTime;
}

type Classes = Pick<Subject, 'classTimes'>;
type Dates = Pick<Semester, 'start' | 'end'>;

/** `classOccurrences` in shared: every class between [from] and [to], by date, then start time. */
export function classOccurrences(
  subject: Classes,
  semester: Dates,
  { from = semester.start, to = semester.end } = {},
): ClassOccurrence[] {
  const first = from < semester.start ? semester.start : from;
  const last = to > semester.end ? semester.end : to;
  const out: ClassOccurrence[] = [];
  for (const slot of subject.classTimes) {
    if (slot.weekday < 1 || slot.weekday > 7) continue;
    let date = addDays(first, (slot.weekday - weekdayOf(first) + 7) % 7);
    for (; date <= last; date = addDays(date, 7)) out.push({ date, slot });
  }
  return out.sort((a, b) => (a.date < b.date ? -1 : a.date > b.date ? 1 : a.slot.start - b.slot.start));
}

/** `absences` in shared: `warn` from 80% of the limit, `over` at the limit. */
export function absences(
  subject: Classes & Pick<Subject, 'absenceLimit'>,
  semester: Dates,
  marks: readonly ClassMark[],
) {
  const classes = new Set(
    classOccurrences(subject, semester).map(({ date, slot }) => `${date}/${slot.id}`),
  );
  const counted = marks.filter((mark) => classes.has(`${mark.date}/${mark.slotId}`));
  const count = (state: MarkState) => counted.filter((mark) => mark.state === state).length;
  const absent = count('absent');
  const total = Math.max(classes.size - count('cancelled'), 0);
  const percent = total === 0 ? null : (absent * 100) / total;
  const limit = subject.absenceLimit;
  const level =
    percent === null || absent === 0
      ? 'ok'
      : percent >= limit
        ? 'over'
        : percent >= limit * 0.8
          ? 'warn'
          : 'ok';
  return {
    absent,
    attended: count('attended'),
    total,
    percent,
    level,
    /** Marks of a class that isn't there any more: not counted. */
    other: marks.length - counted.length,
  } as const;
}

type Marked = Pick<GradeItem, 'score' | 'fullMark'>;

/** What was scored, out of what: of the graded items, and of all of them. */
function sums(items: readonly Marked[]) {
  let [scored, gradedFull, full] = [0, 0, 0];
  for (const { score, fullMark } of items) {
    if (fullMark <= 0) continue;
    full += fullMark;
    if (score === null) continue;
    scored += Math.min(Math.max(score, 0), fullMark);
    gradedFull += fullMark;
  }
  return { scored, gradedFull, full };
}

export interface SubjectGrade {
  readonly percent: number;
  readonly band: string | undefined;
  readonly passed: boolean;
  readonly scored: number;
  /** The full marks of every item, graded or not. */
  readonly full: number;
}

/** `subjectGrade` in shared: the grade so far; undefined when nothing is graded. */
export function subjectGrade(
  items: readonly Marked[],
  scale: GradingScale,
): SubjectGrade | undefined {
  const { scored, gradedFull, full } = sums(items);
  if (gradedFull === 0) return undefined;
  const percent = (scored * 100) / gradedFull;
  return {
    percent,
    band: bandFor(scale, percent)?.label,
    passed: percent >= scale.passMark,
    scored,
    full,
  };
}

/** `average` in shared: of the graded subjects, weighed by their credits if any has some. */
export function average(
  subjects: readonly { credits: number; percent: number | undefined }[],
): number | undefined {
  const graded = subjects.flatMap(({ credits, percent }) =>
    percent === undefined ? [] : [{ credits: Math.max(credits, 0), percent }],
  );
  if (graded.length === 0) return undefined;
  const credits = graded.reduce((sum, s) => sum + s.credits, 0);
  return credits === 0
    ? graded.reduce((sum, s) => sum + s.percent, 0) / graded.length
    : graded.reduce((sum, s) => sum + s.percent * s.credits, 0) / credits;
}

export type Needed =
  | { readonly result: 'already_there' | 'out_of_reach' }
  | { readonly result: 'points'; readonly points: number; readonly ofRemaining: number };

/** `needed` in shared: what the items not graded yet need for [target] percent of everything. */
export function needed(items: readonly Marked[], target: number): Needed | undefined {
  const { scored, gradedFull, full } = sums(items);
  if (full === 0) return undefined;
  const points = (target * full) / 100 - scored;
  const ofRemaining = full - gradedFull;
  if (points <= 0) return { result: 'already_there' };
  return points > ofRemaining ? { result: 'out_of_reach' } : { result: 'points', points, ofRemaining };
}

// ------------------------------------------------------------ reading

/** The semester with this id; a deleted one only with [deleted]. */
export async function semesterRecord(
  records: AccountRecords,
  id: string,
  { deleted = false } = {},
): Promise<SyncRecord> {
  const record = await records.get('semester', id);
  if (!record) throw new ToolError('No such semester. list_semesters has the ids.');
  if (record.deleted && !deleted) {
    throw new ToolError('This semester is deleted. restore_semester_entry brings it back.');
  }
  return record;
}

/** A subject with its semester; it counts only while that does. */
export async function subjectRecord(
  records: AccountRecords,
  id: string,
  { deleted = false } = {},
): Promise<{ record: SyncRecord; semester: SyncRecord }> {
  const record = await records.get('subject', id);
  const semester = record && (await records.get('semester', text(record, 'semesterId')));
  if (!record || !semester) throw new ToolError('No such subject. list_semesters has the ids.');
  if (record.deleted && !deleted) {
    throw new ToolError('This subject is deleted. restore_semester_entry brings it back.');
  }
  if (semester.deleted && !deleted) {
    throw new ToolError(
      `The semester of this subject is deleted. restore_semester_entry (kind semester, id ${semester.id}) brings it back.`,
    );
  }
  return { record, semester };
}

/** A grade item with its subject and semester. */
export async function gradeItemRecord(
  records: AccountRecords,
  id: string,
  { deleted = false } = {},
) {
  const record = await records.get('gradeItem', id);
  if (!record) throw new ToolError('No such grade item. get_subject has the ids.');
  const { record: subject, semester } = await subjectRecord(records, text(record, 'subjectId'), {
    deleted,
  });
  if (record.deleted && !deleted) {
    throw new ToolError('This grade item is deleted. restore_semester_entry brings it back.');
  }
  return { record, subject, semester };
}

const round = (value: number): number => Math.round(value * 100) / 100;

/** The preset names as words; what the person wrote stays. */
const bandName = (label: string): string => (label === 'veryGood' ? 'very good' : label);

const scaleLine = ({ system, passMark, bands }: GradingScale) => ({
  system,
  pass_mark: passMark,
  bands: bands.map(({ label, min }) => ({ name: bandName(label), from_percent: min })),
});

const gradeLine = (grade: SubjectGrade | undefined) =>
  grade
    ? {
        percent: round(grade.percent),
        ...(grade.band ? { band: bandName(grade.band) } : {}),
        passed: grade.passed,
      }
    : null;

function absenceLine(subject: Subject, semester: Semester, marks: readonly ClassMark[]) {
  const { absent, attended, total, percent, level, other } = absences(subject, semester, marks);
  return {
    absent,
    attended,
    of_classes: total,
    percent: percent === null ? null : round(percent),
    limit_percent: subject.absenceLimit,
    level: { ok: 'ok', warn: 'close to the limit', over: 'limit reached' }[level],
    ...(other ? { marks_of_classes_that_moved: other } : {}),
  };
}

/** Everything that hangs on these subjects. */
async function partsOf(records: AccountRecords, subjectIds: readonly string[]) {
  const [marks, items] = await Promise.all([
    records.childrenOf('classMark', 'subjectId', subjectIds),
    records.childrenOf('gradeItem', 'subjectId', subjectIds),
  ]);
  return { marks: marks.map(toMark), items: items.map(toGradeItem).sort(bySortOrder) };
}

/** The semesters with their subjects, grades and absences. */
export async function semesterLines(records: AccountRecords, today: string, only?: string) {
  const semesters = (
    only === undefined
      ? await records.list('semester')
      : [await semesterRecord(records, only)]
  )
    .map(toSemester)
    .sort(bySortOrder);
  const subjects = (
    await records.childrenOf('subject', 'semesterId', semesters.map((s) => s.id))
  )
    .map(toSubject)
    .sort(bySortOrder);
  const { marks, items } = await partsOf(records, subjects.map((s) => s.id));
  return semesters.map((semester) => {
    const own = subjects
      .filter((subject) => subject.semesterId === semester.id)
      .map((subject) => ({
        subject,
        grade: subjectGrade(
          items.filter((item) => item.subjectId === subject.id),
          semester.grading,
        ),
      }));
    const mean = average(
      own.map(({ subject, grade }) => ({ credits: subject.credits, percent: grade?.percent })),
    );
    return {
      id: semester.id,
      name: semester.name,
      start: semester.start,
      end: semester.end,
      now: semester.start <= today && today <= semester.end,
      grading: scaleLine(semester.grading),
      credits: {
        of_subjects: round(own.reduce((sum, { subject }) => sum + subject.credits, 0)),
        planned: semester.totalCredits,
      },
      average:
        mean === undefined
          ? null
          : {
              percent: round(mean),
              ...(bandFor(semester.grading, mean)
                ? { band: bandName(bandFor(semester.grading, mean)!.label) }
                : {}),
            },
      subjects: own.map(({ subject, grade }) => ({
        id: subject.id,
        name: subject.name,
        credits: subject.credits,
        grade: gradeLine(grade),
        absences: absenceLine(
          subject,
          semester,
          marks.filter((mark) => mark.subjectId === subject.id),
        ),
      })),
    };
  });
}

const neededLine = (items: readonly GradeItem[], target: number) => {
  const found = needed(items, target);
  return {
    percent: target,
    ...(found === undefined
      ? { result: 'no marks to count' }
      : found.result === 'points'
        ? {
            result: 'points',
            points: round(found.points),
            of_marks_not_graded_yet: round(found.ofRemaining),
          }
        : found),
  };
};

export const gradeItemLine = (item: GradeItem) => ({
  id: item.id,
  name: item.name,
  kind: item.kind,
  score: item.score,
  full_mark: item.fullMark,
  date: item.date,
  ...(item.date === null
    ? {}
    : {
        time: item.timeMinutes === null ? null : timeText(item.timeMinutes),
        remind_minutes_before: item.remindMinutes,
      }),
});

/** The longest notes one answer carries (`taskDetails` in tasks.ts). */
const longestNotes = 100_000;

/** Everything about one subject. */
export async function subjectDetails(records: AccountRecords, id: string, target?: number) {
  const { record, semester: semesterJson } = await subjectRecord(records, id, { deleted: true });
  const [subject, semester] = [toSubject(record), toSemester(semesterJson)];
  const { marks, items } = await partsOf(records, [id]);
  const scale = semester.grading;
  return {
    id,
    ...(subject.deleted ? { deleted: true } : semester.deleted ? { semester_deleted: true } : {}),
    name: subject.name,
    semester: { id: semester.id, name: semester.name, start: semester.start, end: semester.end },
    credits: subject.credits,
    notes: subject.notes.slice(0, longestNotes),
    ...(subject.notes.length > longestNotes ? { notes_cut_short: true } : {}),
    class_times: subject.classTimes.map((slot) => ({
      id: slot.id,
      weekday: weekdayNames[slot.weekday - 1] ?? null,
      start: timeText(slot.start),
      end: timeText(slot.end),
      room: slot.room,
    })),
    remind_minutes_before_class: subject.remindMinutes,
    absences: absenceLine(subject, semester, marks),
    grade_items: items.map(gradeItemLine),
    grading: scaleLine(scale),
    grade_so_far: gradeLine(subjectGrade(items, scale)),
    needed: [
      neededLine(items, scale.passMark),
      ...(target === undefined ? [] : [neededLine(items, target)]),
    ],
  };
}
