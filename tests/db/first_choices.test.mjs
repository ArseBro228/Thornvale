// The first choices of a new hero (0337): sides_people() tells where the people are, in numbers and without a name.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

/** A sworn hero who was here so many days ago. */
async function hero(name, side, days = 0) {
  const p = await Player.create(name);
  await sql(`update public.characters set side = $2, level = 20 where id = $1`, [p.heroId, side]);
  await sql(`insert into public.hero_visits (character_id, last_at) values ($1, now() - make_interval(days => $2)) on conflict (character_id) do update set last_at = excluded.last_at`, [p.heroId, days]);
  return p;
}
const letters = (n) => String(n).replace(/\d/g, (d) => 'abcdefghij'[d]);
let guilds = 0;
async function guild(side, open, members, independent = false) {
  const id = (await sql(`insert into public.guilds (name, tag, side, open, independent) values ('Guild ' || $1, $2, $3, $4, $5) returning id`, [letters(++guilds) + 'x', `G${guilds}`, side, open, independent]))[0].id;
  for (const [i, m] of members.entries()) await sql(`insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, $3)`, [m.heroId, id, i ? 'member' : 'leader']);
  return id;
}
/** The database a test starts from may hold heroes already: what this test adds is the difference. */
const gain = (a, b, side) => Object.fromEntries(['heroes', 'guilds', 'open'].map((k) => [k, (b[side]?.[k] ?? 0) - (a[side]?.[k] ?? 0)]));

test('a side has the heroes of the last two weeks, and none who stayed away longer', async () => {
  const me = await Player.create('Chooser');
  const before = await me.call('sides_people');
  await hero('Hera', 'varnholt'); await hero('Horst', 'varnholt', 13); await hero('Hugo', 'varnholt', 15); await hero('Sana', 'sunreach', 3);
  const now = await me.call('sides_people');
  assert.deepEqual(gain(before, now, 'varnholt'), { heroes: 2, guilds: 0, open: 0 });
  assert.deepEqual(gain(before, now, 'sunreach'), { heroes: 1, guilds: 0, open: 0 });
});

test('a guild counts while somebody of it is here, and takes newcomers while it is open and has room', async () => {
  const me = await Player.create('Chooser');
  const before = await me.call('sides_people');
  await guild('kaldmark', true, [await hero('Alba', 'kaldmark'), await hero('Bero', 'kaldmark', 40)]);
  await guild('kaldmark', false, [await hero('Cora', 'kaldmark', 2)]);
  await guild('kaldmark', true, [await hero('Dido', 'kaldmark', 40)]);   // open, but nobody has been there for weeks
  assert.deepEqual(gain(before, await me.call('sides_people'), 'kaldmark'), { heroes: 2, guilds: 2, open: 1 });
  // the last place is taken: nobody can join it now
  const [{ max }] = await sql('select public.guild_max_members() max');
  const crowd = []; for (let i = 0; i < max; i++) crowd.push(await hero(`Crowd${letters(i + 10)}`, 'duskmere', 1));
  await guild('duskmere', true, crowd.slice(0, max - 1));
  assert.deepEqual(gain(before, await me.call('sides_people'), 'duskmere'), { heroes: max, guilds: 1, open: 1 });
  await sql(`insert into public.guild_members (character_id, guild_id, rank) select $1, guild_id, 'member' from public.guild_members where character_id = $2`, [crowd[max - 1].heroId, crowd[0].heroId]);
  assert.deepEqual(gain(before, await me.call('sides_people'), 'duskmere'), { heroes: max, guilds: 1, open: 0 });
});

test('a guild of the free city is there also when all its heroes swore to other sides', async () => {
  const me = await Player.create('Chooser');
  const before = await me.call('sides_people');
  await guild('ashcross', true, [await hero('Egon', 'valdremar')], true);
  assert.deepEqual(gain(before, await me.call('sides_people'), 'ashcross'), { heroes: 0, guilds: 1, open: 1 });
});

test('heroes of the Test lab are no people, and the answer holds nothing but numbers', async () => {
  const me = await Player.create('Chooser');
  const before = await me.call('sides_people');
  const bot = await hero('Botty', 'sylvarran');
  await sql(`insert into public.lab_bots (character_id, user_id, n) values ($1, $2, 9001)`, [bot.heroId, bot.userId]);
  await guild('sylvarran', true, [await hero('Fern', 'sylvarran')]);
  const now = await me.call('sides_people');
  assert.deepEqual(gain(before, now, 'sylvarran'), { heroes: 1, guilds: 1, open: 1 });
  const sides = new Set((await sql('select id from public.sides')).map((r) => r.id));
  for (const [side, row] of Object.entries(now)) {
    assert.ok(sides.has(side), side);
    assert.deepEqual(Object.keys(row).sort(), ['guilds', 'heroes', 'open']);
    for (const n of Object.values(row)) assert.equal(typeof n, 'number');
  }
});

test('the story of the isle, the initiations and the fight log speak to the player with one word in Ukrainian', async () => {
  const vy = "(^|[^а-яіїєґ’'])(ви|вас|вам|вами|ваш|ваша|ваше|ваші|вашого|вашої|вашому|вашій|вашу|вашим|вашими|ваших)([^а-яіїєґ’']|$)";
  const intros = await sql(`select q.id from public.quests q join public.translations t on t.lang = 'ua' and t.section = 'content' and t.key = q.intro
    where (q.id like 'story\\_%' or q.id like 'init\\_%') and lower(t.text) ~ $1`, [vy]);
  assert.deepEqual(intros, []);
  // only lines about several people at once, or about the two sides of a fight, say "ви"
  const log = await sql(`select key from public.translations where lang = 'ua' and section = 'code' and key like 'l\\_%' and lower(text) ~ $1 order by key`, [vy]);
  assert.deepEqual(log.map((r) => r.key).filter((k) => !['l_answer_back', 'l_combo_duet', 'l_fall_back_apart', 'l_gi_faces', 'l_gi_ledge_bad', 'l_gi_share', 'l_party_away', 'l_soul_side'].includes(k)), []);
});
