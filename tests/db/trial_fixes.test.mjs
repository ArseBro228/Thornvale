// v0.38.9: what the full trial with the heroes of the old game found.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, clime } from './helpers.mjs';

useDb();
const one = async (s, p) => (await sql(s, p))[0];
const logs = async (p) => (await sql(`select body from public.adventure_log where character_id = $1 order by id`, [p.heroId])).map((r) => r.body);

/** A hero at work in a dark land whose health is used up "now", with the next try due at `due`. */
async function worker(name, due) {
  await clime({ night: true });
  const p = await Player.create(name);
  const z = await one(`select z.id from public.zones z join public.regions r on r.id = z.region
    where z.gather = 'herbs' and r.open and r.gloom >= 2 and not public.zone_safe(z) order by z.min_level, z.id limit 1`);
  await sql(`update public.characters set level = 40, gold = 1000 where id = $1`, [p.heroId]);
  await p.moveTo(z.id);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)), hp_updated_at = now() where id = $1`, [p.heroId]);
  await p.call('gather', { p_times: 0 });
  await sql(`update public.characters set hp = 1, hp_updated_at = now() - interval '3 hours', watch_at = now() - interval '30 seconds', action_ends_at = now() + $2::interval,
    gather_run = gather_run || '{"tries": 40, "hits": 12, "res": {"herb_1": 12}}' where id = $1`, [p.heroId, due]);
  assert.ok((await one(`select public.hp_at($1, now()) hp`, [p.heroId])).hp <= 0, 'no health left by now');
  // This request had no time left for the work itself.
  await sql(`create or replace function public.gather_finish(cid uuid) returns boolean language sql as 'select true'`);
  await sql(`select public.night_watch($1)`, [p.heroId]);
  return { p, zone: z.id, h: await p.hero() };
}

test('a night of gathering that is still being worked out is not cut short by the night watch', async () => {
  const { p, zone, h } = await worker('Tfbehind', '-2 hours');
  assert.equal(h.action, 'gather');
  assert.equal(h.location, zone);
  assert.equal(Number(h.gold), 1000);
  assert.ok(!(await logs(p)).some((l) => /Lamp-wardens/.test(l)));
});

test('a hero felled by the dark at work hears what was gathered', async () => {
  const { p, zone, h } = await worker('Tffelled', '10 seconds');
  assert.equal(h.action, null);
  assert.notEqual(h.location, zone);
  const l = await logs(p);
  assert.ok(l.some((x) => /You gathered 12 ×/.test(x)), l.join('\n'));
  assert.ok(l.some((x) => /Lamp-wardens/.test(x)), l.join('\n'));
});

test('a settlement needs land: on open water the usual answer comes back', async () => {
  const p = await Player.create('Tfsea');
  await sql(`update public.characters set level = 40, gold = 1000000 where id = $1`, [p.heroId]);
  await sql(`update public.characters set side = 'valdremar', location = 'hearthmoor', city_spot = 'hm_guildhall', walk_to = null where id = $1`, [p.heroId]);
  await p.call('guild_found', { p_name: 'Trial Masons', p_tag: 'TRM', p_motto: '' });
  const sea = await one(`select id from public.zones where region is null and id like 'sea_%' order by id limit 1`);
  await sql(`update public.characters set location = $2 where id = $1`, [p.heroId, sea.id]);
  await assert.rejects(p.call('settlement_build', { p_type: 'camp', p_name: null, p_x: null, p_y: null }), /must hold this land/);
});

test('a report about a message in an unknown channel and an empty message get the usual answer', async () => {
  const p = await Player.create('Tfreport');
  await assert.rejects(p.call('report_chat', { p_channel: 'nowhere', p_id: 1, p_reason: 'spam' }), /That message is gone/);
  await assert.rejects(p.call('send_chat', { p_body: null }), /1-280 characters/);
});
