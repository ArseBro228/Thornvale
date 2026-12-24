// v0.40.0: what the client only reads answers for a hero who has nothing yet: no error, and no surprise for the screen.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

test('everything that needs no argument answers a new hero and one of the last level', async () => {
  const young = await Player.create('Readerone'), old = await Player.create('Readertwo');
  await sql(`update public.characters set level = 70, class = 'warden', gold = 1000000, side = 'sunreach' where id = $1`, [old.heroId]);
  // 'read' in play_rules = safe to run at any time. This also finds the ones that will be added later.
  const fns = (await sql(`select p.proname fn from public.play_rules r join pg_proc p on p.proname = r.fn and p.pronamespace = 'public'::regnamespace
                           where r.kind = 'read' and p.pronargs = p.pronargdefaults and has_function_privilege('authenticated', p.oid, 'execute') order by 1`)).map((r) => r.fn);
  for (const f of ['charter_state', 'my_guild', 'fallen_board', 'pvp_ladder', 'monster_variants_info', 'auction_my_resources', 'pvp_poll', 'junk_state', 'guild_list']) assert.ok(fns.includes(f), f);
  const bad = [];
  const NOT_HERE = { embassy_state: /^Walk to/ }; // asked for only while the hero stands there
  for (const p of [young, old]) for (const f of [...fns, 'play_info']) await p.call(f).catch((e) => NOT_HERE[f]?.test(e.message) || bad.push(`${f}: ${e.message}`));
  assert.deepEqual(bad, []);
});
