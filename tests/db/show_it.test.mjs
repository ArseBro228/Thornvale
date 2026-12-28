// 0340: a piece of your own in the chat.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { db, useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? {})[0];
const rested = (p) => sql('update public.characters set last_chat_at = null where id = $1', [p.heroId]);
/** A sword of this hero's, with a history worth showing. */
const sword = (p) => one(`insert into public.inventory (character_id, item_id, quality, quality_mult, rarity, bonus)
  select $1, id, 'fine', 1.1, 'epic', '{"str": 7}'::jsonb from public.item_templates where slot = 'weapon' and min_level = 1 and req_str <= 5 and base_id is null order by id limit 1 returning id`, [p.heroId]);
const last = async (table) => (await sql(`select * from public.${table} order by id desc limit 1`))[0];
/** What the player's own client gets from a table (row level security applies). */
async function reads(p, q, v = []) {
  await db.query('savepoint rd');
  try {
    await db.query('set local role authenticated');
    await db.query(`select set_config('request.jwt.claim.sub', $1, true)`, [p.userId]);
    return (await db.query(q, v)).rows;
  } finally { await db.query('set local role postgres'); await db.query('release savepoint rd'); }
}
const guild = async (tag, ...who) => {
  const g = await one(`insert into public.guilds (name, tag) values ($1, $2) returning id`, [`Guild ${tag}`, tag]);
  for (const p of who) await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'member')`, [g, p.heroId]);
  return g;
};
const party = async (a, b) => {
  await a.call('party_invite', { p_name: (await b.hero()).name });
  await b.call('party_accept', { p_party: (await b.call('party_state')).invites[0].party_id });
};

test('a piece of your own goes with the line: its name and rarity for all, its card for whoever taps it', async () => {
  const [a, b] = [await Player.create('Shower'), await Player.create('Seer')];
  const id = await sword(a);
  await a.call('send_chat', { p_body: 'look at this', p_item: id });
  const m = await last('chat_messages');
  const name = await one('select public.inv_name(i, t) from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = $1', [id]);
  assert.equal(m.body, 'look at this');
  assert.deepEqual(m.shown, { n: name, r: 'epic' });
  assert.deepEqual(await reads(b, 'select shown from public.chat_messages where id = $1', [m.id]), [{ shown: { n: name, r: 'epic' } }]);
  const card = await b.call('chat_item', { p_channel: 'global', p_line: Number(m.id) });
  assert.deepEqual([card.name, card.rarity, card.quality, card.bonus], [name, 'epic', 'fine', { str: 7 }]);
  assert.ok(card.item.id, 'with the whole template');
  for (const k of ['id', 'locked', 'equipped', 'acquired_at', 'maker', 'maker_id']) assert.ok(!(k in card), k);
});

test('words alone go as before, with and without the second argument', async () => {
  const a = await Player.create('Wordy');
  await a.call('send_chat', { p_body: 'only words' });
  let m = await last('chat_messages');
  assert.deepEqual([m.body, m.shown, m.item], ['only words', null, null]);
  await rested(a);
  await a.call('send_chat', { p_body: 'again', p_item: null });
  m = await last('chat_messages');
  assert.deepEqual([m.body, m.shown, m.item], ['again', null, null]);
  await assert.rejects(a.call('chat_item', { p_channel: 'global', p_line: Number(m.id) }), /That line is gone/, 'a line without a piece has no card');
});

test('a piece without a word is its name, so a client that knows only words shows something', async () => {
  const a = await Player.create('Silent');
  const id = await sword(a);
  await a.call('send_chat', { p_body: '  ', p_item: id });
  const m = await last('chat_messages');
  assert.equal(m.body, `[${m.shown.n}]`);
  await rested(a);
  await assert.rejects(a.call('send_chat', { p_body: '  ' }), /1-280 characters/, 'and nothing at all is still nothing');
});

test('only what is yours can be shown, whichever the channel', async () => {
  const [a, b] = [await Player.create('Honest'), await Player.create('Owner')];
  const theirs = await sword(b);
  await guild('SHW', a);
  await party(a, b);
  for (const fn of ['send_chat', 'place_say', 'guild_say', 'party_say']) {
    await rested(a);
    for (const id of [theirs, 999999999]) await assert.rejects(a.call(fn, { p_body: 'mine!', p_item: id }), /You can only show what is yours/, fn);
  }
  assert.equal(await one(`select count(*)::int from public.chat_messages where body = 'mine!'`), 0);
});

test('what is worn can be shown, and the card is the picture of that moment', async () => {
  const [a, b] = [await Player.create('Changer'), await Player.create('Later')];
  const id = await sword(a);
  await a.call('equip_item', { p_inventory_id: id });
  await a.call('place_say', { p_body: 'before', p_item: id });
  const m = await last('place_chat');
  const before = await b.call('chat_item', { p_channel: 'place', p_line: Number(m.id) });
  assert.equal(before.rarity, 'epic');
  await sql(`update public.inventory set rarity = 'common', bonus = '{}'::jsonb where id = $1`, [id]);
  assert.deepEqual(await b.call('chat_item', { p_channel: 'place', p_line: Number(m.id) }), before, 'the piece was changed');
  await sql('delete from public.inventory where id = $1', [id]);
  assert.deepEqual(await b.call('chat_item', { p_channel: 'place', p_line: Number(m.id) }), before, 'the piece is gone');
});

test('the card is for those who may read the line', async () => {
  const [a, b, out] = [await Player.create('Insider'), await Player.create('Mate'), await Player.create('Outsider')];
  await guild('INN', a, b);
  await guild('OUT', out);
  await party(a, b);
  const id = await sword(a);
  const said = {};
  for (const [ch, fn, table] of [['guild', 'guild_say', 'guild_chat'], ['party', 'party_say', 'party_chat'], ['place', 'place_say', 'place_chat']]) {
    await rested(a);
    await a.call(fn, { p_body: ch, p_item: id });
    said[ch] = Number((await last(table)).id);
    assert.equal((await b.call('chat_item', { p_channel: ch, p_line: said[ch] })).rarity, 'epic', ch);
  }
  await out.moveTo('mossy_hollow');
  for (const ch of Object.keys(said)) await assert.rejects(out.call('chat_item', { p_channel: ch, p_line: said[ch] }), /That line is gone/, ch);
  for (const ch of ['admin', 'nothing', '']) await assert.rejects(b.call('chat_item', { p_channel: ch, p_line: said.guild }), /That line is gone/, ch);
});

test('over the live line go the name and the rarity, never the whole picture', async () => {
  const a = await Player.create('Loud');
  const id = await sword(a);
  await sql(`create table public.said_test (topic text, event text, d jsonb);
    create or replace function public.rt_send(p_topic text, p_event text, p_payload jsonb) returns void language sql security definer set search_path = public as
      $$ insert into public.said_test values (p_topic, p_event, p_payload) $$`);
  await a.call('send_chat', { p_body: 'with', p_item: id });
  await rested(a);
  await a.call('send_chat', { p_body: 'without' });
  const said = (await sql(`select d from public.said_test where topic = 'tv:world' and event = 'chat'`)).map((r) => r.d);
  assert.equal(said.length, 2);
  assert.equal(said[0].shown.r, 'epic');
  assert.ok(!('item' in said[0]));
  assert.ok(!('shown' in said[1]), 'a line of words alone is as short as before');
});

test('a piece changes nothing about the manners of a channel: pace and mutes', async () => {
  const [a, mod] = [await Player.create('Hasty'), await Player.create('Keeper')];
  await sql('insert into public.admins (user_id) values ($1)', [mod.userId]);
  const id = await sword(a);
  await a.call('send_chat', { p_body: 'one', p_item: id });
  await assert.rejects(a.call('send_chat', { p_body: 'two', p_item: id }), /Slow down/);
  await rested(a);
  await mod.call('admin_mod_sanction', { p_char: a.heroId, p_kind: 'mute', p_minutes: 30, p_reason: 'noise' });
  for (const fn of ['send_chat', 'place_say']) await assert.rejects(a.call(fn, { p_body: '', p_item: id }), /muted for 30 more min/, fn);
});
