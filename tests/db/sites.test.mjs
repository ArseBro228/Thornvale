// v0.22.11: resource sites. Wild sites have roaming monsters and ambushes; towns keep safe ones; the guild that
// holds the land clears a lair and founds the works that fit the site.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql, playFight } from './helpers.mjs';

useDb();

const LAND = 'quarry_road', SITE = 'g_mine_quarry_road', HUNT = 'quarry_road_place', BEAST = 'hedge_boar_quarry_road';

async function strong(p, level = 30) {
  await sql(`update public.characters set level = $2, str = 400, agi = 200, vit = 400, intellect = 100 where id = $1`, [p.heroId, level]);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)), hp_updated_at = now() where id = $1`, [p.heroId]);
}
let guilds = 0;
async function guildOf(p, { rank = 'leader', gold = 50000, land = LAND } = {}) {
  const n = 'ABCDEFGH'[guilds++ % 8];
  const [{ id }] = await sql(`insert into public.guilds (name, tag, treasury) values ($1, $2, $3) returning id`, [`Site Works ${n}`, `SW${n}`, gold]);
  await sql(`insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, $3)`, [p.heroId, id, rank]);
  if (land) await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2 where id = $1`, [land, id]);
  return id;
}
const state = async (z) => (await sql('select public.site_state($1) s', [z]))[0].s;
const fails = async (fn, code) => {
  try { await fn(); } catch (e) { assert.ok(e instanceof GameError, e.message); assert.equal(JSON.parse(e.details).k, code, e.message); return; }
  assert.fail(`expected ${code}`);
};
async function clearLair(p) {
  await p.moveTo(SITE);
  const b = await p.call('site_clear');
  assert.match(b.monster_name, /^Lair brood of /);
  const { battle } = await playFight(p);
  assert.equal(battle.status, 'won');
}

test('every gathering place is a site: wild with something roaming it, or safe by a town', async () => {
  const [r] = await sql(`select count(*) filter (where site is null)::int unset,
      count(*) filter (where site = 'wild' and roam is null)::int no_roam,
      count(*) filter (where site = 'safe' and roam is not null)::int safe_roam,
      count(*) filter (where site = 'safe')::int safe from public.zones where gather is not null`);
  assert.deepEqual([r.unset, r.no_roam, r.safe_roam], [0, 0, 0]);
  assert.ok(r.safe >= 70, `${r.safe} safe sites`);
  // every city has safe works beside it, a walk from its gate
  const towns = await sql(`select r.id, (select count(*)::int from public.zones g where g.region = r.id and g.site = 'safe'
        and exists (select 1 from public.zone_paths p where (p.a = r.entry and p.b = g.id) or (p.b = r.entry and p.a = g.id))) n
      from public.regions r where exists (select 1 from public.zones z where z.id = r.entry and z.city)`);   // a port city stands inside a wild coast land and has only its wharf
  assert.ok(towns.length >= 25);
  assert.deepEqual(towns.filter((t) => t.n < 3), []);
  // roaming monsters come from a hunting place of the same land
  const [{ bad }] = await sql(`select count(*)::int bad from public.zones g join public.zones h on h.id = g.roam where h.region <> g.region or h.gather is not null or h.city`);
  assert.equal(bad, 0);
  assert.equal(await state(SITE), 'wild');
  assert.equal(await state('g_mine_hearthmoor_vale'), 'safe');
  assert.equal(await state(HUNT), null);
});

test('the land\'s monsters can be hunted at a wild site, but not its boss, and not at a safe site', async () => {
  const p = await Player.create('Sitehunter');
  await strong(p);
  await p.moveTo(SITE);
  const b = await p.call('start_fight', { p_monster: BEAST });
  assert.equal(b.monster_id, BEAST);
  const { battle } = await playFight(p);
  assert.equal(battle.status, 'won');
  assert.equal((await p.hero()).location, SITE);
  await fails(() => p.call('start_fight', { p_monster: 'quarry_boss_gresh' }), 'e_that_monster_not_here');
  // Auto-Battle from the site too, once it is unlocked
  await sql(`insert into public.monster_records (character_id, monster_id, fights, kills) values ($1, $2, 20, 20)
             on conflict (character_id, monster_id) do update set kills = 20`, [p.heroId, BEAST]);
  await p.call('start_auto', { p_monster: BEAST });
  assert.equal((await p.hero()).auto_monster, BEAST);
  await p.call('stop_auto');
  await p.moveTo('g_mine_hearthmoor_vale');
  await fails(() => p.call('start_fight', { p_monster: BEAST }), 'e_that_monster_not_here');
});

test('gathering by hand at a wild site: an ambush ends the run and starts a fight; the haul is kept', async () => {
  const p = await Player.create('Ambushed');
  await strong(p, 6);
  await p.moveTo(SITE);
  await p.call('gather', { p_times: 50 });
  await sql(`update public.characters set action_started_at = now() - interval '3 hours' where id = $1`, [p.heroId]);
  await sql('select public.gather_finish($1)', [p.heroId]);
  const h = await p.hero();
  assert.equal(h.gather_run.why, 'ambush', JSON.stringify(h.gather_run));
  assert.equal(h.gather_run.fights, 1);
  assert.equal(h.action, 'fight');
  const [b] = await sql(`select monster_id, ambush, mode from public.battles where character_id = $1 and status = 'active'`, [p.heroId]);
  assert.ok(b && b.ambush && b.mode === 'manual', JSON.stringify(b));
  const [{ ok }] = await sql(`select exists (select 1 from public.monsters where id = $1 and zone_id = $2 and kind <> 'boss') ok`, [b.monster_id, HUNT]);
  assert.ok(ok, b.monster_id);
  const { battle } = await playFight(p);
  assert.equal(battle.status, 'won');
  assert.equal((await p.hero()).action, null);
});

test('Auto-Gather at a wild site fights on and keeps working; a safe site is never troubled', async () => {
  const p = await Player.create('Nightminer');
  await strong(p, 6);
  await p.moveTo(SITE);
  await p.call('gather', { p_times: 0 });
  await sql(`update public.characters set action_started_at = now() - interval '4 hours' where id = $1`, [p.heroId]);
  for (let i = 0; i < 40 && (await sql(`select public.gather_finish($1) ok, current_setting('tv.sync_behind', true) behind`, [p.heroId]))[0].behind === '1'; i++)
    await sql(`select set_config('tv.sync_behind', '', true)`);
  let h = await p.hero();
  assert.equal(h.action, 'gather', JSON.stringify(h.gather_run));
  assert.ok(h.gather_run.fights >= 5 && h.gather_run.won === h.gather_run.fights, JSON.stringify(h.gather_run));
  assert.ok(h.gather_run.tries > 300, JSON.stringify(h.gather_run));
  await p.call('gather_stop');
  const log = await sql(`select body from public.adventure_log where character_id = $1 order by id desc limit 3`, [p.heroId]);
  assert.ok(log.some((l) => /^Ambushes while you gathered: \d+\. Fights won: \d+\.$/.test(l.body)), JSON.stringify(log));

  const q = await Player.create('Townminer');
  await strong(q, 6);
  await q.moveTo('g_mine_hearthmoor_vale');
  await q.call('gather', { p_times: 0 });
  await sql(`update public.characters set action_started_at = now() - interval '4 hours' where id = $1`, [q.heroId]);
  await sql('select public.gather_finish($1)', [q.heroId]);
  h = await q.hero();
  assert.equal(h.action, 'gather');
  assert.equal(h.gather_run.fights, undefined);
});

test('a weak hero on Auto-Gather is beaten and the run ends', async () => {
  const p = await Player.create('Frail');
  await sql(`update public.characters set level = 3 where id = $1`, [p.heroId]);
  await p.moveTo('g_mine_kl_greyton');
  await p.call('gather', { p_times: 0 });
  await sql(`update public.characters set action_started_at = now() - interval '6 hours' where id = $1`, [p.heroId]);
  await sql('select public.gather_finish($1)', [p.heroId]);
  const h = await p.hero();
  assert.equal(h.gather_run.why, 'beaten', JSON.stringify(h.gather_run));
  assert.equal(h.action, null);
});

test('only the guild that holds the land clears a lair; then an officer founds the works that fit the site', async () => {
  const p = await Player.create('Foreman');
  await strong(p, 40);
  await p.moveTo(SITE);
  await fails(() => p.call('site_clear'), 'e_are_not_in_guild');
  const gid = await guildOf(p, { land: null });
  await fails(() => p.call('site_clear'), 'e_site_guild_must_hold');
  await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2 where id = $1`, [LAND, gid]);
  await fails(() => p.call('site_found'), 'e_site_clear_first');
  await fails(() => p.call('settlement_build', { p_type: 'mine' }), 'e_site_needed_for');
  await clearLair(p);
  assert.equal(await state(SITE), 'cleared');
  // no monsters while it is cleared
  await fails(() => p.call('start_fight', { p_monster: BEAST }), 'e_that_monster_not_here');
  await fails(() => p.call('site_clear'), 'e_site_cleared_already');
  const sid = await p.call('site_found');
  const [s] = await sql(`select * from public.settlements where id = $1`, [sid]);
  assert.deepEqual([s.type, s.site, s.zone, s.region], ['mine', SITE, SITE, LAND]);
  assert.equal(await state(SITE), 'enterprise');
  const [g] = await sql(`select treasury from public.guilds where id = $1`, [gid]);
  assert.equal(Number(g.treasury), 45000);
  await fails(() => p.call('site_found'), 'e_site_works_stand');
  const st = await p.call('settlement_state');
  assert.equal(st.settlements.find((x) => x.id === Number(sid)).site, SITE);
  assert.equal(st.site_rules.types.forest, 'sawmill');
  // the works are an ordinary guild building
  await p.call('settlement_upgrade', { p_id: sid });
  // torn down: the site stays, and the monsters come back
  await p.call('settlement_demolish', { p_id: sid });
  assert.equal(await state(SITE), 'wild');
  assert.equal((await p.hero()).location, SITE);
  const [{ n }] = await sql(`select count(*)::int n from public.zones where id = $1`, [SITE]);
  assert.equal(n, 1);
});

test('a cleared lair fills again after a day, and members cannot found works', async () => {
  const p = await Player.create('Sweeper');
  await strong(p, 40);
  await guildOf(p, { rank: 'member' });
  await clearLair(p);
  const st = await p.call('settlement_state');
  assert.equal(st.clears.find((k) => k.zone === SITE)?.by, 'Sweeper');
  await fails(() => p.call('site_found'), 'e_only_officers_leader_can');
  await sql(`update public.site_clears set until = now() - interval '1 minute' where zone = $1`, [SITE]);
  assert.equal(await state(SITE), 'wild');
});

test('at a guild\'s works nobody is ambushed; outsiders leave a fifth for the guild, members keep the bonus', async () => {
  const boss = await Player.create('Owner');
  await strong(boss, 40);
  await guildOf(boss);
  await clearLair(boss);
  const sid = await boss.call('site_found', { p_name: 'Greystone Pit' });
  const out = await Player.create('Stranger');
  await strong(out, 6);
  const [pick] = await sql(`insert into public.inventory (character_id, item_id) values ($1, 'tool_pick_1') returning id`, [out.heroId]);
  await out.call('equip_item', { p_inventory_id: pick.id });
  await out.moveTo(SITE);
  await out.call('gather', { p_times: 0 });
  await sql(`update public.characters set action_started_at = now() - interval '4 hours' where id = $1`, [out.heroId]);
  await sql('select public.gather_finish($1)', [out.heroId]);
  const h = await out.hero();
  assert.equal(h.gather_run.fights, undefined);
  const kept = h.gather_run.res.ore_1, tithe = h.gather_run.tithe;
  assert.ok(kept > 50 && tithe > 10, JSON.stringify(h.gather_run));
  assert.ok(Math.abs(tithe / (kept + tithe) - 0.2) < 0.03, `${tithe} of ${kept + tithe}`);
  const [s] = await sql(`select res_stash from public.settlements where id = $1`, [sid]);
  assert.ok(Number(s.res_stash.ore_1) >= Math.min(tithe, 1), JSON.stringify(s.res_stash));
  const [{ rich_out, rich_in }] = await sql(`select public.site_rich($1, $3, 'enterprise') rich_out, public.site_rich($2, $3, 'enterprise') rich_in`, [out.heroId, boss.heroId, SITE]);
  assert.deepEqual([rich_out, rich_in], [false, true]);
  // raiders stand at the site to raid the works
  await out.call('gather_stop');
  await strong(out, 40);
  const b = await out.call('settlement_raid', { p_id: sid });
  assert.equal(b.status, 'active');
});
