// Auto-Battle: unlocked after enough wins, then fights resolve when time passes (sync).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

async function autoHero(name, cls) {
  const p = await Player.create(name);
  if (cls) await sql(`update public.characters set class = $2, level = 12, str = 25, agi = 25, intellect = 25, vit = 30 where id = $1`, [p.heroId, cls]);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)) where id = $1`, [p.heroId]);
  await p.moveTo('mossy_hollow');
  await sql(`insert into public.monster_records (character_id, monster_id, kills) values ($1, 'thornrat', 100)
             on conflict (character_id, monster_id) do update set kills = 100`, [p.heroId]);
  return p;
}

// Moves every clock of this hero back, as if `min` minutes had passed.
async function passTime(p, min) {
  const iv = `${min} minutes`;
  await sql(`update public.characters set action_ends_at = action_ends_at - $2::interval where id = $1`, [p.heroId, iv]);
  await sql(`update public.auto_sessions set started_at = started_at - $2::interval where character_id = $1`, [p.heroId, iv]);
}

for (const cls of [null, 'warden', 'necromancer', 'ranger', 'druid', 'bard']) {
  test(`Auto-Battle runs fights when time passes (${cls ?? 'classless'})`, async () => {
    const p = await autoHero(`Auto${(cls ?? 'none').slice(0, 8)}`, cls);
    await p.call('start_auto', { p_monster: 'thornrat' });
    await passTime(p, 10);
    const t0 = Date.now();
    const r = await p.call('sync');
    const ms = Date.now() - t0;
    const s = (await sql(`select fights, won, lost from public.auto_sessions where character_id = $1 order by id desc limit 1`, [p.heroId]))[0];
    console.log(`${cls ?? 'classless'}: ${s.fights} fights in ${ms} ms (${Math.round(ms / Math.max(1, s.fights))} ms each)`);
    // v0.17.9: one catch-up batch stays well under the 8 s request limit.
    assert.ok(ms < 3000, `sync took ${ms} ms`);
    assert.ok(s.fights > 0, `no fights resolved: ${JSON.stringify(r).slice(0, 300)}`);
  });
}
