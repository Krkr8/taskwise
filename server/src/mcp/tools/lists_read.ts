import { z } from 'zod';

import { ToolError } from '../account_records.js';
import { itemDetails, itemLine, kinds, readLists, statuses, type Item } from '../lists.js';
import { todayOf } from '../tasks.js';
import { foldText } from '../text.js';
import { idField } from './read.js';
import { tool } from './tool.js';

const look = { readOnly: true, destructive: false } as const;

const sorts = ['title', 'rating', 'newest'] as const;
type Sort = (typeof sorts)[number];

/** What an item is sorted by; the id last, so that pages never overlap. */
type Place = readonly [string | number, string];

const placeOf = (item: Item, sort: Sort): Place => [
  sort === 'title'
    ? foldText(item.title)
    : sort === 'rating'
      ? -(item.rating ?? 0)
      : -Date.parse(item.createdAt),
  item.id,
];

const compare = (a: Place, b: Place): number =>
  a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : a[1] < b[1] ? -1 : a[1] > b[1] ? 1 : 0;

const cursorParts = z.tuple([z.enum(sorts), z.union([z.string(), z.number()]), z.string()]);

/** The place of a page's last item, as in read.ts: the items may change between two pages. */
function fromCursor(cursor: string, sort: Sort): Place {
  try {
    const [from, value, id] = cursorParts.parse(
      JSON.parse(Buffer.from(cursor, 'base64url').toString()),
    );
    if (from !== sort || (typeof value === 'string') !== (sort === 'title')) throw new Error();
    return [value, id];
  } catch {
    throw new ToolError(
      'This cursor is not valid for this list. Use it with the same filters and sort, or start again without one.',
    );
  }
}

export const listReadTools = [
  tool({
    ...look,
    name: 'get_lists',
    title: 'Overview of the lists',
    description:
      'How many series, anime and films the person has in each status, and their Watch later lists. A good first call for anything about series and films.',
    input: z.strictObject({}),
    run: async (records) => {
      const { listed, watchLater } = await readLists(records);
      const count = (kind: (typeof kinds)[number]) => {
        const own = listed.filter(({ type }) => type === kind);
        return {
          total: own.length,
          ...Object.fromEntries(
            statuses.map((status) => [
              status,
              own.filter(({ item }) => item.status === status).length,
            ]),
          ),
        };
      };
      return {
        series: count('series'),
        anime: count('anime'),
        films: count('film'),
        watch_later: watchLater.map((list) => ({
          id: list.id,
          name: String(list['name'] ?? ''),
          items: listed.filter((entry) => entry.list === list).length,
        })),
      };
    },
  }),

  tool({
    ...look,
    name: 'list_items',
    title: 'List series, films and Watch later',
    description:
      'Finds series, anime, films and Watch later entries. Filters combine (all must match). `watched_up_to` is the last episode seen; everything before it counts as watched too. ' +
      'Ratings are 0.5 to 5 stars. If there is a `next_cursor`, pass it as `cursor` with the same filters for more.',
    input: z.strictObject({
      type: z.array(z.enum([...kinds, 'watch_later'])).max(4).optional().describe('Default: all'),
      status: z
        .array(z.enum(statuses))
        .max(5)
        .optional()
        .describe('Only titles have one, not Watch later entries'),
      list_id: idField('Only this Watch later list, from get_lists').optional(),
      favourite: z.boolean().optional(),
      gets_new_episodes: z
        .boolean()
        .optional()
        .describe('true: only those with a schedule for new episodes'),
      text: z.string().max(200).optional().describe('Words to find in the title'),
      sort: z.enum(sorts).optional().describe('Default: title. rating is best first'),
      limit: z.number().int().min(1).max(200).optional().describe('Default: 50'),
      cursor: z.string().max(5000).optional(),
    }),
    run: async (records, input) => {
      const { sort = 'title', limit = 50 } = input;
      const [{ today }, { listed }] = await Promise.all([todayOf(records), readLists(records)]);
      const text = foldText(input.text?.trim() ?? '');
      const found = listed
        .filter(
          ({ item, type }) =>
            (!input.type?.length || input.type.includes(type)) &&
            (!input.status?.length ||
              (type !== 'watch_later' && input.status.includes(item.status))) &&
            (input.list_id === undefined ||
              (type === 'watch_later' && item.listId === input.list_id)) &&
            (input.favourite === undefined || item.favourite === input.favourite) &&
            (input.gets_new_episodes === undefined ||
              (item.schedule !== null) === input.gets_new_episodes) &&
            foldText(item.title).includes(text),
        )
        .map((entry) => ({ entry, place: placeOf(entry.item, sort) }))
        .sort((a, b) => compare(a.place, b.place));
      const after = input.cursor === undefined ? undefined : fromCursor(input.cursor, sort);
      const rest = after ? found.filter(({ place }) => compare(place, after) > 0) : found;
      const page = rest.slice(0, limit);
      return {
        today,
        total: found.length,
        items: page.map(({ entry }) => itemLine(entry, today)),
        ...(page.length < rest.length
          ? {
              next_cursor: Buffer.from(JSON.stringify([sort, ...page.at(-1)!.place])).toString(
                'base64url',
              ),
            }
          : {}),
      };
    },
  }),

  tool({
    ...look,
    name: 'get_list_item',
    title: 'Show a series, film or Watch later entry',
    description:
      'Everything about one item: notes, rating, seasons with their episode counts, rated episodes, when new episodes come. The parts of a film are the episodes of its season 1.',
    input: z.strictObject({ item_id: idField('From list_items') }),
    run: async (records, { item_id: id }) =>
      itemDetails(records, id, (await todayOf(records)).today),
  }),
];
