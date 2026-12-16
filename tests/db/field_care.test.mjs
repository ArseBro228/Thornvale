// v0.27.7: medicine, potions and support skills outside a fight; the dark at gathering sites.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql, clime } from './helpers.mjs';

useDb();

const one = async (q, params = []) => (await sql(q, params))[0];
const num = async (q, params = []) => Number((await one(`select (${q}) as v`, params)).v);
const WILD = 'kp_heathley';

async function hero(name, { level = 14, zone = WILD } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', level = $2, str = 40, agi = 30, intellect = 40, vit = 50, gold = 1000 where id = $1`, [p.heroId, level]);
  await p.moveTo(zone);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)), hp_updated_at = now(), watch_at = now() where id = $1`, [p.heroId]);
  return p;
}
const maxHp = (p) => num(`select max_hp from public.char_stats($1)`, [p.heroId]);
const hpIn = (p, secs) => num(`public.hp_at($1, now() + make_interval(secs => $2))`, [p.heroId, secs]);
const fails = async (fn, code) => {
  try { await fn(); } catch (e) { assert.ok(e instanceof GameError, e.message); assert.equal(JSON.parse(e.details).k, code, e.message); return; }
  assert.fail(`expected ${code}`);
};
const give = (p, id, qty) => sql(`insert into public.character_consumables (character_id, consumable_id, qty) values ($1, $2, $3)
  on conflict (character_id, consumable_id) do update set qty = $3`, [p.heroId, id, qty]);
const equip = (p, id) => sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, true)
  on conflict (character_id, skill_id) do update set equipped = true`, [p.heroId, id]);

test('medicine and potions work outside a fight, one at a time', async () => {
  await clime({ on: true, night: true });
  const p = await hero('Medic');
  const m = await maxHp(p);
  await give(p, 'bandage', 3); await give(p, 'dewdrop_vial', 2); await give(p, 'firepot', 1);
  await fails(() => p.call('field_use', { p_id: 'bandage' }), 'e_field_no_need');
  await sql(`update public.characters set hp = 10, hp_updated_at = now() where id = $1`, [p.heroId]);
  const r = await p.call('field_use', { p_id: 'bandage' });
  assert.ok(Math.abs(r.healed - m * 0.3) <= m * 0.05, JSON.stringify(r));
  assert.equal(await num(`select qty from public.character_consumables where character_id = $1 and consumable_id = 'bandage'`, [p.heroId]), 2);
  assert.equal((await p.hero()).hp, 10 + r.healed);
  await fails(() => p.call('field_use', { p_id: 'bandage' }), 'e_field_item_wait');
  await fails(() => p.call('field_use', { p_id: 'firepot' }), 'e_field_only_medicine');
  await sql(`update public.characters set field_cd = '{}', mana = 0, mana_updated_at = now() where id = $1`, [p.heroId]);
  const r2 = await p.call('field_use', { p_id: 'dewdrop_vial' });
  assert.ok(r2.mana_gain > 0 && r2.healed === 0, JSON.stringify(r2));
  await sql(`update public.characters set field_cd = '{}' where id = $1`, [p.heroId]);
  await give(p, 'bandage', 0);
  await fails(() => p.call('field_use', { p_id: 'bandage' }), 'e_field_none_left');
  const s = await p.call('get_my_state');
  assert.ok('field_cd' in s.character && 'ward_until' in s.character, 'the client reads cooldowns from the hero row');
});

test('a healing skill and a ward work outside a fight; attack skills do not', async () => {
  await clime({ on: true, night: true });
  const p = await hero('Fieldcaster');
  const m = await maxHp(p);
  await equip(p, 'healing_light'); await equip(p, 'iron_skin'); await equip(p, 'heavy_blow');
  await fails(() => p.call('field_cast', { p_skill: 'heavy_blow' }), 'e_field_fight_only');
  await fails(() => p.call('field_cast', { p_skill: 'bone_ward' }), 'e_field_equip_first');
  await sql(`update public.characters set hp = 10, hp_updated_at = now() where id = $1`, [p.heroId]);
  const mana0 = await num(`public.current_mana($1)`, [p.heroId]);
  const r = await p.call('field_cast', { p_skill: 'healing_light' });
  assert.equal(r.healed, Math.round(m * 0.22));
  assert.equal(r.mana, mana0 - 15);
  assert.equal(r.cooldown, 4 * 15);
  await fails(() => p.call('field_cast', { p_skill: 'healing_light' }), 'e_field_skill_wait');
  // the ward: the gloom takes nothing while it lasts, and bites again after
  const before = await hpIn(p, 0);
  const w = await p.call('field_cast', { p_skill: 'iron_skin' });
  assert.equal(w.ward_secs, 60);
  assert.equal(await hpIn(p, 55), before, 'warded');
  assert.ok((await hpIn(p, 120)) < before, 'and then the dark is back');
  const s = (await p.call('get_my_state')).clime;
  assert.ok(s.ward_until, JSON.stringify(s));
  // not enough mana
  await sql(`update public.characters set mana = 0, mana_updated_at = now(), field_cd = '{}' where id = $1`, [p.heroId]);
  await fails(() => p.call('field_cast', { p_skill: 'healing_light' }), 'e_needs_mana_have');
});

test('not in a fight: the fight has its own buttons', async () => {
  await clime({ on: false });
  const p = await hero('Brawler', { zone: 'mossy_hollow', level: 3 });
  await give(p, 'bandage', 3);
  await p.call('start_fight', { p_monster: 'thornrat' });
  await fails(() => p.call('field_use', { p_id: 'bandage' }), 'e_field_in_fight');
});

test('gathering in the wild at night: the fire halves the dark but does not heal; protected works are safe', async () => {
  await clime({ on: true, night: true });
  const [site] = await sql(`select z.id, z.region from public.zones z join public.regions r on r.id = z.region
                             where z.site = 'wild' and z.gather = 'mine' and not public.on_isle(r.id) and r.gloom = 2 order by z.id limit 1`);
  const p = await hero('NightMiner', { zone: site.id });
  const m = await maxHp(p);
  const idle = m - (await hpIn(p, 100));
  await p.call('gather', { p_times: 0 });
  assert.equal((await p.hero()).action, 'gather');
  const lost = m - (await hpIn(p, 100));
  assert.ok(lost > 0 && Math.abs(lost - idle / 2) <= m * 0.01, `gathering ${lost}, idle ${idle}`);
  const s = (await p.call('get_my_state')).clime;
  assert.equal(s.camp, true); assert.equal(s.fire_heals, false); assert.equal(s.regen, 0); assert.ok(s.tick > 0);
  // by day nothing is taken
  await clime({ on: true, night: false });
  assert.equal(await hpIn(p, 600), await hpIn(p, 0));
  // a town's works are a hearth place
  await clime({ on: true, night: true });
  const q = await hero('TownMiner', { zone: 'g_mine_hearthmoor_vale' });
  await sql(`update public.characters set hp = 10, hp_updated_at = now() where id = $1`, [q.heroId]);
  await q.call('gather', { p_times: 0 });
  assert.ok((await hpIn(q, 60)) > 10, 'heals as usual at safe works');
  assert.equal(await num(`public.zone_gloom('g_mine_hearthmoor_vale')`), 0);
  assert.equal(await num(`public.zone_wild('g_mine_hearthmoor_vale')::int`), 0);
  const cs = (await q.call('get_my_state')).clime;
  assert.equal(cs.safe, true); assert.equal(cs.tick, 0);
});

test('felled while gathering: carried to a hearth, the haul is kept', async () => {
  await clime({ on: true, night: true });
  const [site] = await sql(`select z.id from public.zones z join public.regions r on r.id = z.region
                             where z.site = 'wild' and z.gather = 'forest' and r.gloom >= 5 order by z.id limit 1`);
  const p = await hero('LostLogger', { zone: site.id, level: 40 });
  await p.call('gather', { p_times: 0 });
  await sql(`update public.characters set action_started_at = now() - interval '2 hours', hp_updated_at = now() - interval '2 hours', watch_at = now() where id = $1`, [p.heroId]);
  let r, calls = 0;
  do { r = await p.call('sync'); calls++; } while (r?.catching_up && calls < 40);
  const h = await p.hero();
  if (h.action !== 'fight') {
    assert.notEqual(h.location, site.id, 'carried in');
    assert.equal(h.action, null);
    assert.ok(h.gather_run?.tries > 0, JSON.stringify(h.gather_run));
  }
});
