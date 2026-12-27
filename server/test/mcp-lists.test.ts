import { readFileSync } from 'node:fs';

import { describe, expect, it } from 'vitest';

import { atLocalTime, localTime, timeText } from '../src/mcp/dates.js';
import {
  averageEpisodeRating,
  episodeWatched,
  partId,
  progressAllWatched,
  shelfId,
  toItem,
  type Part,
} from '../src/mcp/lists.js';
import { foldText } from '../src/mcp/text.js';
import { planTask } from '../src/push/plan.js';
import { seriesSource } from '../src/push/refresh.js';
import { record } from './helpers.js';
import { connectorApp } from './mcp-helpers.js';

const json = (path: string) =>
  JSON.parse(readFileSync(new URL(`../../shared/test/fixtures/${path}`, import.meta.url), 'utf8'));
const samples = json('sync/records.json').records as Record<string, Record<string, unknown>>;
/** Written by the app's rules; see shared/test/lists_fixtures_test.dart. */
const fixtures = json('lists.json');

const allScopes =
  'tasks:read tasks:write lists:read lists:write semesters:read semesters:write';
/** What a program from between M33's two halves asks for. */
const listScopes = 'tasks:read tasks:write lists:read lists:write';

/** One person with a phone in Baghdad (15:00 on Saturday 2026-10-31) and Claude, with the lists. */
async function claudeAndPhone() {
  const t = await connectorApp();
  const phone = await t.login('phone', 'android', { timeZone: 'Asia/Baghdad' });
  const { access_token } = await t.connect('owner', 'write', true);
  const claude = (name: string, args: object = {}) => t.call(access_token, name, args);
  const at = (ms = t.clock.now) => new Date(ms).toISOString();
  const push = async (...changes: [type: string, id: string, fields: object, updatedAt?: string][]) => {
    const { status } = await t.request('POST', '/sync', {
      token: phone,
      body: {
        changes: changes.map(([type, id, fields, updatedAt = at()]) => ({
          type,
          record: record(id, updatedAt, fields),
        })),
      },
    });
    expect(status).toBe(200);
  };
  /** What the phone gets, by type; the newest state of every record. */
  const pull = async (type: string): Promise<any[]> =>
    (await t.request('GET', '/sync?since=0&limit=1000', { token: phone })).body.changes
      .filter((c: any) => c.type === type)
      .map((c: any) => c.record);
  const live = async (type: string) => (await pull(type)).filter((r) => !r.deleted);
  const stored = async (type: string, id: string) => (await pull(type)).find((r) => r.id === id);
  return { ...t, phone, claude, push, pull, live, stored, at };
}

describe("the rules are the app's", () => {
  it('ids', () => {
    for (const { shelf, item, season, episode, id } of fixtures.ids) {
      expect(
        shelf ? shelfId(shelf === 'films' ? 'film' : shelf) : partId(item, season, episode ?? null),
      ).toBe(id);
    }
  });

  it('spelling', () => {
    for (const { text, folded } of fixtures.fold) expect(foldText(text)).toBe(folded);
  });

  it.each(fixtures.progress as any[])('progress: $name', (f) => {
    const parts = f.parts.map(
      (p: any): Part => ({
        season: p.season,
        episode: p.episode ?? null,
        title: '',
        notes: '',
        rating: p.rating ?? null,
        episodeCount: p.episodes ?? null,
      }),
    );
    const item = { season: f.season ?? null, episode: f.episode ?? null };
    const all = progressAllWatched(item, parts);
    expect(all && [all.season, all.episode]).toEqual(f.all);
    expect(averageEpisodeRating(parts)).toBe(f.average);
    expect(averageEpisodeRating(parts, 1)).toBe(f.averageOfFirst);
    expect(
      [[1, 1], [1, 5], [2, 11], [4, 1]].map(([s, e]) => episodeWatched(item, s!, e!)),
    ).toEqual(f.watched);
  });

  // Clocks change during these 60 days in the last two.
  it.each(fixtures.plans as any[])('new episodes: $name', ({ now, rule, minutes, remind, plan }) => {
    for (const zone of ['Asia/Baghdad', 'UTC', 'America/New_York', 'Europe/London']) {
      const [date, time] = now.split('T');
      const [h, m] = time.split(':').map(Number);
      const ms = atLocalTime(date, h * 60 + m, zone);
      const item = toItem({
        id: 'frieren',
        updatedAt: '2026-10-01T00:00:00.000Z',
        deleted: false,
        title: 'Frieren',
        schedule: { rule, minutes, remind },
      });
      const made = (remind ? seriesSource(item, localTime(ms, zone).date) : []).flatMap(
        ({ task, reminders }) =>
          planTask(task, reminders, { now: ms, zone, allDayMinutes: 540 }).map((p) => {
            const at = localTime(p.fireAt, zone);
            return {
              key: p.key,
              taskId: task.id,
              fireAt: `${at.date}T${timeText(at.minutes)}`,
              occurrence: p.occurrence,
            };
          }),
      );
      expect(made, zone).toEqual(plan);
    }
  });
});

describe('the permission', () => {
  const names = async (t: Awaited<ReturnType<typeof connectorApp>>, token: string) =>
    ((await (await t.rpc(token, 'tools/list')).json()) as any).result.tools.map((x: any) => x.name);

  it('is a box on the sign-in page, not ticked, that says what is asked for, in both languages', async () => {
    const t = await connectorApp();
    const page = async (scope: string | undefined, language: string) =>
      (
        await t.on.request(
          `/oauth/authorize?${new URLSearchParams(t.params('v'.repeat(43), { scope }))}`,
          { headers: { 'accept-language': language } },
        )
      ).text();
    const box = '<input type="checkbox" name="more" value="yes">';
    for (const [scope, english, arabic] of [
      [undefined, 'Lists and semesters too', 'القوائم والفصول الدراسية أيضًا'],
      [allScopes, 'Lists and semesters too', 'القوائم والفصول الدراسية أيضًا'],
      [listScopes, 'Lists too', 'القوائم أيضًا'],
      ['tasks:read semesters:read', 'Semesters too', 'الفصول الدراسية أيضًا'],
    ] as const) {
      expect(await page(scope, 'en')).toContain(`${box} ${english}<br>`);
      expect(await page(scope, 'ar')).toContain(`${box} ${arabic}<br>`);
    }
    expect(await page(listScopes, 'en')).not.toMatch(/grades|attendance/);
    expect(await page('tasks:read tasks:write', 'en')).not.toContain('name="more"');
    // Never without the tasks.
    expect(await page('tasks:write lists:read', 'en')).not.toContain('name="more"');
  });

  it('stays ticked when the password was wrong', async () => {
    const t = await connectorApp();
    const again = await t.approve(t.params('v'.repeat(43)), { secret: 'wrong', more: true });
    expect(again.status).toBe(403);
    expect(await again.text()).toContain('name="more" value="yes" checked');
  });

  it('without it nothing of the lists can be seen or called', async () => {
    const t = await claudeAndPhone();
    await t.push(['list', 'l', { name: 'later', type: 'watchLater' }]);
    const { access_token: token, scope } = await t.connect();
    expect(scope).toBe('tasks:read tasks:write');
    expect(await names(t, token)).toHaveLength(14);
    const before = await t.rows('records', 1);
    for (const [tool, args] of [
      ['get_lists', {}],
      ['list_items', {}],
      ['create_watch_later_list', { name: 'x' }],
      ['delete_list_entry', { kind: 'watch_later_list', id: 'l' }],
      ['list_semesters', {}],
      ['create_semester', { name: 'x', start: '2026-10-01', end: '2027-01-31' }],
    ] as const) {
      expect(await t.call(token, tool, args)).toHaveProperty('error');
    }
    expect(await t.rows('records', 1)).toEqual(before);
  });

  it('a page that was not asked for it cannot give it', async () => {
    const t = await connectorApp();
    const verifier = 'v'.repeat(43);
    const approved = await t.approve(t.params(verifier, { scope: 'tasks:read tasks:write' }), {
      more: true,
    });
    const tokens = (await (await t.exchange(t.codeOf(approved), verifier)).json()) as any;
    expect(tokens.scope).toBe('tasks:read tasks:write');
  });

  it('read only: sees the lists and changes nothing', async () => {
    const t = await connectorApp();
    const { access_token: token, scope } = await t.connect('owner', 'read', true);
    expect(scope).toBe('tasks:read lists:read semesters:read');
    expect(await names(t, token)).toHaveLength(10);
    expect(await t.call(token, 'get_lists')).toMatchObject({ series: { total: 0 } });
    expect(await t.call(token, 'create_watch_later_list', { name: 'x' })).toHaveProperty('error');
  });

  it('a connection that was given the lists only does not get the semesters', async () => {
    const t = await connectorApp();
    const verifier = 'v'.repeat(43);
    const approved = await t.approve(t.params(verifier, { scope: listScopes }), { more: true });
    const { access_token: token, scope } = (await (
      await t.exchange(t.codeOf(approved), verifier)
    ).json()) as any;
    expect(scope).toBe(listScopes);
    expect(await names(t, token)).toHaveLength(23);
    expect(await t.call(token, 'list_semesters')).toHaveProperty('error');
  });

  it('with it: every tool, and refreshing keeps it', async () => {
    const t = await connectorApp();
    const { access_token, refresh_token, scope } = await t.connect('owner', 'write', true);
    expect(scope).toBe(allScopes);
    expect(await names(t, access_token)).toHaveLength(35);
    expect((await (await t.refresh(refresh_token)).json()) as any).toMatchObject({ scope: allScopes });
  });
});

describe('adding', () => {
  it('a series: the records the app itself would write', async () => {
    const t = await claudeAndPhone();
    const made = await t.claude('create_list_item', {
      type: 'anime',
      title: '  Frieren ',
      seasons: [28, null],
      recommended_by: 'Sara',
    });
    expect(made).toMatchObject({
      title: 'Frieren',
      type: 'anime',
      status: 'planned',
      watched_up_to: null,
      seasons: [
        { season: 1, episodes: 28 },
        { season: 2, episodes: null },
      ],
    });
    const [list] = await t.live('list');
    expect(list).toMatchObject({ id: shelfId('anime'), name: 'Anime', type: 'anime' });
    const [item] = await t.live('listItem');
    expect(item).toMatchObject({ id: made.id, listId: list.id, recommendedBy: 'Sara', sortOrder: 0 });
    const parts = await t.live('listPart');
    expect(parts.map((p) => p.id).sort()).toEqual([partId(made.id, 1, null), partId(made.id, 2, null)].sort());
    for (const [type, made] of [['list', list], ['listItem', item], ['listPart', parts[0]]] as const) {
      expect(Object.keys(made).sort(), type).toEqual(Object.keys(samples[type]!).sort());
    }
  });

  it('a second one goes on the same hidden list, after the first; a film has one part', async () => {
    const t = await claudeAndPhone();
    await t.claude('create_list_item', { type: 'film', title: 'Dune' });
    const second = await t.claude('create_list_item', { type: 'film', title: 'Dune 2', status: 'completed' });
    expect(second).toMatchObject({
      type: 'film',
      status: 'completed',
      seasons: [{ season: 1, episodes: 1 }],
      watched_up_to: { season: 1, episode: 1 },
    });
    expect(await t.live('list')).toHaveLength(1);
    expect((await t.live('listItem')).map((i) => i.sortOrder).sort()).toEqual([0, 1]);
    const twice = await t.claude('create_list_item', { type: 'film', title: 'dune' });
    expect(twice.note).toContain('already an item with this title');
  });

  it('a hidden list that was deleted comes back, and wins over a clock that runs ahead', async () => {
    const t = await claudeAndPhone();
    const ahead = t.at(t.clock.now + 3_600_000);
    await t.push(['list', shelfId('series'), { name: 'Series', type: 'series', deleted: true }, ahead]);
    await t.claude('create_list_item', { type: 'series', title: 'Dark' });
    const list = await t.stored('list', shelfId('series'));
    expect(list.deleted).toBe(false);
    expect(Date.parse(list.updatedAt)).toBeGreaterThan(Date.parse(ahead));
  });

  it('Watch later: finds the only list, and asks when there are several or none', async () => {
    const t = await claudeAndPhone();
    const add = (extra: object = {}) =>
      t.claude('create_list_item', { type: 'watch_later', title: 'Dune', kind: 'film', ...extra });
    expect((await add()).error).toContain('create_watch_later_list');
    const list = await t.claude('create_watch_later_list', { name: 'With Sara' });
    expect(await add({ priority: 'high' })).toMatchObject({
      type: 'watch_later',
      list: { id: list.id, name: 'With Sara' },
      kind: 'film',
      priority: 'high',
    });
    expect((await t.live('listItem'))[0]).toMatchObject({ kind: 'films', listId: list.id });
    expect((await t.claude('create_watch_later_list', { name: 'with sara' })).error).toContain(list.id);
    // An old checklist counts as one.
    await t.push(['list', 'old', { name: 'Old', type: 'custom', sortOrder: 9 }]);
    expect((await add()).error).toContain('several');
    expect(await add({ list_id: 'old' })).toMatchObject({ list: { name: 'Old' } });
    expect((await t.claude('get_lists')).watch_later).toEqual([
      { id: list.id, name: 'With Sara', items: 1 },
      { id: 'old', name: 'Old', items: 1 },
    ]);
  });

  it('refuses what makes no sense, and then writes nothing', async () => {
    const t = await claudeAndPhone();
    const before = await t.rows('records', 1);
    for (const args of [
      { type: 'film', title: 'Dune', seasons: [1] },
      { type: 'series', title: 'Dark', parts: 2 },
      { type: 'series', title: 'Dark', list_id: 'x' },
      { type: 'series', title: '  ' },
      { type: 'watch_later', title: 'x', status: 'watching' },
      { type: 'watch_later', title: 'x', list_id: shelfId('series') },
      { type: 'book', title: 'x' },
    ]) {
      expect(await t.claude('create_list_item', args), JSON.stringify(args)).toHaveProperty('error');
    }
    expect(await t.rows('records', 1)).toEqual(before);
  });
});

describe('changing', () => {
  /** A series with two seasons that the phone made. */
  async function series() {
    const t = await claudeAndPhone();
    const shelf = shelfId('series');
    await t.push(
      ['list', shelf, { name: 'Series', type: 'series', colorValue: 1, sortOrder: 0 }],
      ['listItem', 'dark', { listId: shelf, title: 'Dark', status: 'planned', createdAt: t.at(), fromTheFuture: 1 }],
      ['listPart', partId('dark', 1, null), { itemId: 'dark', kind: 'season', season: 1, episodeCount: 10 }],
      ['listPart', partId('dark', 2, null), { itemId: 'dark', kind: 'season', season: 2, episodeCount: 8 }],
    );
    const episodes = (args: object) => t.claude('update_episodes', { item_id: 'dark', ...args });
    const update = (args: object) => t.claude('update_list_item', { item_id: 'dark', ...args });
    return { ...t, episodes, update };
  }

  it('what was watched: up to an episode, a whole season, or nothing', async () => {
    const t = await series();
    expect(await t.episodes({ watched_up_to: { season: 1, episode: 3 } })).toMatchObject({
      status: 'watching',
      watched_up_to: { season: 1, episode: 3 },
    });
    expect(await t.stored('listItem', 'dark')).toMatchObject({ season: 1, episode: 3, fromTheFuture: 1 });
    expect(await t.episodes({ watched_up_to: { season: 2 } })).toMatchObject({
      watched_up_to: { season: 2, episode: 8 },
    });
    expect((await t.episodes({ watched_up_to: { season: 2, episode: 9 } })).error).toContain('8 episodes');
    expect((await t.episodes({ watched_up_to: { season: 3 } })).error).toContain("isn't known");
    expect(await t.episodes({ watched_up_to: null })).toMatchObject({ watched_up_to: null });
  });

  it('ratings are stars; an episode without rating and notes is not kept', async () => {
    const t = await series();
    await t.episodes({
      seasons: [{ season: 1, rating: 4.5 }],
      episodes: [
        { season: 1, episode: 1, rating: 5, notes: 'the cave' },
        { season: 1, episode: 2, rating: 2.5 },
      ],
    });
    expect(await t.stored('listPart', partId('dark', 1, 1))).toMatchObject({ rating: 10, notes: 'the cave' });
    expect(await t.claude('get_list_item', { item_id: 'dark' })).toMatchObject({
      average_episode_rating: 3.8,
      seasons: [
        {
          season: 1,
          episodes: 10,
          rating: 4.5,
          rated_or_noted: [
            { episode: 1, rating: 5, notes: 'the cave' },
            { episode: 2, rating: 2.5 },
          ],
        },
        { season: 2, rated_or_noted: [] },
      ],
    });
    await t.episodes({ episodes: [{ season: 1, episode: 1, rating: null }, { season: 1, episode: 2, rating: null }] });
    expect(await t.stored('listPart', partId('dark', 1, 1))).toMatchObject({ deleted: false, rating: null });
    expect((await t.stored('listPart', partId('dark', 1, 2))).deleted).toBe(true);
    // The same record comes back, without what it had.
    await t.episodes({ episodes: [{ season: 1, episode: 2, notes: 'again' }] });
    expect(await t.stored('listPart', partId('dark', 1, 2))).toMatchObject({ deleted: false, rating: null, notes: 'again' });
    for (const rating of [0, 5.5, 3.3]) {
      expect(await t.update({ rating })).toHaveProperty('error');
    }
  });

  it('the number of seasons, as on its page in the app', async () => {
    const t = await series();
    await t.episodes({ watched_up_to: { season: 2, episode: 4 }, episodes: [{ season: 2, episode: 1, rating: 3 }] });
    const more = await t.episodes({ season_count: 4 });
    expect(more.seasons.map((s: any) => s.episodes)).toEqual([10, 8, 8, 8]);
    const fewer = await t.episodes({ season_count: 1 });
    expect(fewer.seasons).toHaveLength(1);
    expect(fewer.watched_up_to).toEqual({ season: 1, episode: 10 });
    expect((await t.live('listPart')).map((p) => p.season)).toEqual([1]);
  });

  it('completed marks every episode', async () => {
    const t = await series();
    expect(await t.update({ status: 'completed', rating: 5 })).toMatchObject({
      status: 'completed',
      rating: 5,
      watched_up_to: { season: 2, episode: 8 },
    });
    expect(await t.stored('listItem', 'dark')).toMatchObject({ status: 'completed', rating: 10 });
    expect(await t.update({ status: 'on_hold' })).toMatchObject({ status: 'on_hold' });
    expect((await t.stored('listItem', 'dark')).status).toBe('onHold');
  });

  it('when new episodes come', async () => {
    const t = await series();
    const given = { first_date: '2026-11-06', time: '20:00', repeat: { frequency: 'weekly' }, remind: false };
    expect((await t.update({ new_episodes: given })).new_episodes).toEqual({
      repeat: { frequency: 'weekly' },
      next_date: '2026-11-06',
      time: '20:00',
      remind: false,
    });
    expect((await t.stored('listItem', 'dark')).schedule).toEqual({
      rule: 'DTSTART=20261106;FREQ=WEEKLY',
      minutes: 1200,
      remind: false,
    });
    expect((await t.claude('list_items', { gets_new_episodes: true })).items).toMatchObject([
      { id: 'dark', new_episodes: { next_date: '2026-11-06', time: '20:00' } },
    ]);
    expect(await t.update({ new_episodes: { ...given, time: '25:00' } })).toHaveProperty('error');
    expect(await t.update({ new_episodes: { ...given, first_date: '2026-02-30' } })).toHaveProperty('error');
    expect((await t.update({ new_episodes: null })).new_episodes).toBeNull();
  });

  it('starting a Watch later entry moves it to the titles', async () => {
    const t = await claudeAndPhone();
    const list = await t.claude('create_watch_later_list', { name: 'Later' });
    const { id } = await t.claude('create_list_item', { type: 'watch_later', title: 'Dune', notes: 'IMAX' });
    expect(await t.claude('update_list_item', { item_id: id, status: 'watching' })).toHaveProperty('error');
    expect(await t.claude('update_episodes', { item_id: id, season_count: 1 })).toHaveProperty('error');
    expect(await t.claude('update_list_item', { item_id: id, start_watching_as: 'film' })).toMatchObject({
      type: 'film',
      status: 'watching',
      notes: 'IMAX',
    });
    expect(await t.stored('listItem', id)).toMatchObject({ listId: shelfId('film'), kind: 'films' });
    expect((await t.claude('list_items', { list_id: list.id })).items).toEqual([]);
    expect(await t.claude('update_list_item', { item_id: id, start_watching_as: 'film' })).toHaveProperty('error');
  });

  it('refuses a change without anything in it, or of something that is not there', async () => {
    const t = await series();
    const before = await t.rows('records', 1);
    expect((await t.update({})).error).toContain('Nothing to change');
    expect((await t.episodes({})).error).toContain('Nothing to change');
    expect((await t.update({ watched_on: '2026-10-30' })).error).toContain('only with film');
    expect((await t.update({ priority: 'high' })).error).toContain('watch_later');
    expect((await t.claude('update_list_item', { item_id: 'nope', title: 'x' })).error).toContain('No such item');
    expect(await t.rows('records', 1)).toEqual(before);
  });
});

describe('deleting and bringing back', () => {
  it('an item with its seasons; what was deleted before stays deleted', async () => {
    const t = await claudeAndPhone();
    const { id } = await t.claude('create_list_item', { type: 'series', title: 'Dark', seasons: [10, 8] });
    await t.claude('update_episodes', { item_id: id, episodes: [{ season: 2, episode: 1, rating: 4 }] });
    t.clock.now += 1000;
    await t.claude('update_episodes', { item_id: id, season_count: 1 });
    t.clock.now += 1000;
    expect(await t.claude('delete_list_entry', { kind: 'item', id })).toEqual({ id, title: 'Dark', deleted: true });
    expect([await t.live('listItem'), await t.live('listPart')]).toEqual([[], []]);
    expect((await t.claude('update_list_item', { item_id: id, title: 'x' })).error).toContain('restore_list_entry');
    expect(await t.claude('get_list_item', { item_id: id })).toMatchObject({ deleted: true });
    t.clock.now += 1000;
    expect(await t.claude('restore_list_entry', { kind: 'item', id })).toMatchObject({
      title: 'Dark',
      seasons: [{ season: 1, episodes: 10 }],
    });
    expect(await t.live('listPart')).toHaveLength(1);
  });

  it('a list with everything on it, also one that was deleted in the app', async () => {
    const t = await claudeAndPhone();
    const gone = t.at();
    await t.push(
      ['list', 'l', { name: 'Later', type: 'watchLater', deleted: true }, gone],
      ['listItem', 'a', { listId: 'l', title: 'A', createdAt: gone, deleted: true }, gone],
      ['listItem', 'b', { listId: 'l', title: 'B', createdAt: gone, deleted: true }, t.at(t.clock.now - 5000)],
    );
    t.clock.now += 1000;
    expect((await t.claude('restore_list_entry', { kind: 'item', id: 'a' })).error).toContain('id l');
    expect(await t.claude('restore_list_entry', { kind: 'watch_later_list', id: 'l' })).toEqual({
      id: 'l',
      name: 'Later',
      items: 1,
    });
    expect((await t.live('listItem')).map((i) => i.id)).toEqual(['a']);
    t.clock.now += 1000;
    await t.claude('delete_list_entry', { kind: 'watch_later_list', id: 'l' });
    // One stamp for all of it: by that, Undo and restore find it.
    const [list, a] = [await t.stored('list', 'l'), await t.stored('listItem', 'a')];
    expect([list.deleted, a.deleted, a.updatedAt]).toEqual([true, true, list.updatedAt]);
  });

  it('the hidden lists of the titles cannot be deleted', async () => {
    const t = await claudeAndPhone();
    await t.claude('create_list_item', { type: 'series', title: 'Dark' });
    const id = shelfId('series');
    expect((await t.claude('delete_list_entry', { kind: 'watch_later_list', id })).error).toContain('No such');
    expect(await t.live('list')).toHaveLength(1);
  });

  it('says so when it is too much for one time, and deletes nothing', async () => {
    const t = await claudeAndPhone();
    await t.push(['list', 'l', { name: 'Later', type: 'watchLater' }]);
    for (const from of [0, 300]) {
      await t.push(
        ...Array.from({ length: 300 }, (_, i): [string, string, object] => [
          'listItem',
          `i${from + i}`,
          { listId: 'l', title: `T${from + i}`, createdAt: t.at() },
        ]),
      );
    }
    expect((await t.claude('delete_list_entry', { kind: 'watch_later_list', id: 'l' })).error).toContain('too much');
    expect(await t.live('list')).toHaveLength(1);
  });
});

describe('finding', () => {
  it('by type, status, favourite and text in any spelling; pages follow each other', async () => {
    const t = await claudeAndPhone();
    const shelf = shelfId('anime');
    await t.push(
      ['list', shelf, { name: 'Anime', type: 'anime' }],
      ['list', 'l', { name: 'Later', type: 'watchLater' }],
      ['list', 'gone', { name: 'Gone', type: 'watchLater', deleted: true }],
      ...['أحمد', 'Bleach', 'Clannad', 'Death Note', 'Erased'].map(
        (title, i): [string, string, object] => [
          'listItem',
          `i${i}`,
          { listId: shelf, title, status: i % 2 ? 'watching' : 'planned', rating: i || null, favourite: i === 1, createdAt: t.at(t.clock.now - i * 1000) },
        ],
      ),
      ['listItem', 'later', { listId: 'l', title: 'Dune', createdAt: t.at() }],
      ['listItem', 'orphan', { listId: 'gone', title: 'Orphan', createdAt: t.at() }],
    );
    const ids = async (args: object) => (await t.claude('list_items', args)).items.map((i: any) => i.id);
    expect(await ids({})).toEqual(['i1', 'i2', 'i3', 'later', 'i4', 'i0']);
    expect(await ids({ type: ['anime'], status: ['watching'] })).toEqual(['i1', 'i3']);
    expect(await ids({ status: ['planned'] })).toEqual(['i2', 'i4', 'i0']);
    expect(await ids({ text: 'احمد' })).toEqual(['i0']);
    expect(await ids({ favourite: true })).toEqual(['i1']);
    expect(await ids({ type: ['watch_later'] })).toEqual(['later']);
    for (const sort of ['title', 'rating', 'newest']) {
      const all = await ids({ sort });
      const paged: string[] = [];
      let cursor: string | undefined;
      do {
        const page = await t.claude('list_items', { sort, limit: 4, ...(cursor ? { cursor } : {}) });
        expect(page.total).toBe(6);
        paged.push(...page.items.map((i: any) => i.id));
        cursor = page.next_cursor;
      } while (cursor);
      expect(paged, sort).toEqual(all);
    }
    expect(await t.claude('list_items', { cursor: 'x' })).toHaveProperty('error');
    expect(await t.claude('get_lists')).toMatchObject({
      anime: { total: 5, planned: 3, watching: 2 },
      films: { total: 0 },
      watch_later: [{ id: 'l', items: 1 }],
    });
  });
});
