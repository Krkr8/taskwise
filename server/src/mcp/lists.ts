import type { SyncRecord } from '../sync/records.js';
import { ToolError, type AccountRecords, type RecordChange } from './account_records.js';
import { addDays, timeText } from './dates.js';
import { derivedId } from './ids.js';
import { describeRule, nextAfter, parseRule } from './recurrence.js';
import { priorities, type Priority } from './tasks.js';

/**
 * The Lists tab as the connector sees it: series, anime and films, and the
 * Watch later lists. The app's rules live in Dart (`ListRepository` in the
 * app, `episodes.dart` in shared); what is needed of them is mirrored here
 * and checked against shared/test/fixtures/lists.json.
 */

/** What a title is, for Claude; the records say `films`. */
export const kinds = ['series', 'anime', 'film'] as const;
export type Kind = (typeof kinds)[number];
export type ItemType = Kind | 'watch_later';

export const statuses = ['planned', 'watching', 'completed', 'on_hold', 'dropped'] as const;
export type Status = (typeof statuses)[number];

const kindOf = (value: unknown): Kind | null =>
  value === 'films' ? 'film' : value === 'series' || value === 'anime' ? value : null;

/** As the records say it. */
export const storedKind = (kind: Kind): string => (kind === 'film' ? 'films' : kind);
export const storedStatus = (status: Status): string => (status === 'on_hold' ? 'onHold' : status);

/** Lists of another type, such as the old checklists, show as Watch later. */
const typeOf = (list: SyncRecord): ItemType => kindOf(list['type']) ?? 'watch_later';

export interface Item {
  readonly id: string;
  readonly listId: string;
  readonly title: string;
  readonly notes: string;
  readonly status: Status;
  /** 1 to 10: half stars. */
  readonly rating: number | null;
  /** The season being watched, and the last episode seen in it. */
  readonly season: number | null;
  readonly episode: number | null;
  readonly favourite: boolean;
  readonly priority: Priority;
  readonly kind: Kind | null;
  readonly sortOrder: number;
  readonly schedule: { rule: string; minutes: number; remind: boolean } | null;
  readonly createdAt: string;
  readonly deleted: boolean;
}

const text = (record: SyncRecord, name: string): string =>
  typeof record[name] === 'string' ? record[name] : '';
const number = (record: SyncRecord, name: string): number | null =>
  typeof record[name] === 'number' ? record[name] : null;
const ratingOf = (record: SyncRecord): number | null => {
  const rating = number(record, 'rating');
  return rating !== null && rating >= 1 && rating <= 10 ? rating : null;
};

/** Reads an item with the same fallbacks as `ListItem.fromJson` in shared. */
export function toItem(record: SyncRecord): Item {
  const schedule = record['schedule'] as Record<string, unknown> | null | undefined;
  return {
    id: record.id,
    listId: text(record, 'listId'),
    title: text(record, 'title'),
    notes: text(record, 'notes'),
    status: statuses.find((s) => storedStatus(s) === record['status']) ?? 'planned',
    rating: ratingOf(record),
    season: number(record, 'season'),
    episode: number(record, 'episode'),
    favourite: record['favourite'] === true,
    priority: priorities.find((p) => p === record['priority']) ?? 'none',
    kind: kindOf(record['kind']),
    sortOrder: number(record, 'sortOrder') ?? 0,
    schedule:
      schedule && typeof schedule['rule'] === 'string' && typeof schedule['minutes'] === 'number'
        ? {
            rule: schedule['rule'],
            minutes: schedule['minutes'],
            remind: schedule['remind'] === true,
          }
        : null,
    createdAt: text(record, 'createdAt') || record.updatedAt,
    deleted: record.deleted,
  };
}

// ------------------------------------------------------------- episodes

export interface Progress {
  readonly season: number;
  readonly episode: number;
}
type Watched = Pick<Item, 'season' | 'episode'>;

/** A season (no `episode`) or one episode: `ListPart` in shared. */
export interface Part {
  readonly season: number;
  readonly episode: number | null;
  readonly title: string;
  readonly rating: number | null;
  readonly notes: string;
  /** How many episodes a season has, if known. */
  readonly episodeCount: number | null;
}

export const toPart = (record: SyncRecord): Part => ({
  season: number(record, 'season') ?? 1,
  episode: record['kind'] === 'episode' ? number(record, 'episode') : null,
  title: text(record, 'title'),
  rating: ratingOf(record),
  notes: text(record, 'notes'),
  episodeCount: number(record, 'episodeCount'),
});

/** `episodeWatched` in shared: everything up to the progress counts. */
export const episodeWatched = (item: Watched, season: number, episode: number): boolean =>
  item.season !== null &&
  (season < item.season || (season === item.season && episode <= (item.episode ?? 0)));

/** `progressAllWatched` in shared; null when there are no seasons. */
export function progressAllWatched(item: Watched, parts: readonly Part[]): Progress | null {
  const counts = new Map(
    parts.filter((p) => p.episode === null).map((p) => [p.season, p.episodeCount]),
  );
  const seasons = [...counts.keys(), ...(item.season === null ? [] : [item.season])];
  if (seasons.length === 0) return null;
  const last = Math.max(...seasons);
  const here = item.season === last ? (item.episode ?? 0) : 0;
  return { season: last, episode: Math.max(here, counts.get(last) ?? here) };
}

/** `averageEpisodeRating` in shared: 1 to 10, null when no episode is rated. */
export function averageEpisodeRating(parts: readonly Part[], season?: number): number | null {
  const ratings = parts.flatMap((p) =>
    p.episode !== null && p.rating !== null && (season === undefined || p.season === season)
      ? [p.rating]
      : [],
  );
  return ratings.length === 0 ? null : ratings.reduce((a, b) => a + b, 0) / ratings.length;
}

// ------------------------------------------------------------ ids

/** The hidden list that holds every title of a kind (`ListRepository.shelfId`). */
export const shelfId = (kind: Kind): string => derivedId(`shelf/${storedKind(kind)}`);

/** The id of a season (no [episode]) or an episode (`ListRepository.partId`). */
export const partId = (itemId: string, season: number, episode: number | null): string =>
  derivedId(`part/${itemId}/${season}/${episode ?? 'season'}`);

const shelves = {
  series: { name: 'Series', colorValue: 0xff3f51b5 },
  anime: { name: 'Anime', colorValue: 0xffe91e63 },
  film: { name: 'Films', colorValue: 0xff795548 },
} as const;

/** The shelf of [kind], and what to write if it isn't there yet. */
export async function ensureShelf(records: AccountRecords, kind: Kind) {
  const id = shelfId(kind);
  const old = await records.get('list', id);
  const changes: RecordChange[] =
    old && !old.deleted
      ? []
      : [
          {
            type: 'list',
            record: {
              ...old,
              id,
              ...shelves[kind],
              type: storedKind(kind),
              sortOrder: 0,
              deleted: false,
            },
          },
        ];
  return { id, changes };
}

/** Where a new item goes on a list: last. */
export const nextOrder = (items: readonly Item[], listId: string): number =>
  Math.max(-1, ...items.filter((i) => i.listId === listId).map((i) => i.sortOrder)) + 1;

// ------------------------------------------------------------ reading

export interface Listed {
  readonly item: Item;
  readonly type: ItemType;
  readonly list: SyncRecord;
}

/** The lists, and the items on them; an item counts only while its list does. */
export async function readLists(records: AccountRecords) {
  const [lists, items] = await Promise.all([records.list('list'), records.list('listItem')]);
  const byId = new Map(lists.map((list) => [list.id, list]));
  const listed = items.map(toItem).flatMap((item): Listed[] => {
    const list = byId.get(item.listId);
    return list ? [{ item, type: typeOf(list), list }] : [];
  });
  const watchLater = lists
    .filter((list) => typeOf(list) === 'watch_later')
    .sort((a, b) => (number(a, 'sortOrder') ?? 0) - (number(b, 'sortOrder') ?? 0) || (a.id < b.id ? -1 : 1));
  return { listed, watchLater, items: listed.map(({ item }) => item) };
}

/** An item's record with its list; a deleted one, or one on a deleted list, only with [deleted]. */
export async function itemRecord(
  records: AccountRecords,
  id: string,
  { deleted = false } = {},
): Promise<{ record: SyncRecord; list: SyncRecord; type: ItemType }> {
  const record = await records.get('listItem', id);
  const list = record && (await records.get('list', text(record, 'listId')));
  if (!record || !list) throw new ToolError('No such item. list_items has the ids.');
  if (record.deleted && !deleted) {
    throw new ToolError('This item is deleted. restore_list_entry brings it back.');
  }
  if (list.deleted && !deleted) {
    throw new ToolError(
      `The list this item is on is deleted. restore_list_entry with the list's id (${list.id}) brings it back.`,
    );
  }
  return { record, list, type: typeOf(list) };
}

/** A Watch later list. The hidden lists of the titles don't exist for Claude. */
export async function watchLaterList(
  records: AccountRecords,
  id: string,
  { deleted = false } = {},
): Promise<SyncRecord> {
  const list = await records.get('list', id);
  if (!list || typeOf(list) !== 'watch_later') {
    throw new ToolError('No such Watch later list. get_lists has the ids.');
  }
  if (list.deleted && !deleted) {
    throw new ToolError('This list is deleted. restore_list_entry brings it back.');
  }
  return list;
}

const stars = (rating: number | null) => (rating === null ? null : rating / 2);
const averageStars = (rating: number | null) =>
  rating === null ? null : Math.round(rating * 5) / 10;

function newEpisodes({ schedule }: Item, today: string) {
  const rule = parseRule(schedule?.rule ?? null);
  if (!schedule) return null;
  return {
    repeat: rule ? describeRule(rule) : 'in a way only a newer Taskwise knows',
    next_date: rule ? nextAfter(rule, addDays(today, -1)) : null,
    time: timeText(schedule.minutes),
    remind: schedule.remind,
  };
}

const progressOf = (item: Item, type: ItemType) =>
  type === 'watch_later' || item.season === null
    ? null
    : { season: item.season, episode: item.episode ?? 0 };

const shortNotes = 200;

/** One line per item, for lists. Leaves out what an item doesn't have. */
export function itemLine({ item, type, list }: Listed, today: string) {
  const schedule = newEpisodes(item, today);
  const notes =
    item.notes.length > shortNotes ? `${item.notes.slice(0, shortNotes)}…` : item.notes;
  const progress = progressOf(item, type);
  return {
    id: item.id,
    title: item.title,
    type,
    ...(type === 'watch_later'
      ? {
          list: { id: list.id, name: text(list, 'name') },
          ...(item.kind ? { kind: item.kind } : {}),
          ...(item.priority !== 'none' ? { priority: item.priority } : {}),
        }
      : { status: item.status }),
    ...(progress ? { watched_up_to: progress } : {}),
    ...(item.rating === null ? {} : { rating: stars(item.rating) }),
    ...(item.favourite ? { favourite: true } : {}),
    ...(schedule ? { new_episodes: { next_date: schedule.next_date, time: schedule.time } } : {}),
    ...(notes ? { notes } : {}),
  };
}

/** The longest notes one answer carries (`taskDetails` in tasks.ts). */
const longestNotes = 100_000;

/** Everything about one item. */
export async function itemDetails(records: AccountRecords, id: string, today: string) {
  const { record, list, type } = await itemRecord(records, id, { deleted: true });
  const item = toItem(record);
  const shared = {
    id: item.id,
    ...(item.deleted ? { deleted: true } : list.deleted ? { list_deleted: true } : {}),
    title: item.title,
    type,
    notes: item.notes.slice(0, longestNotes),
    ...(item.notes.length > longestNotes ? { notes_cut_short: true } : {}),
    favourite: item.favourite,
    where_to_watch: text(record, 'whereToWatch'),
    recommended_by: text(record, 'recommendedBy'),
  };
  if (type === 'watch_later') {
    return {
      ...shared,
      list: { id: list.id, name: text(list, 'name') },
      kind: item.kind,
      priority: item.priority,
    };
  }
  const parts = (await records.childrenOf('listPart', 'itemId', [id])).map(toPart);
  const numbers = [...new Set(parts.map((p) => p.season))].sort((a, b) => a - b);
  const extras = (part: Part | undefined) => ({
    ...(part?.title ? { title: part.title } : {}),
    ...(part?.rating ? { rating: stars(part.rating) } : {}),
    ...(part?.notes ? { notes: part.notes.slice(0, 2000) } : {}),
  });
  return {
    ...shared,
    status: item.status,
    rating: stars(item.rating),
    average_episode_rating: averageStars(averageEpisodeRating(parts)),
    watched_up_to: progressOf(item, type),
    seasons: numbers.map((season) => {
      const own = parts.find((p) => p.season === season && p.episode === null);
      return {
        season,
        episodes: own?.episodeCount ?? null,
        ...extras(own),
        average_episode_rating: averageStars(averageEpisodeRating(parts, season)),
        rated_or_noted: parts
          .filter((p) => p.season === season && p.episode !== null)
          .sort((a, b) => a.episode! - b.episode!)
          .map((p) => ({ episode: p.episode, ...extras(p) })),
      };
    }),
    length_minutes: number(record, 'lengthMinutes'),
    rewatches: number(record, 'rewatchCount') ?? 0,
    ...(type === 'film'
      ? {
          watched_on: text(record, 'watchedOn') || null,
          ...(text(record, 'collection')
            ? { collection: text(record, 'collection'), collection_part: number(record, 'part') }
            : {}),
        }
      : { new_episodes: newEpisodes(item, today) }),
  };
}

// ------------------------------------------------------------ parts

/** The seasons and episodes of one item while a tool changes them. */
export class Parts {
  private readonly changed = new Map<string, RecordChange['record']>();

  private constructor(
    private readonly itemId: string,
    /** By id, deleted ones too: one that comes back is the old one. */
    private readonly stored: Map<string, SyncRecord>,
  ) {}

  static async of(records: AccountRecords, itemId: string): Promise<Parts> {
    const all = await records.childrenOf('listPart', 'itemId', [itemId], { deleted: true });
    return new Parts(itemId, new Map(all.map((part) => [part.id, part])));
  }

  /** For an item that isn't stored yet. */
  static none = (itemId: string): Parts => new Parts(itemId, new Map());

  private get(id: string) {
    const record = this.changed.get(id) ?? this.stored.get(id);
    return record && !record.deleted ? (record as SyncRecord) : undefined;
  }

  live(): Part[] {
    return [...new Set([...this.stored.keys(), ...this.changed.keys()])].flatMap((id) => {
      const record = this.get(id);
      return record ? [toPart(record)] : [];
    });
  }

  /** The episode counts by season. */
  seasons(): Map<number, number | null> {
    return new Map(
      this.live()
        .filter((p) => p.episode === null)
        .sort((a, b) => a.season - b.season)
        .map((p) => [p.season, p.episodeCount]),
    );
  }

  /** Creates or changes a season (no [episode]) or an episode (`savePart`). */
  save(season: number, episode: number | null, fields: Record<string, unknown>): void {
    const id = partId(this.itemId, season, episode);
    const old = this.stored.get(id);
    const current = this.get(id) ?? {
      title: '',
      rating: null,
      notes: '',
      episodeCount: null,
    };
    const record: Record<string, unknown> & RecordChange['record'] = {
      // What a newer app stored stays, and the time that this must be after.
      ...old,
      ...current,
      ...fields,
      id,
      itemId: this.itemId,
      kind: episode === null ? 'season' : 'episode',
      season,
      episode,
      deleted: false,
    };
    // An episode without a rating or a note isn't kept (`rateEpisode`).
    const empty =
      episode !== null && !record['rating'] && !text(record as SyncRecord, 'notes').trim() && !record['title'];
    if (!empty) this.changed.set(id, record);
    else if (old) this.changed.set(id, { ...old, deleted: true });
    else this.changed.delete(id);
  }

  /** Deletes a season with its rating, its notes and its episodes' (`deleteSeason`). */
  remove(season: number): void {
    for (const id of new Set([...this.stored.keys(), ...this.changed.keys()])) {
      const record = this.get(id);
      if (record && toPart(record).season === season) {
        this.changed.set(id, { ...record, deleted: true });
      }
    }
  }

  changes(): RecordChange[] {
    return [...this.changed.values()]
      .filter((record) => !record.deleted || this.stored.get(record.id)?.deleted === false)
      .map((record) => ({ type: 'listPart', record }));
  }
}

// ------------------------------------------------------ deleting

/**
 * Deletes a list or an item with everything in it, all stamped with one time
 * (`ListRepository.deleteList` and `deleteItem`): by that time
 * [restoreEntry], and Undo in the app, find what went with it.
 */
export async function deleteEntry(
  records: AccountRecords,
  type: 'list' | 'listItem',
  record: SyncRecord,
): Promise<void> {
  await writeTogether(records, await withContents(records, type, record, false), true);
}

/** Brings back a deleted list or item with what was deleted together with it. */
export async function restoreEntry(
  records: AccountRecords,
  type: 'list' | 'listItem',
  record: SyncRecord,
): Promise<void> {
  const at = Date.parse(record.updatedAt);
  const all = (await withContents(records, type, record, true)).filter(
    (change) => change.record.deleted && Date.parse(String(change.record['updatedAt'])) === at,
  );
  await writeTogether(records, all, false);
}

async function withContents(
  records: AccountRecords,
  type: 'list' | 'listItem',
  record: SyncRecord,
  deleted: boolean,
): Promise<RecordChange[]> {
  const items =
    type === 'listItem'
      ? [record]
      : await records.childrenOf('listItem', 'listId', [record.id], { deleted });
  const ids = items.map((item) => item.id);
  const [parts, logs] = await Promise.all([
    records.childrenOf('listPart', 'itemId', ids, { deleted }),
    records.childrenOf('watchLog', 'itemId', ids, { deleted }),
  ]);
  return [
    ...(type === 'list' ? [{ type, record }] : []),
    ...items.map((item) => ({ type: 'listItem' as const, record: item })),
    ...parts.map((part) => ({ type: 'listPart' as const, record: part })),
    ...logs.map((log) => ({ type: 'watchLog' as const, record: log })),
  ];
}

async function writeTogether(
  records: AccountRecords,
  all: readonly RecordChange[],
  deleted: boolean,
): Promise<void> {
  const newest = Math.max(...all.map((c) => Date.parse(String(c.record['updatedAt']))));
  await records.write(
    all.map((change) => ({ ...change, record: { ...change.record, deleted } })),
    { at: newest + 1 },
  );
}
