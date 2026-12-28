// v0.43.0 (migration 0346): a blow costs the server a good third less and says what it said before. What is now worked out in a short way is compared here with the
// long way: the answer with play_parts(), one skill with the list of all, the helpers of a duel with the rule in plain words, and what a blow sets off with what belongs to it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { heldHashes, mergeParts, whole } from '../../src/lib/parts.ts';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const BIG = 1000000;
const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? {})[0];
const list = async (q, v = []) => (await sql(q, v)).map((r) => Object.values(r)[0]);

/** A hero of a class with its first role, the skills of class and role, two passives with lines of their own, and a sigil on every other skill. */
async function hero(name, cls, level = 30) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = $2, role = (select r.id from public.class_roles r where r.class = $2 order by r.id limit 1), level = $3, str = 60, spirit = 60, vit = 60, gold = 100000 where id = $1`, [p.heroId, cls, level]);
  await sql(`insert into public.character_skills (character_id, skill_id, equipped) select c.id, s.id, true from public.characters c join public.skills s on public.skill_open(c, s)
              where c.id = $1 and s.scope in ('class', 'role', 'universal') and s.min_level <= $2 order by s.scope = 'universal', s.min_level, s.sort limit 12 on conflict do nothing`, [p.heroId, level]);
  await sql(`insert into public.character_perks (character_id, perk_id, rank) select $1, x.id, 1 from ((select id from public.perks where class = 'web' and position(':' in fx::text) > 0 order by id limit 3)
              union (select id from public.perks where sigil is not null order by id limit 2) union (select id from public.perks where rule_key is not null order by id limit 2)) x on conflict do nothing`, [p.heroId]);
  await sql(`update public.character_skills cs set sigils = array(select p.sigil from public.character_perks cp join public.perks p on p.id = cp.perk_id where cp.character_id = $1 and p.sigil is not null) where cs.character_id = $1 and length(cs.skill_id) % 2 = 0`, [p.heroId]);
  return p;
}
const row = async (id) => (await sql(`select to_jsonb(b) b from public.battles b where b.id = $1`, [id]))[0].b;
/** A foe that lasts, and a hero who does, too. */
async function solo(p) {
  await p.moveTo('mossy_hollow');
  const b = await p.call('start_fight', { p_monster: 'bramble_wolf' });
  await sql(`update public.battles set monster_hp = $2, monster_max_hp = $2, monster_atk = 1, hero_hp = 90000, hero_max_hp = 90000, distance = 1, mana = 900, max_mana = 900 where id = $1`, [b.id, BIG]);
  return b.id;
}

test('what a blow answers is what play_parts() says of the fight, piece for piece, and with what the player holds it is the whole fight', { timeout: 240_000 }, async () => {
  for (const cls of ['warden', 'necromancer', 'marshal', 'augur', 'deathless', 'unwritten']) {
    const p = await hero(`Held${cls}`, cls), id = await solo(p), ids = await list(`select s.id from public.battles b, public.battle_skills(b) s where b.id = $1`, [id]);
    assert.ok(ids.length >= 5, `${cls} has skills`);
    let held = null, since = 0, refused = 0, changed = 0;
    for (let i = 0; i < 14; i++) {
      const act = i % 4 === 3 ? 'guard' : i % 2 ? 'attack' : `skill:${ids[(i / 2) % ids.length]}`, h = heldHashes(held) ?? {};
      const before = await row(id);
      const r = await p.call('fight_action', { p_action: act, p_since: since, p_battle: id, p_held: JSON.stringify(h) }).catch((e) => { refused++; assert.match(e.message, /./); });
      if (!r) { assert.deepEqual(await row(id), before, `${cls}: a refused ${act} changes nothing`); await sql(`update public.battles set mana = 900, skill_cds = '{}', distance = 1 where id = $1`, [id]); continue; }
      const b = await row(id), want = { ...b, log: b.log.slice(since), log_from: since };
      held = mergeParts(held, r); assert.ok(held, `${cls} ${act}: the pieces add up`);
      assert.deepEqual(whole(held), want, `${cls} ${act}: together it is the fight`);
      // the same from the function every other answer goes through, once with what is held now and once as nothing was held
      for (const had of [h, heldHashes(held), {}]) {
        const [{ a, e }] = await sql(`select public.fight_parts(b, $2, $3::jsonb) a, public.play_parts((to_jsonb(b) || jsonb_build_object('log_from', $2::int))::json, $3::jsonb) e from public.battles b where b.id = $1`, [id, since, JSON.stringify(had)]);
        assert.deepEqual(Object.keys(a.c ?? {}).sort(), Object.keys(e.c ?? {}).sort(), `${cls} ${act}: the same fields`);
        assert.equal(JSON.stringify(a).length, JSON.stringify(e).length, `${cls} ${act}: not one piece more`);
        assert.deepEqual([...(a.x ?? [])].sort(), [...(e.x ?? [])].sort());
      }
      if (i && JSON.stringify(r).length < JSON.stringify(want).length / 2) changed++;
      since = b.log.length;
    }
    assert.ok(refused < 6 && changed > 5, `${cls}: ${refused} refused, ${changed} small answers`);
  }
});

test('one skill worked out alone is the one from the list of all, and a skill that is not worn is none', { timeout: 240_000 }, async () => {
  for (const cls of ['warden', 'druid', 'tidecaller', 'oathsworn', 'unwritten', 'artificer']) {
    const p = await hero(`Single${cls}`, cls), id = await solo(p);
    await sql(`update public.character_skills set equipped = false where character_id = $1 and skill_id = (select min(skill_id) from public.character_skills where character_id = $1)`, [p.heroId]);
    for (const keep of [false, true]) {
      await sql(`select public.stats_keep($1)`, [keep]);
      const rows = await sql(`select s.id, to_jsonb(public.battle_skill(b, s.id)) a, (select to_jsonb(x) from public.battle_skills(b) x where x.id = s.id) e
                                from public.battles b, public.skills s where b.id = $1 and (s.class = $2 or s.scope = 'universal' or s.id in (select skill_id from public.character_skills where character_id = $3))`, [id, cls, p.heroId]);
      for (const { id: sk, a, e } of rows) assert.deepEqual(a?.id ? a : null, e, `${cls}: ${sk}`);
      const n = rows.filter((r) => r.e).length;
      assert.ok(n >= 6 && n < rows.length, `${cls}: ${n} of ${rows.length}`);
      await sql(`select public.stats_keep(false)`);
    }
    // a duel lists the same skills in the same order
    assert.deepEqual(await one(`select jsonb_agg(to_jsonb(s)) from public.pvp_skills($1) s`, [p.heroId]), await one(`select jsonb_agg(to_jsonb(s)) from public.battles b, public.battle_skills(b) s where b.id = $1`, [id]), cls);
  }
  assert.equal((await one(`select to_jsonb(public.battle_skill(b, 'no_such_skill')) from public.battles b limit 1`))?.id ?? null, null);
});

test('a blow in the middle of a fight does not ask what belongs to the end; the last one does, once', async () => {
  const p = await hero('Finisher', 'warden'), id = await solo(p);
  await sql(`create table public._ends (battle bigint, was text, now text)`);
  await sql(`create function public._end_seen() returns trigger language plpgsql as $$ begin insert into public._ends values (new.id, old.status, new.status); return null; end $$`);
  await sql(`create trigger _end_seen after update of status, ended_at on public.battles for each row execute function public._end_seen()`);
  const turn = await one(`select turn from public.battles where id = $1`, [id]);
  for (const a of ['attack', 'guard', 'attack', 'guard']) await p.call('fight_action', { p_action: a });
  assert.ok(await one(`select turn from public.battles where id = $1`, [id]) > turn, 'the blows were saved');
  assert.equal(await one(`select count(*)::int from public._ends`), 0, 'nobody was asked about an end');
  const xp = await one(`select xp::int from public.characters where id = $1`, [p.heroId]);
  await sql(`update public.battles set monster_hp = 1, m_state = m_state - 'pack', distance = 1 where id = $1`, [id]);
  let b; for (let i = 0; i < 20 && b?.status !== 'won'; i++) b = await p.call('fight_action', { p_action: 'attack' });
  assert.equal(b.status, 'won');
  assert.ok((await one(`select count(*)::int from public._ends where was = 'active' and now = 'won'`)) === 1, 'the end was seen once');
  const end = await row(id);
  assert.ok(end.ended_at && end.status === 'won');
  assert.ok(await one(`select xp::int from public.characters where id = $1`, [p.heroId]) > xp, 'the fight paid');
  assert.equal(await one(`select kills from public.monster_records where character_id = $1 and monster_id = 'bramble_wolf'`, [p.heroId]), 1, 'and is in the records');
  assert.equal(await one(`select count(*)::int from public.battles where character_id = $1 and status = 'active'`, [p.heroId]), 0);
});

test('what only one class can say is an unknown action for the others', async () => {
  const p = await hero('Plain', 'warden'), id = await solo(p), before = await row(id);
  for (const a of ['order:strike', 'plan:abc', 'back:1', 'omen:1', 'take:1', 'rewrite:1', 'call', 'swear:mercy', 'nonsense']) await assert.rejects(p.call('fight_action', { p_action: a }), /Unknown action/, a);
  await assert.rejects(p.call('fight_action', { p_action: 'skill:no_such_skill' }), /not equipped/);
  assert.deepEqual(await row(id), before);
});

test('in a duel: who still stands, whom a blow meets, whose gold is at stake', async () => {
  const me = (await Player.create('Standing')).heroId, you = (await Player.create('Facing')).heroId;
  let dice = 7; const roll = (n) => (dice = (dice * 1103515245 + 12345) % 2147483648) % n;
  const duel = `jsonb_populate_record(null::public.pvp_fights, $1::jsonb)`;
  for (let k = 0; k < 60; k++) {
    const f = Array.from({ length: 2 + roll(5) }, (_, i) => ({ id: String(i), side: i < 1 || (i > 1 && roll(2)) ? 'a' : 'b', ...(roll(3) ? (roll(2) ? { out: null } : {}) : { out: 'ko' }) }));
    const p = JSON.stringify({ state: { f, ...(roll(2) ? { stakers: [you] } : {}) }, side_a: [me], side_b: [you] });
    for (const s of ['a', 'b']) assert.equal(await one(`select public.pvp_standing(${duel}, $2)`, [p, s]), f.filter((x) => x.side === s && !x.out).length);
    const ai = roll(f.length), want = roll(f.length + 2) - 1, open = f.map((x, i) => (x.side !== f[ai].side && !x.out ? i : -1)).filter((i) => i >= 0);
    assert.equal(await one(`select public.pvp_target(${duel}, $2, $3)`, [p, ai, want]), open.includes(want) ? want : open[0] ?? null, `${p} ${ai} ${want}`);
    assert.equal(await one(`select public.pvp_target(${duel}, $2, null)`, [p, ai]), open[0] ?? null);
    assert.deepEqual(await one(`select public.pvp_stakers(${duel})::text[]`, [p]), JSON.parse(p).state.stakers ?? [me, you]);
  }
});

test('the small ones: a rally is remembered, a new foe in front is noticed, and as many dice are rolled as there are things', async () => {
  assert.deepEqual(await one(`select public.m_intent_mark('{"next": "rally", "a": 1}', 70)`), { next: 'rally', a: 1, rally_hp: 70 });
  assert.deepEqual(await one(`select public.m_intent_mark('{"next": "rally"}', null)`), { next: 'rally', rally_hp: null });
  assert.deepEqual(await one(`select public.m_intent_mark('{"next": "guard"}', 70)`), { next: 'guard' });
  const sig = (b) => one(`select public.battle_front_sig(jsonb_populate_record(null::public.battles, $1::jsonb))`, [JSON.stringify(b)]);
  assert.equal(await sig({ monster_name: 'Wolf', m_state: { cur: { id: 'w1' }, pack: [1, 2], phase: 2 } }), 'w1|Wolf|2|2');
  assert.equal(await sig({ monster_name: 'Wolf', m_state: {} }), 'Wolf|0|1');
  assert.equal(await sig({ monster_name: 'Wolf' }), 'Wolf|0|1');
  assert.match(await one(`select public.m_warning('rally', 'The Wolf')`), /^The Wolf rallies\. Deal 15% of its health this turn/);
  assert.equal(await one(`select public.m_warning('nothing', 'The Wolf')`), null);
  await sql(`select set_config('tv.rng_pg', '1', true)`);
  for (const [n, p, rolls] of [[6, 0.5, 6], [0, 0.5, 0], [6, 0, 0], [6, 1, 0]]) {
    await sql(`select setseed(0.3)`); const dice = []; for (let i = 0; i <= rolls; i++) dice.push(Number(await one(`select public.rnd()`)));
    await sql(`select setseed(0.3)`);
    assert.equal(await one(`select public.binom($1, $2)`, [n, p]), p === 1 ? n : dice.slice(0, rolls).filter((x) => x < p).length, `${n} at ${p}`);
    assert.equal(Number(await one(`select public.rnd()`)), dice[rolls], 'the next number is the next one');
  }
});
