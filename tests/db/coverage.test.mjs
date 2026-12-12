// How much of a real fight log has codes, per class, with skills in use. Also checks the client's
// English against the server's for every coded line. Prints the plain-text lines left.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';
import { lineText } from '../../src/lib/textcodes.ts';

useDb();

const CLASSES = ['warden', 'arcanist', 'ranger', 'priest', 'monk', 'necromancer', 'druid', 'bard'];

test('coded share of fight logs for every class using skills', async () => {
  const plain = new Map(); let coded = 0, total = 0; const bad = [];
  for (const cls of CLASSES) {
    const p = await Player.create(`Cov${cls.slice(0, 8)}`);
    await sql(`update public.characters set class = $2, level = 20, str = 30, agi = 30, intellect = 30, vit = 40 where id = $1`, [p.heroId, cls]);
    await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)), mana = null where id = $1`, [p.heroId]);
    await sql(`insert into public.character_skills (character_id, skill_id, equipped)
               select $1, id, true from public.skills where (class = $2 or class is null) and coalesce(min_level, 1) <= 20
                 and subclass is null and role is null
               on conflict do nothing`, [p.heroId, cls]);
    const skills = (await sql(`select skill_id from public.character_skills where character_id = $1`, [p.heroId])).map((r) => r.skill_id);
    await p.moveTo('southwatch_keep_place');
    await p.call('start_fight', { p_monster: 'thornbound_soldier' });
    let b; let i = 0;
    for (; i < 200; i++) {
      const act = i % 3 === 0 && skills.length ? `skill:${skills[(i / 3) % skills.length]}` : 'attack';
      try { b = await p.call('fight_action', { p_action: act }); } catch { b = await p.call('fight_action', { p_action: 'attack' }); }
      if (b.status !== 'active') break;
    }
    console.log(`${cls}: ${b.status} after ${i + 1} actions, ${b.log.length} lines`);
    for (const l of b.log) {
      total++;
      if (l.k) { coded++; if (lineText(l) !== l.x) bad.push(`${l.k}: "${lineText(l)}" vs "${l.x}"`); }
      else { const key = l.x.replace(/\d+/g, '#'); plain.set(key, (plain.get(key) ?? 0) + 1); }
    }
  }
  console.log(`coded ${coded} of ${total} lines (${Math.round((100 * coded) / total)}%)`);
  for (const [x, n] of [...plain].sort((a, b) => b[1] - a[1]).slice(0, 15)) console.log(`  plain x${n}: ${x}`);
  assert.deepEqual(bad, []);
  assert.ok(coded / total >= 0.9, `only ${coded} of ${total} lines have codes`);
});
