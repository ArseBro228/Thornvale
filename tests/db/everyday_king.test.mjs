// The Briar King of ordinary days: his health follows what heroes really do, so that a hero alone needs about forty strikes at every level, and as many when there are ten of them.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const num = async (q, v = []) => Number(Object.values((await sql(q, v))[0] ?? { x: undefined })[0]);
const health = () => num('select public.boss_health()');
const nobody = () => sql('delete from public.boss_damage where true');
let gen = 0, born = 0;
/** Another hero of this level. */
async function hero(level) {
  const p = await Player.create('Kinghero' + 'abcdefghijklmnopqrstuvwxyz'[Math.floor(born / 26)] + 'abcdefghijklmnopqrstuvwxyz'[born++ % 26]);
  await sql('update public.characters set level = $2 where id = $1', [p.heroId, level]);
  return p;
}
/** Strikes that were made: one waking of the king, so many hours ago. */
const waking = (p, damage, hits, { hours = 0, night = 0 } = {}) => sql(`insert into public.boss_damage (generation, character_id, name, damage, hits, last_at, night)
  select -$1::int, $2, 'x', round($3::numeric), $4, now() - make_interval(secs => $5::numeric * 3600), $6`, [++gen, p.heroId, damage, hits, hours, night]);

/** A hero with the stats, the skills and the gear that shops and crafters have for the level. */
async function dressed(level, cls) {
  const p = await hero(1);
  await sql(`select public.lab_setup_one($1, $2, $3, 1, null)`, [p.heroId, p.userId, { free: true, level, class: cls, role: 'auto', spec: 'auto', skills: 'auto', gear: 'auto', stats: 'auto' }]);
  assert.equal((await p.hero()).level, level);
  return p;
}
/** What a strike of theirs does, over so many real ones: the strongest skill that is ready and paid for, a plain strike when there is none. */
async function strikes(p, n) {
  await sql(`update public.world_boss set max_hp = 1e15, hp = 1e15, fitted_at = now() where id = 1`);
  await sql('update public.characters set mana = 1000000, mana_updated_at = now() where id = $1', [p.heroId]);
  let all = 0; const back = {};
  for (let k = 0; k < n; k++) {
    await sql(`update public.characters set last_boss_hit = null, boss_cds = '{}', hp = 1000000, hp_updated_at = now(), mana_updated_at = mana_updated_at - interval '30 seconds' where id = $1`, [p.heroId]);
    const [s] = await sql(`select s.id, s.cooldown from public.character_skills c join public.skills s on s.id = c.skill_id where c.character_id = $1 and c.equipped and s.mult > 1 and not s.id = any ($2)
      and s.mana <= public.current_mana($1) order by s.mult * s.hits desc limit 1`, [p.heroId, Object.keys(back).filter((id) => back[id] > k)]);
    if (s) back[s.id] = k + Math.max(1, s.cooldown);
    all += Number((await p.call('attack_boss', { p_skill: s?.id ?? null })).damage);
  }
  return all / n;
}

test('a hero alone, dressed for the level, needs 25 to 45 strikes, at every level', async () => {
  for (const [level, cls] of [[8, 'warden'], [20, 'arcanist'], [35, 'ranger'], [60, 'warden']]) {
    const p = await dressed(level, cls);
    await nobody();
    const one = await strikes(p, 28), need = await health() / one;
    assert.ok(need >= 25 && need <= 45, `level ${level}, ${cls}: ${need.toFixed(1)} strikes of ${Math.round(one)}`);
  }
});

test('ten heroes need about as many each, and those who came once or twice weigh no more than they struck', async () => {
  await nobody();
  const ps = []; for (let i = 0; i < 10; i++) ps.push(await hero(35));
  for (const p of ps) await waking(p, 3000 * 40, 40);
  const each = await health() / 3000 / 10;
  assert.ok(each >= 35 && each <= 41, `${each}`);
  await nobody();
  await waking(ps[0], 3000 * 40, 40); const alone = await health();
  await waking(ps[1], 3000 * 2, 2);
  const more = (await health() - alone) / 3000;
  assert.ok(more > 0.5 && more <= 2, `${more} strikes more`);
});

test('one lucky blow does not make him heavy', async () => {
  await nobody();
  const p = await hero(60);
  await waking(p, 8000 * 40, 40); const usual = await health();
  await nobody(); await waking(p, 8000 * 5, 1);
  assert.ok(await health() < usual * 1.2, `${await health()} after one blow of five, ${usual} usually`);
});

test('weak strikes gain nothing: however a hero mixes them with strong ones, a fall takes as many strikes', async () => {
  const p = await hero(60);
  const strong = 8000, day = 120;                        // strikes of a day: an hour of them
  const plans = {
    honest: () => true, 'every second one': (i) => i % 2 === 1, 'sixty first, every day': (i) => i % day >= 60,
    'a day of them, then two without': (i) => Math.floor(i / day) % 3 !== 0, 'three days of them, then one without': (i) => Math.floor(i / day) % 4 === 3,
  };
  for (const [name, isStrong] of Object.entries(plans)) {
    await nobody();
    await sql('insert into public.boss_damage (generation, character_id, name, damage, hits, last_at) values (-100000, $1, $2, $3, 40, now())', [p.heroId, 'x', strong * 40]);
    let hp = await health(), falls = 0, dealt = 0, hits = 0; const total = 12 * day;
    for (let i = 0; i < total; i++) {
      const d = Math.min(hp, isStrong(i) ? strong : 50); hp -= d; dealt += d; hits++;
      const fell = hp <= 0;
      if (!fell && (i + 1) % day) continue;
      // the end of a waking or of a day: what was done is written down, a day later everything is a day older
      await waking(p, dealt, hits); dealt = 0; hits = 0;
      if ((i + 1) % day === 0) await sql(`update public.boss_damage set last_at = last_at - interval '1 day' where true`);
      const next = await health();
      if (fell) { falls++; hp = next; } else hp = Math.min(hp, next);      // once a day a king who is too heavy is fitted
    }
    assert.ok(total / Math.max(1, falls) >= 25, `${name}: ${(total / falls).toFixed(1)} strikes a fall`);
    if (name === 'honest') assert.ok(total / falls <= 45, `${(total / falls).toFixed(1)}`);
  }
});

test('whatever they struck with, the level counts: he is never lighter than forty strikes of the least it allows', async () => {
  for (const level of [8, 35, 60, 70]) {
    await nobody();
    const p = await hero(level);
    await waking(p, 300, 300);
    assert.equal(await health(), Math.max(6000, 40 * 35 * level), `level ${level}`);
  }
});

test('an hour of strikes brings less gold than an hour of fights, his piece at the Junk Dealer included', async () => {
  for (const level of [3, 4, 5, 6, 8, 15, 20, 35, 45, 60, 70]) {
    const p = await hero(level);
    const [{ last }] = await sql('select coalesce(max(id), 0) as last from public.inventory');
    await sql('select count(public.boss_drop($1)) from generate_series(1, 60)', [p.heroId]);
    const piece = await num('select avg(public.junk_pay(i, t)) from public.inventory i join public.item_templates t on t.id = i.item_id where i.character_id = $1 and i.id > $2', [p.heroId, last]);
    const [x] = await sql(`select (select gold from public.boss_pay($1, 1)) as gold, 120 / public.boss_strikes($1) as falls, 60 * public.fight_income($1) as fights`, [level]);
    const hour = Number(x.falls) * (x.gold + piece);
    assert.ok(hour <= Number(x.fights) * 1.02, `level ${level}: ${Math.round(hour)} gold an hour, fights bring ${x.fights}`);
  }
});

test('a king who was made by an older measure is fitted by the migration, and what was done to him counts as before', async () => {
  await nobody();
  const p = await hero(60);
  await sql(`insert into public.boss_damage (generation, character_id, name, damage, hits, last_at) select generation, $1, 'x', 309000, 40, now() from public.world_boss`, [p.heroId]);
  await sql(`update public.world_boss set max_hp = 1236390, hp = 927390, fitted_at = now() - interval '2 days' where id = 1`);
  await sql('select public.boss_refit()');
  const [w] = await sql('select * from public.world_boss');
  assert.equal(Number(w.max_hp), await health());
  assert.ok(Math.abs(Number(w.hp) / Number(w.max_hp) - 0.75) < 0.01, `${w.hp} of ${w.max_hp}`);
  assert.equal(await num('select damage from public.boss_damage where character_id = $1', [p.heroId]), 309000);
});
