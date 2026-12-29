// v0.34.4: levels 10 to 30 (migrations 0251 to 0253): fairer fights, a bounty board in every city, the story of every banner.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, monsterAid } from './helpers.mjs';

useDb();

const one = async (q, params = []) => (await sql(q, params))[0];
const SIDES = ['kaldmark', 'valdremar', 'sunreach', 'duskmere', 'varnholt', 'sylvarran', 'ashcross'];

async function hero(name, set) {
  const p = await Player.create(name);
  await sql(`update public.characters set ${set} where id = $1`, [p.heroId]);
  return p;
}
const at = async (p, zone, spot = null) => {
  await p.moveTo(zone);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, spot]);
};
const status = async (p, id) => (await one('select status from public.character_quests where character_id = $1 and quest_id = $2', [p.heroId, id]))?.status;

test('ordinary monsters grow without a step between levels 10 and 23', async () => {
  const rows = await sql(`select level, avg(hp)::float hp from public.monsters
    where kind = 'normal' and level between 10 and 23 group by 1 order by 1`);
  for (let i = 1; i < rows.length; i++) {
    const f = rows[i].hp / rows[i - 1].hp;
    assert.ok(f > 0.9 && f < 1.45, `level ${rows[i - 1].level} to ${rows[i].level}: x${f.toFixed(2)}`);
  }
});

test('nobody comes to the noise of a fight after its eighth turn', async () => {
  const p = await hero('Longfight', "class = 'warden', level = 13, str = 40, vit = 50");
  await at(p, 'kp_heathley');
  await p.call('start_fight', { p_monster: 'stray_hound_heathley' });
  await monsterAid(1);
  const comes = async (turn) => {
    await sql(`update public.battles set turn = $2 where character_id = $1 and status = 'active'`, [p.heroId, turn]);
    return (await one(`select coalesce(((public.battle_aid(b)).m_state ->> 'aid')::int, 0) n from public.battles b where b.character_id = $1 and b.status = 'active'`, [p.heroId])).n;
  };
  assert.equal(await comes(8), 1);
  assert.equal(await comes(9), 0);
});

test('every city has a board, and it posts work a hero can do and reach', async () => {
  const none = await sql(`select z.id from public.zones z where z.city and z.settlement is null
    and (select count(*) from public.city_spots s where s.city = z.id and s.kind = 'quests' and s.npc = 'board') <> 1`);
  assert.deepEqual(none, []);
  for (const [side, city, level, least] of [['kaldmark', 'skarnhold', 12, 8], ['ashcross', 'ashcross', 16, 3], ['sunreach', 'aurelis', 24, 8]]) {
    const posts = await sql(`select q.*, r.side land_side, r.continent, public.on_isle(r.id) isle
      from public.quests q left join public.regions r on r.id = q.land
     where q.id = any(public.board_posts($1, $2, (select region from public.zones where id = $3)))`, [level, side, city]);
    assert.ok(posts.length >= least && posts.length <= 24, `${city}: ${posts.length} notices`);
    for (const q of posts) {
      assert.ok(q.target_level >= level - 8 && q.min_level <= level + 2, `${city}: ${q.id}`);
      assert.ok(!q.isle, `${q.id} is on the isle`);
      assert.ok(q.land_side === null || q.land_side === side, `${q.id} is behind the border of ${q.land_side}`);
    }
  }
});

test('a bounty from the board of a capital is taken, won and paid there', async () => {
  const p = await hero('Hunter', "class = 'warden', level = 40, str = 900, vit = 900, side = 'ashcross'");
  await sql(`update public.characters set level = 16 where id = $1`, [p.heroId]);
  await at(p, 'ashcross', 'ashcross_board');
  const shown = (await p.call('get_city_state')).quests.map((q) => q.id);
  assert.ok(shown.includes('hunt_hh_ash_glass'), shown.join(' '));
  await p.call('accept_quest', { p_id: 'hunt_hh_ash_glass' });
  const m = (await one(`select id from public.monsters where zone_id = 'hh_ash_glass' and kind = 'normal' order by level limit 1`)).id;
  await at(p, 'hh_ash_glass');
  for (let i = 0; i < 15; i++) {
    await sql(`update public.characters set action = null, hp = 9999, hp_updated_at = now() where id = $1`, [p.heroId]);
    await sql(`select public.battle_conclude(public.battle_autoplay(public.battle_new($1, $2, 'auto', now(), false), public.auto_style($1, $2)))`, [p.heroId, m]);
  }
  assert.equal(await status(p, 'hunt_hh_ash_glass'), 'ready');
  await at(p, 'ashcross', 'ashcross_board');
  const before = Number((await p.hero()).gold);
  await p.call('claim_quest', { p_id: 'hunt_hh_ash_glass' });
  assert.ok(Number((await p.hero()).gold) > before);
});

test('the story of every banner runs from level 6 to 30, one quest after another', async () => {
  for (const side of SIDES) {
    const qs = await sql(`select * from public.quests where id like 'first\\_' || $1 || '\\_%' and min_level <= 30 order by min_level, id`, [side]);   // from level 31 on: unfinished.test.mjs
    assert.equal(qs.length, 15, side);
    assert.equal(Math.max(...qs.map((q) => q.min_level)), 30, side);
    // One chain: walking `requires` from the last quest meets every other but the letter (_2), a side step.
    const by = new Map(qs.map((q) => [q.id, q]));
    let q = by.get(`first_${side}_15`), n = 0;
    for (; q; q = by.get(q.requires)) n++;
    assert.equal(n, 14, side);
    // From level 10 on no gap of more than four levels (the field at the gate carries a hero from 6 to 10), and nothing asks for more than the hero's level can carry.
    const lv = [10, ...qs.map((x) => x.min_level).filter((l) => l >= 10)].sort((a, b) => a - b);
    for (let i = 1; i < lv.length; i++) assert.ok(lv[i] - lv[i - 1] <= 4, `${side}: ${lv[i - 1]} to ${lv[i]}`);
    for (const x of qs.filter((k) => k.kind === 'kill')) {
      const t = await one('select level from public.monsters where id = $1', [x.target]);
      assert.ok(t && t.level <= x.min_level + 2, `${x.id}: level ${x.min_level} against ${t?.level}`);
    }
  }
});

test('Proctor Varian does not outheal the hero any more', async () => {
  const v = await one(`select hp, traits from public.monsters where id = 'dg_buried_archive_4_g'`);
  assert.ok(v.hp <= 7060 * 1.9 && !v.traits.includes('regrowth'));   // 0347: rulers of his level have 1.9 times the health
});

test('the crown pays three gifts to every class', async () => {
  const rows = await sql(`select id, reward_item from public.quests where id like 'first\\_%' and reward_item like 'crown\\_%'`);
  assert.equal(rows.length, 24);   // seven sides and the kingdoms of players (0357)
  const p = await hero('Vassal', "class = 'arcanist', level = 15, side = 'ashcross'");
  await sql(`insert into public.character_quests (character_id, quest_id, status, progress, times_done, accepted_at)
    select $1, id, 'claimed', need, 1, now() from public.quests where id ~ '^first_ashcross_[1-7]$'`, [p.heroId]);
  await sql(`insert into public.character_quests (character_id, quest_id, status, progress, times_done, accepted_at) values ($1, 'first_ashcross_8', 'ready', 1, 0, now())`, [p.heroId]);
  await at(p, 'ashcross', 'ashcross_steward');
  await p.call('claim_quest', { p_id: 'first_ashcross_8' });
  const { n } = await one(`select count(*)::int n from public.inventory where character_id = $1 and item_id = 'crown_ashcross_1'`, [p.heroId]);
  assert.equal(n, 1);
});

test('choosing a subclass and a specialization finishes the quests about them, in either order', async () => {
  const p = await hero('Chooser', "class = 'warden', level = 20, side = 'kaldmark'");
  await sql(`insert into public.character_quests (character_id, quest_id, status, progress, times_done, accepted_at)
    select $1, id, 'claimed', need, 1, now() from public.quests where id ~ '^first_kaldmark_[1-4]$'`, [p.heroId]);
  await at(p, 'skarnhold', 'skarnhold_steward');
  // quest first, choice after
  await p.call('accept_quest', { p_id: 'first_kaldmark_5' });
  assert.equal(await status(p, 'first_kaldmark_5'), 'active');
  await p.call('choose_role', { p_role: 'guardian' });
  assert.equal(await status(p, 'first_kaldmark_5'), 'ready');
  await p.call('claim_quest', { p_id: 'first_kaldmark_5' });
  // choice first, quest after
  await sql(`insert into public.character_quests (character_id, quest_id, status, progress, times_done, accepted_at)
    select $1, id, 'claimed', need, 1, now() from public.quests where id ~ '^first_kaldmark_[6-9]$'`, [p.heroId]);
  await p.call('choose_subclass', { p_subclass: 'bulwark' });
  await p.call('accept_quest', { p_id: 'first_kaldmark_10' });
  assert.equal(await status(p, 'first_kaldmark_10'), 'ready');
});
