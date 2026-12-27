import { z } from 'zod';

import { ToolError, type AccountRecords, type RecordChange } from '../account_records.js';
import { cleanName } from '../edits.js';
import { deleteEntry, restoreEntry } from '../entries.js';
import { newId } from '../ids.js';
import {
  ensureShelf,
  episodeWatched,
  itemDetails,
  itemRecord,
  kinds,
  nextOrder,
  Parts,
  progressAllWatched,
  readLists,
  statuses,
  storedKind,
  storedStatus,
  toItem,
  watchLaterList,
  type ItemType,
  type Progress,
} from '../lists.js';
import { priorities, todayOf } from '../tasks.js';
import { foldText } from '../text.js';
import { checkDate, idField } from './read.js';
import { tool } from './tool.js';
import { adds, changes, checkRepeat, checkTime, colors, notes, repeat, title } from './write.js';

const itemId = idField('From list_items');
const status = z.enum(statuses).describe('completed also marks every episode watched');
const rating = z.number().min(0.5).max(5).multipleOf(0.5).describe('Stars, 0.5 to 5');
const shortText = z.string().max(500);
// As many as the app's own page takes.
const mostSeasons = 100;
const mostEpisodes = 2000;
const seasonNumber = z.number().int().min(1).max(mostSeasons);
const episodeCount = z.number().int().min(1).max(mostEpisodes);

const newEpisodes = z.strictObject({
  first_date: z.string().max(10).describe('YYYY-MM-DD: the next episode, or any one of them'),
  time: z.string().max(5).describe("HH:MM, 24 hours, in the person's time zone"),
  repeat: repeat.describe('How often a new episode comes, counted from first_date'),
  remind: z.boolean().describe("Whether the person's devices ring for each one"),
});

/** The item after a change, with what is worth knowing about it. */
async function changed(records: AccountRecords, id: string, note?: string) {
  const { today } = await todayOf(records);
  return { ...(await itemDetails(records, id, today)), ...(note ? { note } : {}) };
}

/** Refuses fields that an item of this type doesn't have. */
function checkFields(
  type: ItemType,
  input: Record<string, unknown>,
  only: Record<string, readonly ItemType[]>,
) {
  for (const [field, types] of Object.entries(only)) {
    if (input[field] !== undefined && !types.includes(type)) {
      throw new ToolError(`${field} doesn't go with ${type}, only with ${types.join(', ')}.`);
    }
  }
}

const titles: readonly ItemType[] = kinds;
const shows: readonly ItemType[] = ['series', 'anime'];

const createTool = tool({
  ...adds,
  name: 'create_list_item',
  title: 'Add a series, film or Watch later entry',
  description:
    'Adds a series, an anime or a film to the Lists tab, or an entry to a Watch later list. Look with list_items first whether it is there already. ' +
    'Give the seasons only if you know them for sure or the person said them.',
  input: z.strictObject({
    type: z.enum([...kinds, 'watch_later']),
    title,
    seasons: z
      .array(episodeCount.nullable())
      .max(mostSeasons)
      .optional()
      .describe('Series and anime: how many episodes each season has, in order; null if not known'),
    parts: episodeCount.optional().describe('Films: how many parts it has. Default: 1'),
    status: status.optional().describe('Series, anime and films. Default: planned'),
    list_id: idField(
      'Watch later: the list, from get_lists. Not needed if there is only one',
    ).optional(),
    kind: z.enum(kinds).optional().describe('Watch later: what the entry is'),
    priority: z.enum(priorities).optional().describe('Watch later'),
    notes: notes.optional(),
    where_to_watch: shortText.optional(),
    recommended_by: shortText.optional(),
  }),
  run: async (records, input) => {
    const { type } = input;
    checkFields(type, input, {
      seasons: shows,
      parts: ['film'],
      status: titles,
      list_id: ['watch_later'],
      kind: ['watch_later'],
      priority: ['watch_later'],
    });
    const name = cleanName(input.title);
    const { listed, watchLater, items } = await readLists(records);
    let list: { id: string; changes: RecordChange[] };
    if (type !== 'watch_later') {
      list = await ensureShelf(records, type);
    } else if (input.list_id !== undefined) {
      list = { id: (await watchLaterList(records, input.list_id)).id, changes: [] };
    } else if (watchLater.length === 1) {
      list = { id: watchLater[0]!.id, changes: [] };
    } else {
      throw new ToolError(
        watchLater.length === 0
          ? 'There is no Watch later list yet. Make one with create_watch_later_list.'
          : 'There are several Watch later lists: give a list_id from get_lists.',
      );
    }
    const id = newId(records.now());
    const parts = Parts.none(id);
    const counts = type === 'film' ? [input.parts ?? 1] : (input.seasons ?? []);
    counts.forEach((count, i) => parts.save(i + 1, null, { episodeCount: count }));
    const progress =
      input.status === 'completed'
        ? progressAllWatched({ season: null, episode: null }, parts.live())
        : null;
    await records.write([
      ...list.changes,
      {
        type: 'listItem',
        record: {
          id,
          listId: list.id,
          title: name,
          notes: input.notes ?? '',
          status: storedStatus(input.status ?? 'planned'),
          rating: null,
          season: progress?.season ?? null,
          episode: progress?.episode ?? null,
          lengthMinutes: null,
          whereToWatch: input.where_to_watch?.trim() ?? '',
          recommendedBy: input.recommended_by?.trim() ?? '',
          rewatchCount: 0,
          watchedOn: null,
          favourite: false,
          priority: input.priority ?? 'none',
          collection: '',
          part: null,
          done: false,
          sortOrder: nextOrder(items, list.id),
          schedule: null,
          photoId: null,
          kind: input.kind ? storedKind(input.kind) : null,
          createdAt: new Date(records.now()).toISOString(),
          deleted: false,
        },
      },
      ...parts.changes(),
    ]);
    const same = listed.find(({ item }) => foldText(item.title) === foldText(name));
    return changed(
      records,
      id,
      same &&
        `There was already an item with this title (${same.type}, id ${same.item.id}). Tell the person, in case it is there twice now.`,
    );
  },
});

const updateTool = tool({
  ...changes,
  name: 'update_list_item',
  title: 'Change a series, film or Watch later entry',
  description:
    'Changes the given fields of an item and leaves the others. null clears a field. Use update_episodes for what was watched, for seasons and for rating single episodes.',
  input: z.strictObject({
    item_id: itemId,
    title: title.optional(),
    notes: notes.nullable().optional(),
    favourite: z.boolean().optional(),
    where_to_watch: shortText.nullable().optional(),
    recommended_by: shortText.nullable().optional(),
    start_watching_as: z
      .enum(kinds)
      .optional()
      .describe('Watch later: moves the entry to the series, anime or films, with the status watching'),
    status: status.optional().describe('Titles; completed also marks every episode watched'),
    rating: rating.nullable().optional().describe('Titles: stars, 0.5 to 5'),
    length_minutes: z
      .number()
      .int()
      .min(1)
      .max(10_000)
      .nullable()
      .optional()
      .describe('Titles: of the film, or of one episode'),
    rewatches: z.number().int().min(0).max(1000).optional().describe('Titles: how often again'),
    watched_on: z.string().max(10).nullable().optional().describe('Films: YYYY-MM-DD'),
    new_episodes: newEpisodes
      .nullable()
      .optional()
      .describe('Series and anime that still get new episodes: when. null: no more'),
    kind: z.enum(kinds).nullable().optional().describe('Watch later: what the entry is'),
    priority: z.enum(priorities).optional().describe('Watch later'),
  }),
  run: async (records, { item_id: id, ...input }) => {
    const { record, type: before } = await itemRecord(records, id);
    if (Object.values(input).every((value) => value === undefined)) {
      throw new ToolError('Nothing to change: give at least one field besides item_id.');
    }
    checkFields(before, input, {
      start_watching_as: ['watch_later'],
      kind: ['watch_later'],
      priority: ['watch_later'],
    });
    const type = input.start_watching_as ?? before;
    checkFields(type, input, {
      status: titles,
      rating: titles,
      length_minutes: titles,
      rewatches: titles,
      watched_on: ['film'],
      new_episodes: shows,
    });

    const written: RecordChange[] = [];
    const fields: Record<string, unknown> = {
      ...(input.title === undefined ? {} : { title: cleanName(input.title) }),
      ...(input.notes === undefined ? {} : { notes: input.notes ?? '' }),
      ...(input.favourite === undefined ? {} : { favourite: input.favourite }),
      ...(input.where_to_watch === undefined
        ? {}
        : { whereToWatch: input.where_to_watch?.trim() ?? '' }),
      ...(input.recommended_by === undefined
        ? {}
        : { recommendedBy: input.recommended_by?.trim() ?? '' }),
      ...(input.rating === undefined
        ? {}
        : { rating: input.rating === null ? null : Math.round(input.rating * 2) }),
      ...(input.length_minutes === undefined ? {} : { lengthMinutes: input.length_minutes }),
      ...(input.rewatches === undefined ? {} : { rewatchCount: input.rewatches }),
      ...(input.watched_on === undefined
        ? {}
        : { watchedOn: input.watched_on === null ? null : checkDate(input.watched_on) }),
      ...(input.kind === undefined
        ? {}
        : { kind: input.kind === null ? null : storedKind(input.kind) }),
      ...(input.priority === undefined ? {} : { priority: input.priority }),
    };
    if (input.new_episodes !== undefined) {
      const given = input.new_episodes;
      fields['schedule'] = given && {
        rule: checkRepeat(given.repeat, checkDate(given.first_date), 'first_date'),
        minutes: checkTime(given.time, 'time'),
        remind: given.remind,
      };
    }
    if (input.start_watching_as) {
      const shelf = await ensureShelf(records, input.start_watching_as);
      written.push(...shelf.changes);
      Object.assign(fields, {
        listId: shelf.id,
        kind: storedKind(input.start_watching_as),
        status: 'watching',
        sortOrder: nextOrder((await readLists(records)).items, shelf.id),
      });
    }
    if (input.status !== undefined) {
      fields['status'] = storedStatus(input.status);
      const all =
        input.status === 'completed'
          ? progressAllWatched(toItem(record), (await Parts.of(records, id)).live())
          : null;
      if (all) Object.assign(fields, all);
    }
    written.push({ type: 'listItem', record: { ...record, ...fields } });
    await records.write(written);
    return changed(
      records,
      id,
      input.new_episodes?.remind
        ? 'A browser with Taskwise notifications on rings for this by itself. The Windows, Linux and Android apps ring once Taskwise on them has synced.'
        : undefined,
    );
  },
});

const episodesTool = tool({
  ...changes,
  name: 'update_episodes',
  title: 'Change what was watched, seasons and episode ratings',
  description:
    'For series and anime, and for films with several parts (they are the episodes of season 1). Marks what was watched, sets how many seasons and episodes there are, and rates or notes a season or an episode. ' +
    'It does not finish a title: if the person has seen all of it and it has ended, set the status completed with update_list_item.',
  input: z.strictObject({
    item_id: itemId,
    watched_up_to: z
      .strictObject({
        season: seasonNumber,
        episode: z
          .number()
          .int()
          .min(0)
          .max(mostEpisodes)
          .optional()
          .describe('0: none of this season yet. Without it: the whole season'),
      })
      .nullable()
      .optional()
      .describe(
        'The last episode seen. Everything before it counts as watched, everything after it as not. null: nothing watched',
      ),
    season_count: z
      .number()
      .int()
      .min(1)
      .max(mostSeasons)
      .optional()
      .describe(
        'How many seasons there are. New ones get as many episodes as the last one; the ones past it are deleted with their ratings and notes, which cannot be undone here',
      ),
    seasons: z
      .array(
        z.strictObject({
          season: seasonNumber,
          episodes: episodeCount.nullable().optional().describe('How many it has; null: not known'),
          rating: rating.nullable().optional(),
          notes: z.string().max(10_000).nullable().optional(),
        }),
      )
      .max(mostSeasons)
      .optional(),
    episodes: z
      .array(
        z.strictObject({
          season: seasonNumber,
          episode: episodeCount.describe('Its number in the season'),
          rating: rating.nullable().optional(),
          notes: z.string().max(10_000).nullable().optional(),
        }),
      )
      .max(200)
      .optional(),
  }),
  run: async (records, { item_id: id, ...input }) => {
    const { record, type } = await itemRecord(records, id);
    if (type === 'watch_later') {
      throw new ToolError(
        'A Watch later entry has no episodes. Start it first with update_list_item (start_watching_as).',
      );
    }
    if (Object.values(input).every((value) => value === undefined)) {
      throw new ToolError('Nothing to change: give at least one field besides item_id.');
    }
    if (
      type === 'film' &&
      ((input.season_count ?? 1) > 1 ||
        [input.watched_up_to, ...(input.seasons ?? []), ...(input.episodes ?? [])].some(
          (given) => given && given.season > 1,
        ))
    ) {
      throw new ToolError('A film has only season 1; its parts are the episodes of it.');
    }
    const item = toItem(record);
    const parts = await Parts.of(records, id);
    let progress: Progress | null =
      item.season === null ? null : { season: item.season, episode: item.episode ?? 0 };

    if (input.season_count !== undefined) {
      // `setSeasonCount` in the app.
      const count = input.season_count;
      const seasons = parts.seasons();
      const last = [...seasons.values()].at(-1) ?? null;
      for (let n = 1; n <= count; n++) {
        if (!seasons.has(n)) parts.save(n, null, { episodeCount: last });
      }
      for (const n of seasons.keys()) if (n > count) parts.remove(n);
      if (progress && progress.season > count) {
        progress = { season: count, episode: seasons.get(count) ?? last ?? 0 };
      }
    }
    const extras = (given: { rating?: number | null | undefined; notes?: string | null | undefined }) => ({
      ...(given.rating === undefined
        ? {}
        : { rating: given.rating === null ? null : Math.round(given.rating * 2) }),
      ...(given.notes === undefined ? {} : { notes: given.notes ?? '' }),
    });
    for (const given of input.seasons ?? []) {
      parts.save(given.season, null, {
        ...(given.episodes === undefined ? {} : { episodeCount: given.episodes }),
        ...extras(given),
      });
    }
    const counts = parts.seasons();
    const checkEpisode = (season: number, episode: number) => {
      const count = counts.get(season);
      if (typeof count === 'number' && episode > count) {
        throw new ToolError(
          `Season ${season} has ${count} episodes, so there is no episode ${episode}. If it has more, give \`seasons\` too.`,
        );
      }
    };
    for (const given of input.episodes ?? []) {
      checkEpisode(given.season, given.episode);
      parts.save(given.season, given.episode, extras(given));
    }
    if (input.watched_up_to === null) {
      progress = null;
    } else if (input.watched_up_to) {
      const { season } = input.watched_up_to;
      const episode = input.watched_up_to.episode ?? counts.get(season);
      if (typeof episode !== 'number') {
        throw new ToolError(
          `It isn't known how many episodes season ${season} has: give the episode, or \`seasons\` with their number.`,
        );
      }
      checkEpisode(season, episode);
      progress = { season, episode };
    }

    const moved =
      (progress?.season ?? null) !== item.season || (progress?.episode ?? null) !== item.episode;
    // The first episode starts a title, as in the app.
    const starts =
      input.watched_up_to && item.status === 'planned' && progress && episodeWatched(progress, 1, 1);
    await records.write([
      ...(moved || starts
        ? [
            {
              type: 'listItem' as const,
              record: {
                ...record,
                season: progress?.season ?? null,
                episode: progress?.episode ?? null,
                ...(starts ? { status: 'watching' } : {}),
              },
            },
          ]
        : []),
      ...parts.changes(),
    ]);
    return changed(records, id);
  },
});

const entryKind = z
  .enum(['item', 'watch_later_list'])
  .describe('item: a series, an anime, a film or a Watch later entry');

export const listWriteTools = [
  createTool,
  updateTool,
  episodesTool,

  tool({
    ...adds,
    name: 'create_watch_later_list',
    title: 'Add a Watch later list',
    description: 'Adds a list for things to watch one day. Look at get_lists first.',
    input: z.strictObject({ name: z.string().min(1).max(100) }),
    run: async (records, input) => {
      const name = cleanName(input.name, 'name');
      const lists = await records.list('list');
      const { watchLater } = await readLists(records);
      const same = watchLater.find(
        (list) => foldText(String(list['name'] ?? '')) === foldText(name),
      );
      if (same) throw new ToolError(`There is already a list with this name (id ${same.id}).`);
      const id = newId(records.now());
      await records.write([
        {
          type: 'list',
          record: {
            id,
            name,
            type: 'watchLater',
            colorValue: colors.blue,
            sortOrder: Math.max(-1, ...lists.map((list) => Number(list['sortOrder'] ?? 0))) + 1,
            deleted: false,
          },
        },
      ]);
      return { id, name };
    },
  }),

  tool({
    ...changes,
    name: 'delete_list_entry',
    title: 'Delete from the lists',
    description:
      'Deletes a series, an anime, a film, a Watch later entry or a whole Watch later list, with everything in it, on every device. restore_list_entry brings it back for 90 days; keep its id for that.',
    input: z.strictObject({ kind: entryKind, id: idField('From list_items or get_lists') }),
    run: async (records, { kind, id }) => {
      if (kind === 'item') {
        const { record } = await itemRecord(records, id, { deleted: true });
        if (!record.deleted) await deleteEntry(records, 'listItem', record);
        return { id, title: String(record['title'] ?? ''), deleted: true };
      }
      const list = await watchLaterList(records, id, { deleted: true });
      if (!list.deleted) await deleteEntry(records, 'list', list);
      return { id, name: String(list['name'] ?? ''), deleted: true };
    },
  }),

  tool({
    ...adds,
    name: 'restore_list_entry',
    title: 'Restore something deleted from the lists',
    description:
      'Brings back what was deleted from the lists in the last 90 days, with everything that was deleted together with it.',
    input: z.strictObject({ kind: entryKind, id: idField('The id it had') }),
    run: async (records, { kind, id }) => {
      if (kind === 'item') {
        const { record, list } = await itemRecord(records, id, { deleted: true });
        if (list.deleted) {
          throw new ToolError(
            `The list this item was on is deleted too. Restore that one (kind watch_later_list, id ${list.id}).`,
          );
        }
        if (record.deleted) await restoreEntry(records, 'listItem', record);
        return changed(records, id);
      }
      const list = await watchLaterList(records, id, { deleted: true });
      if (list.deleted) await restoreEntry(records, 'list', list);
      const { listed } = await readLists(records);
      return {
        id,
        name: String(list['name'] ?? ''),
        items: listed.filter(({ item }) => item.listId === id).length,
      };
    },
  }),
];
