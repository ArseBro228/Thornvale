// v0.33.3: the war stamp in the heartbeat and the sieges list behind the war badge.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const LAND = 'lisle_fens';
async function guild(name, tag, side) {
  const [{ id }] = await sql(`insert into public.guilds (name, tag, side, treasury) values ($1, $2, $3, 100000) returning id`, [name, tag, side]);
  return id;
}
async function member(name, gid) {
  const p = await Player.create(name);
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'leader')`, [gid, p.heroId]);
  await sql(`update public.characters set level = 40, gold = 100000, seen_at = now() where id = $1`, [p.heroId]);
  const [{ id }] = await sql(`select id from public.zones where region = $1 and not city and settlement is null order by id limit 1`, [LAND]);
  await p.moveTo(id);
  return p;
}

test('the war stamp changes with our wars and sieges; war_state lists our sieges', async () => {
  await sql(`delete from public.sieges where region = $1`, [LAND]);
  const att = await guild('Badge Lances', 'BDLN', 'sunreach');
  const def = await guild('Badge Holders', 'BDHD', 'kaldmark');
  const a = await member('Badgelance', att);
  const d = await member('Badgeholder', def);
  const loner = await Player.create('Badgeloner');
  await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2, owner_name = 'x', owner_since = now() - interval '5 days' where id = $1`, [LAND, def]);
  const stamp = async (p) => (await p.call('pulse')).war;
  assert.equal(await stamp(loner), '-');
  const s0 = await stamp(d);
  await a.call('war_declare', { p_guild: def, p_claims: [LAND], p_hours: 3 });
  const s1 = await stamp(d);
  assert.notEqual(s1, s0);
  assert.match(s1, /mobilising/);
  await sql(`update public.guild_wars set opens_at = now() - interval '1 second'`);
  await sql('select public.war_settle()');
  const s2 = await stamp(d);
  assert.match(s2, /open/);
  await a.call('siege_declare', { p_region: LAND });
  const s3 = await stamp(d);
  assert.notEqual(s3, s2);
  const st = await d.call('war_state');
  assert.equal(st.sieges.length, 1);
  assert.equal(st.sieges[0].attacking, false);
  assert.equal(st.sieges[0].region, LAND);
  assert.equal((await a.call('war_state')).sieges[0].attacking, true);
  const [{ ok }] = await sql(`select has_function_privilege('authenticated', 'public.war_stamp(uuid)', 'execute') ok`);
  assert.equal(ok, false);
});
