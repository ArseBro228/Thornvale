// v0.19.0: no hard caps. Stats bend past their old limits instead of stopping.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, playFight } from './helpers.mjs';

useDb();

const one = async (q, params = []) => Object.values((await sql(q, params))[0])[0];
const num = async (q, params = []) => Number(await one(q, params));

test('curves: unchanged below the knee, growing above it', async () => {
  assert.equal(await num(`select public.soft_up(0.30, 0.35)`), 0.30);
  const up1 = await num(`select public.soft_up(1, 0.35)`);
  const up2 = await num(`select public.soft_up(2, 0.35)`);
  assert.ok(up1 > 0.6 && up1 < up2 && up2 < 1, `soft_up climbs toward 100%: ${up1} ${up2}`);
  assert.ok(await num(`select public.soft_up(1e9, 0.75)`) < 1, 'never reaches 100%');
  assert.equal(await num(`select public.soft_log(0.10, 0.15)`), 0.10);
  const l1 = await num(`select public.soft_log(1, 0.15)`);
  const l2 = await num(`select public.soft_log(10, 0.15)`);
  assert.ok(l1 > 0.4 && l2 > l1 + 0.3, `soft_log keeps growing: ${l1} ${l2}`);
  assert.equal(await num(`select public.soft_half(1.5, 0.5)`), 1);
  assert.equal(await num(`select public.overflow_count(0.9)`), 0);
  assert.equal(await num(`select public.overflow_count(3)`), 2);
  assert.equal(await num(`select public.unbreakable_cut(500, 1000)`), 215, '12% then a quarter of the rest');
  // Admin-size numbers stay safe.
  assert.ok(await num(`select public.overcrit_mult(1e7, 1e6)`) > 1);
});

async function stacked(name, bonus, level = 30) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'ranger', level = $2, dex = 60, agi = 60, vit = 60 where id = $1`, [p.heroId, level]);
  await sql(`insert into public.inventory (character_id, item_id, equipped, equip_slot, bonus) values ($1, 'ring_28', true, 'ring1', $2)`,
            [p.heroId, JSON.stringify(bonus)]);
  return p;
}
const stats = async (p) => (await sql(`select * from public.char_stats($1)`, [p.heroId]))[0];

test('stacked gear goes past every old limit', async () => {
  const p = await stacked('Stacker', { crit: 3, dodge: 2, double: 3, lifesteal: 2, block: 0, tenacity: 3, acc: 2, pen: 2, regen: 1 });
  const s = await stats(p);
  assert.ok(Number(s.crit) > 1, `crit past 100%: ${s.crit}`);
  assert.ok(Number(s.dodge) > 0.6 && Number(s.dodge) < 1, `dodge past 35%, below 100%: ${s.dodge}`);
  assert.ok(Number(s.double) > 1, `double past 100%: ${s.double}`);
  assert.ok(Number(s.tenacity) > 0.6 && Number(s.tenacity) < 1, `tenacity: ${s.tenacity}`);
  assert.ok(Number(s.acc) > 0.3 && Number(s.pen) > 0.3 && Number(s.regen) > 0.03);
  const plain = await stats(await stacked('Plainhand', {}));
  assert.ok(Number(plain.crit) < 0.5 && Number(plain.dodge) < 0.35, 'an ordinary hero is under the knees');
});

test('a hero past 100% crit and double strike lands devastating crits and extra strikes', async () => {
  const p = await stacked('Overcritter', { crit: 4, double: 4, lifesteal: 3 }, 12);
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'thornrat' });
  await sql(`update public.battles set monster_hp = 1000000, monster_max_hp = 1000000 where character_id = $1 and status = 'active'`, [p.heroId]);
  let b;
  for (let i = 0; i < 4; i++) b = await p.call('fight_action', { p_action: 'attack' });
  const text = JSON.stringify(b.log);
  assert.match(text, /devastating/);
  assert.match(text, /Another strike/);
});
