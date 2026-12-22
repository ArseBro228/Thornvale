// v0.19.1: rule-changing keystones on the Thornweb and Titan's Grip for every class.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, playFight } from './helpers.mjs';

useDb();

async function hero(name, cls = 'arcanist', level = 25) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = $2, level = $3, str = 30, agi = 20, intellect = 40, vit = 40, gold = 100000 where id = $1`, [p.heroId, cls, level]);
  return p;
}
const own = (p, ...ids) => sql(`insert into public.character_perks (character_id, perk_id, rank) select $1, x, 1 from unnest($2::text[]) x on conflict do nothing`, [p.heroId, ids]);
const skill = async (p, id) => (await sql(`select s.* from public.pvp_skills($1) s where s.id = $2`, [p.heroId, id]))[0];

test('every far-ring keystone bends a rule', async () => {
  const ks = await sql(`select id, rule_key, rule, fx from public.perks where class = 'web' and kind = 'keystone' and id not like 'w\\_o\\_%' order by id`);  // v0.21.3 outer keystones are trade-offs only
  assert.equal(ks.length, 16);
  assert.equal(ks.filter((k) => k.rule_key && k.rule).length, 9);
  // v0.34.7: the others change how a fight goes ("condition:effect" keys) or trade one thing for another.
  for (const k of ks.filter((x) => !x.rule_key)) assert.ok(Object.values(k.fx).some((v) => v > 0) && Object.keys(k.fx).length >= 2, `${k.id} is a trade`);
});

test('skill rules: Blood Price, Thousand Cuts, Glass Lantern, Unbroken', async () => {
  const p = await hero('Rulebender');
  const sk = (await sql(`select id from public.skills where class = 'arcanist' and scope = 'class' and kind = 'magic' and mult > 0 and mana > 0 order by min_level limit 1`))[0].id;
  await sql(`insert into public.character_skills (character_id, skill_id, equipped) values ($1, $2, true)`, [p.heroId, sk]);
  const base = await skill(p, sk);
  await own(p, 'w_key_blood_price', 'w_key_thousand_cuts', 'w_key_glass_lantern', 'w_key_unbroken');
  const s = await skill(p, sk);
  assert.equal(s.mana, 0);
  assert.ok(Number(s.fx.hp_cost) >= 0.05);
  assert.equal(s.hits, Math.max(base.hits, 1) * 2);
  assert.equal(s.crit, false, 'Thousand Cuts wins over Glass Lantern: no crits');
  assert.equal(s.cooldown, base.cooldown + 1);
  const st = (await sql(`select * from public.char_stats($1)`, [p.heroId]))[0];
  assert.ok(Number(st.crit) <= 0);
});

test("Titan's Grip on the web works for any class", async () => {
  const p = await hero('Twohander', 'monk');
  assert.equal((await sql(`select public.has_titan_grip($1) g`, [p.heroId]))[0].g, false);
  await own(p, 'w_titans_grip');
  assert.equal((await sql(`select public.has_titan_grip($1) g`, [p.heroId]))[0].g, true);
});

test('hit rules: Blight Bloom and Last Ember fights still play', async () => {
  const p = await hero('Blightember', 'warden', 12);
  await own(p, 'w_key_blight_bloom', 'w_key_last_ember');
  await p.moveTo('mossy_hollow');
  const m = (await sql(`select id from public.monsters where zone_id = 'mossy_hollow' order by level limit 1`))[0].id;
  await p.call('start_fight', { p_monster: m });
  const b = (await sql(`select hero from public.battles where character_id = $1 order by id desc limit 1`, [p.heroId]))[0];
  assert.deepEqual(b.hero.web.rules, ['blight_bloom', 'last_ember']);
  const { battle, steps } = await playFight(p);
  assert.ok(battle.status !== 'active');
  assert.match(JSON.stringify(steps), /poison/i);
});
