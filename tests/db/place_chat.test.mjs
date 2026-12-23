// v0.31.6: Location chat (migration 0225): a channel heard only by the heroes who stand in the same place.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { db, useDb, Player, sql } from './helpers.mjs';

useDb();

async function admin(name) {
  const p = await Player.create(name);
  await sql('insert into public.admins (user_id) values ($1)', [p.userId]);
  return p;
}
/** What the player's own client would get from the table (row level security applies). */
async function reads(p) {
  await db.query('savepoint rd');
  try {
    await db.query('set local role authenticated');
    await db.query(`select set_config('request.jwt.claim.sub', $1, true)`, [p.userId]);
    return (await db.query('select zone, author, body from public.place_chat order by id')).rows;
  } finally {
    await db.query('set local role postgres');
    await db.query('release savepoint rd');
  }
}
const rested = (p) => sql(`update public.characters set last_chat_at = null where id = $1`, [p.heroId]);

test('a line is heard by those who stand in the place, and by nobody else', async () => {
  const a = await Player.create('Herea');
  const b = await Player.create('Hereb');
  const c = await Player.create('Faraway');
  await c.moveTo('mossy_hollow');
  await a.call('place_say', { p_body: '  anyone at the gate?  ' });
  assert.deepEqual(await reads(b), [{ zone: 'hearthmoor', author: 'Herea', body: 'anyone at the gate?' }]);
  assert.deepEqual(await reads(a), await reads(b));
  assert.deepEqual(await reads(c), []);
  // the live topic follows the same rule
  assert.equal(await b.call('rt_can_listen', { p_topic: 'tv:place:hearthmoor' }), true);
  assert.equal(await c.call('rt_can_listen', { p_topic: 'tv:place:hearthmoor' }), false);
  assert.equal(await c.call('rt_can_listen', { p_topic: 'tv:place:mossy_hollow' }), true);
  // Global chat does not get it
  assert.equal((await sql(`select count(*)::int as n from public.chat_messages where body like '%anyone at the gate%'`))[0].n, 0);
  // a hero who walks in reads what was said there; one who leaves reads the new place
  await c.moveTo('hearthmoor');
  assert.equal((await reads(c)).length, 1);
  await b.moveTo('mossy_hollow');
  assert.deepEqual(await reads(b), []);
});

test('the same manners as the other channels: length, pace, mutes, and nobody writes to the table directly', async () => {
  const a = await admin('Placemod');
  const p = await Player.create('Chatter');
  await assert.rejects(p.call('place_say', { p_body: '   ' }), /1-280 characters/);
  await assert.rejects(p.call('place_say', { p_body: 'x'.repeat(281) }), /1-280 characters/);
  await p.call('place_say', { p_body: 'one' });
  await assert.rejects(p.call('place_say', { p_body: 'two' }), /Slow down/);
  await rested(p);
  await a.call('admin_mod_sanction', { p_char: p.heroId, p_kind: 'mute', p_minutes: 30, p_reason: 'noise' });
  await assert.rejects(p.call('place_say', { p_body: 'three' }), /muted for 30 more min/);
  const grants = await sql(`select has_table_privilege('authenticated', 'public.place_chat', 'insert') as ins,
                                   has_table_privilege('authenticated', 'public.place_chat', 'delete') as del,
                                   has_table_privilege('anon', 'public.place_chat', 'select') as anon`);
  assert.deepEqual(grants[0], { ins: false, del: false, anon: false });
  const nobody = await Player.create(null);
  await assert.rejects(nobody.call('place_say', { p_body: 'hi' }), /Create a hero/);
});

test('lines can be reported from the place, deleted by an admin and wiped with a sanction', async () => {
  const a = await admin('Placewarden');
  const p = await Player.create('Rude');
  const q = await Player.create('Polite');
  const far = await Player.create('Elsewhere');
  await far.moveTo('mossy_hollow');
  await p.call('place_say', { p_body: 'something rude' });
  const [line] = await sql(`select id from public.place_chat where author = 'Rude'`);
  await assert.rejects(far.call('report_chat', { p_channel: 'place', p_id: line.id, p_reason: 'Insults' }), /message is gone/);
  await q.call('report_chat', { p_channel: 'place', p_id: line.id, p_reason: 'Insults' });
  const [rep] = await sql(`select channel, author, body, reason from public.chat_reports where message_id = $1`, [line.id]);
  assert.deepEqual(rep, { channel: 'place', author: 'Rude', body: 'something rude', reason: 'Insults' });
  const hero = await a.call('admin_mod_hero', { p_char: p.heroId });
  assert.deepEqual(hero.lines.map((l) => [l.channel, l.body]), [['place', 'something rude']]);
  await a.call('admin_mod_delete', { p_channel: 'place', p_id: line.id });
  assert.deepEqual(await sql(`select 1 from public.place_chat where id = $1`, [line.id]), []);
  // a mute "with their lines wiped" takes the Location lines too
  await rested(p);
  await p.call('place_say', { p_body: 'more of it' });
  await a.call('admin_mod_sanction', { p_char: p.heroId, p_kind: 'mute', p_minutes: 60, p_reason: 'again', p_purge: true });
  assert.deepEqual(await sql(`select 1 from public.place_chat where character_id = $1`, [p.heroId]), []);
});

test('a place keeps its last 200 lines and nothing older than a day', async () => {
  const p = await Player.create('Keeper');
  await sql(`insert into public.place_chat (zone, author, body, created_at) values ('mossy_hollow', 'Old', 'other place', now() - interval '3 days')`);
  await sql(`insert into public.place_chat (zone, author, body, created_at)
             select 'hearthmoor', 'Old', 'line ' || g, now() - interval '2 hours' from generate_series(1, 230) g`);
  await p.call('place_say', { p_body: 'fresh' });
  const n = await sql(`select zone, count(*)::int as n from public.place_chat group by zone order by zone`);
  assert.deepEqual(n, [{ zone: 'hearthmoor', n: 201 }, { zone: 'mossy_hollow', n: 1 }]);
  await sql(`update public.place_chat set created_at = now() - interval '2 days' where author = 'Old' and zone = 'hearthmoor'`);
  await sql(`update public.characters set last_chat_at = null where id = $1`, [p.heroId]);
  await p.call('place_say', { p_body: 'fresher' });
  assert.equal((await sql(`select count(*)::int as n from public.place_chat where zone = 'hearthmoor'`))[0].n, 2);
});
