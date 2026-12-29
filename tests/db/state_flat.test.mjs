// v0.39.7: get_my_state() is one function instead of a dozen around each other, and who-is-here, prices, the effects of
// the weather and the weather map are worked out in a cheaper way. The old, slow way lives on in reference/state_v0396.sql;
// every answer must be the same, key by key: a key that is missing on one side and null on the other counts as a difference.
// v0.42.0: so is the stat sheet (reference/sheet_v0416.sql).
// STATE_FULL=1 compares every class with every race at more levels (minutes; done before the release).
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { db, useDb, sql, Player, clime } from './helpers.mjs';

useDb();
const FULL = !!process.env.STATE_FULL;
const reference = ['state_v0396', 'sheet_v0416'].map((f) => readFileSync(new URL(`./reference/${f}.sql`, import.meta.url), 'utf8')).join('\n');
/** Left out on purpose where the old answer had no key at all: the client reads them with `?.` and `??`, never with `in`. */
const NULL_IS_MISSING = new Set(['salvage', 'curse', 'curse_lift']);

/** Paths where a and b differ. */
function diff(a, b, path = '', out = []) {
  if (a && b && typeof a === 'object' && typeof b === 'object' && Array.isArray(a) === Array.isArray(b)) {
    for (const k of new Set([...Object.keys(a), ...Object.keys(b)])) {
      if (NULL_IS_MISSING.has(k) && path.startsWith('.inventory.') && a[k] == null && b[k] == null) continue;
      if (!(k in a) || !(k in b)) out.push(`${path}.${k}: ${k in a ? 'gone' : 'new'} (${JSON.stringify(k in a ? a[k] : b[k])?.slice(0, 80)})`);
      else diff(a[k], b[k], `${path}.${k}`, out);
    }
  } else if (!Object.is(a, b)) out.push(`${path}: ${JSON.stringify(a)?.slice(0, 80)} -> ${JSON.stringify(b)?.slice(0, 80)}`);
  return out;
}
const as = (user) => sql(`select set_config('request.jwt.claim.sub', $1, true)`, [user]);
/** Both answers for this hero, at the same moment of the same transaction. */
async function same(user, what) {
  await as(user);
  await sql('select public.stats_forget()');
  const [{ o, n }] = await sql('select pg_temp.ref_get_my_state() o, public.get_my_state() n');
  // v0.41.6: new in the answer, so there is nothing old to compare with (light_travel.test.mjs and embers.test.mjs look at them).
  for (const k of ['quests_now', 'pouch', 'tally', 'embers']) delete n[k];
  if (n?.bag) for (const k of ['reserved', 'waiting']) delete n.bag[k];   // v0.43.1 (waiting_goods.test.mjs)
  for (const i of n?.inventory ?? []) delete i.rolled;   // v0.43.1 (rolled_lines.test.mjs)
  assert.deepEqual(diff(o, n), [], `state of ${what}`);
  if (n) {
    const [h] = await sql(`select (select to_jsonb(s) from pg_temp.ref_char_stats_calc($1) s) o, (select to_jsonb(s) from public.char_stats($1) s) n, pg_temp.ref_perk_bonus_sheet($1) po, public.perk_bonus_sheet($1) pn`, [n.character.id]);
    assert.deepEqual(diff(h.o, h.n), [], `sheet of ${what}`);
    assert.deepEqual(diff(h.n, n.stats), [], `sheet in the state of ${what}`);
    assert.deepEqual(diff(h.po, h.pn), [], `bonuses of ${what}`);
  }
  return n;
}
async function sameNearby(user, what) {
  await as(user);
  const [{ o, n }] = await sql('select pg_temp.ref_nearby() o, public.nearby() n');
  assert.equal(n.here_n, o.here.length, `${what}: here_n`);
  delete n.here_n;
  // 0342: the title is new in the answer. It is what the row of that hero says; everything else is as before.
  const worn = new Map((await sql('select id, title from public.characters where id = any($1::uuid[])', [n.here.map((h) => h.id)])).map((r) => [r.id, r.title]));
  for (const h of n.here) {
    assert.ok('title' in h && h.title === worn.get(h.id), `${what}: the title of ${h.name}`);
    delete h.title;
  }
  assert.deepEqual(diff(o, n), [], `nearby of ${what}`);
  return n;
}

/** Test heroes of the lab: classes, races and paths in turn, dressed and trained for their level. */
async function crowd(boss, count, set, squad) {
  const out = [];
  for (let k = 0; k < count; k += 9) {
    const made = await boss.call('lab_spawn', { p_count: Math.min(9, count - k), p_opts: { squad: `${squad}${k}`, set: { role: 'auto', spec: 'auto', stats: 'auto', gear: 'auto', skills: 'auto', side: 'spread', gold: 50000, heal: true, ...set(k) } } });
    out.push(...made.map((m) => m.id));
  }
  return sql(`select c.* from public.characters c where id = any($1) order by array_position($1, id)`, [out]);
}
async function boss() {
  const p = await Player.create('Statelord');
  await sql(`insert into public.admins (user_id, added_by) values ($1, 'test')`, [p.userId]);
  await sql(`update public.lab_switch set enabled = true, max_bots = 5000`);
  return p;
}

/** One known dish (a clean database has none): cooked for real. */
const STEW = { ing_barley: 2, ing_turnips: 1, ing_well_water: 1, ing_rock_salt: 1 };
async function dish(p) {
  await sql(`update public.characters set location = 'hearthmoor', city_spot = 'hearthmoor_kitchen', action = null where id = $1`, [p.heroId]);
  for (const [k, q] of Object.entries(STEW)) await sql('select public.res_add($1::uuid, $2::text, $3::int)', [p.heroId, k, q]);
  return (await p.cook({ p_items: STEW, p_method: 'stew' })).dish_id;
}

/** Everything a hero can own, wear or be in the middle of. Hero i takes every n-th of them, so that they also meet each other. */
const ONCE = `insert into public.inventory (character_id, item_id, equipped, equip_slot, quality, quality_mult, rarity, bonus, durability, max_durability)`;
const TRAITS = {
  mount: `${ONCE} select $1, t.id, true, 'mount', 'superior', 1.1, null, '{}', 40, 100 from public.item_templates t where t.slot = 'mount' and t.base_id is null
            and not exists (select 1 from public.inventory where character_id = $1 and equip_slot = 'mount') order by md5(t.id || $1::text) limit 1`,
  trained: `update public.inventory set mount_train = '{"gait": 2, "bags": 1, "barding": 3}' where character_id = $1 and equip_slot = 'mount'`,
  bag: `select public.roll_item($1, x.id) from (select id from public.item_templates where base_id is null and slot in ('weapon', 'chest', 'ring', 'artifact', 'backpack', 'belt', 'tool', 'camp', 'tome', 'arrows', 'necklace', 'mount')
            order by md5(id || $1::text) limit 14) x`,
  cursed: `select public.curse_item(id) from public.inventory where character_id = $1 and id in (select id from public.inventory where character_id = $1 order by equipped desc, id limit 4)`,
  known: `update public.inventory set curse = curse || '{"known": true}' where character_id = $1 and curse is not null and id % 2 = 0`,
  worn_out: `update public.inventory set durability = greatest(0, max_durability - id % 40)::int, enchanted = id % 7 = 0, locked = id % 5 = 0, upgrade = id % 4, maker = case when id % 3 = 0 then 'Smith' end where character_id = $1 and max_durability is not null`,
  tempered: `update public.inventory set temper = 'ingot_3', temper_bonus = '{"str": 2}', bonus = coalesce(bonus, '{}') || '{"str": 2, "crit": 0.01}' where character_id = $1 and id % 3 = 1`,
  hearts: `update public.inventory set heart = 'heart_frost', heart_bonus = '{"agi": 3}', bonus = coalesce(bonus, '{}') || '{"agi": 3}' where character_id = $1 and id % 4 = 1`,
  reforged: `update public.inventory set reforged = (select id from public.item_templates where slot = 'chest' and base_id is null order by md5(id || $1::text) limit 1) where character_id = $1 and id % 6 = 2`,
  arrows: `insert into public.character_arrows (character_id, item_id, qty) select $1, id, 10 + row_number() over () from (select id from public.item_templates where slot = 'arrows' order by md5(id) limit 3) x on conflict do nothing`,
  pick: `update public.characters set arrow_pick = (select item_id from public.character_arrows where character_id = $1 limit 1) where id = $1`,
  masteries: `insert into public.character_masteries select $1, id from public.masteries order by md5(id || $1::text) limit 3 on conflict do nothing`,
  training: `insert into public.character_trainings select $1, id, 2 from public.trainings order by md5(id || $1::text) limit 4 on conflict do nothing`,
  perks: `insert into public.character_perks (character_id, perk_id, rank) select $1, id, 1 from public.perks where class in ('web', 'branch') and kind <> 'start' order by md5(id || $1::text) limit 25 on conflict do nothing`,
  sigils: `insert into public.hero_sigils (character_id, sigil) select $1, id from public.sigils order by md5(id || $1::text) limit 3 on conflict do nothing`,
  socket: `update public.character_skills set sigils = array(select sigil from public.hero_sigils where character_id = $1 limit 2) where character_id = $1 and equipped`,
  companion: `insert into public.character_companions (character_id, merc_id, name, level, active, rarity, xp) select $1, id, 'Pell', 7, true, 'rare', 5 from public.mercenaries order by md5(id || $1::text) limit 1`,
  hides: `insert into public.character_hides (character_id, trait, worn) select $1, trait, random() < 0.5 from public.hides order by md5(trait || $1::text) limit 5 on conflict do nothing`,
  deeds: `insert into public.hero_deeds (character_id, d) values ($1, '{"wins": 120, "night": 7}') on conflict (character_id) do update set d = excluded.d`,
  records: `insert into public.monster_records (character_id, monster_id, fights, kills, auto_style, last_win_at) select $1, id, 5, 4, case when random() < 0.3 then '{"skill": false, "rest_at": 70}'::jsonb end, now() - interval '3 minutes' from public.monsters order by md5(id || $1::text) limit 30 on conflict do nothing`,
  stores: `insert into public.character_resources (character_id, resource_id, qty) select $1, id, 7 from public.resources order by md5(id || $1::text) limit 40 on conflict do nothing`,
  profs: `insert into public.character_proficiencies (character_id, prof_id, xp) select $1, id, 4000 from public.proficiencies on conflict (character_id, prof_id) do update set xp = excluded.xp`,
  relics: `insert into public.character_relics (character_id, relic_id) select $1, id from public.story_relics order by md5(id || $1::text) limit 3 on conflict do nothing`,
  writ: `insert into public.border_writs (character_id, side, until) select $1, id, now() + interval '1 hour' from public.sides limit 2 on conflict do nothing`,
  old_writ: `insert into public.border_writs (character_id, side, until) select $1, id, now() - interval '1 hour' from public.sides order by id desc limit 1 on conflict do nothing`,
  repute: `insert into public.character_reputation (character_id, side, rep) select $1, id, 10 * row_number() over () from public.sides on conflict do nothing`,
  bank: `insert into public.bank_accounts (owner_id, gold) values ($1, 500) on conflict (owner_id) do update set gold = 500`,
  loan: `insert into public.bank_accounts (owner_id, gold, loan, loan_rate, loan_days, loan_at, loan_due) values ($1, 0, 1000, 0.05, 7, now() - interval '3 days', now() + interval '4 days')
           on conflict (owner_id) do update set gold = 0, loan = 1000, loan_rate = 0.05, loan_days = 7, loan_at = now() - interval '3 days', loan_due = now() + interval '4 days'`,
  late: `update public.bank_accounts set late = 1100 where owner_id = $1`,
  home: `insert into public.homes (owner_id, city) values ($1, 'hearthmoor') on conflict do nothing`,
  meal: `insert into public.character_meals (character_id, slot, dish_id, until, since) select $1, 'meal', (select id from public.dishes order by id limit 1), now() + interval '1 hour', now() - interval '1 minute' where exists (select 1 from public.dishes) on conflict do nothing`,
  rested: `update public.characters set rested_since = now() - interval '1 hour', rested_until = now() + interval '3 hours', rested_pct = 0.1, rested_work = 0.1, rested_fight = 0.05 where id = $1`,
  hungry: `update public.characters set hunger = 10, thirst = 80, food_at = now() - interval '1 hour' where id = $1`,
  respec: `update public.characters set free_respec_until = now() + interval '1 day', bonus_perk_points = 3 where id = $1`,
  hurt: `update public.characters set hp = 5, hp_updated_at = now() - interval '20 seconds', mana = 1, mana_updated_at = now() - interval '9 seconds' where id = $1`,
  wild: `update public.characters set location = (select id from public.zones where not coalesce(city, false) and trade is null and dungeon is null order by md5(id || $1::text) limit 1), city_spot = null where id = $1`,
  dark: `update public.characters set location = 'mossy_hollow', city_spot = null, hp_updated_at = now() - interval '10 minutes' where id = $1`,
  dungeon: `update public.characters set location = (select id from public.zones where dungeon is not null order by md5(id || $1::text) limit 1), city_spot = null where id = $1`,
  quarry: `update public.characters set location = (select id from public.zones where gather is not null order by md5(id || $1::text) limit 1), city_spot = null where id = $1`,
  camp: `insert into public.camps (owner_id, zone_id, lit_until) select id, location, now() + interval '2 hours' from public.characters where id = $1 and not exists (select 1 from public.camps where owner_id = $1)`,
  sit: `update public.characters c set camp_sit = k.id, camp_sit_at = now() from public.camps k where c.id = $1 and k.zone_id = c.location`,
  ward: `update public.characters set ward_until = now() + interval '1 hour', wanted_until = now() + interval '1 hour', pvp_bounty = 25, pvp_safe_until = now() + interval '1 minute' where id = $1`,
  muted: `update public.characters set muted_until = now() + interval '1 hour' where id = $1`,
  travel: `update public.characters set action = 'travel', action_zone = (select id from public.zones where city order by md5(id || $1::text) limit 1), action_started_at = now(), action_ends_at = now() + interval '5 minutes', route = '{}' where id = $1`,
  gather: `update public.characters set action = 'gather', action_zone = location, action_started_at = now(), action_ends_at = now() + interval '20 seconds', gather_left = 4 where id = $1`,
};

test('the state is the same as the slow way, for every class and race and whatever a hero owns or is doing', { timeout: 3_600_000 }, async () => {
  await sql(reference);
  const b = await boss();
  await dish(b);
  const names = Object.keys(TRAITS), classes = await sql(`select distinct class from public.class_roles`), seen = { classes: new Set(), races: new Set() };
  const total = FULL ? classes.length * 4 : classes.length;
  const levels = FULL ? [70, 45, 12, 5] : [70, 30];
  const heroes = await crowd(b, total, (k) => ({ level: levels[(k / 9) % levels.length], class: 'random', race: 'spread' }), 'a');
  // every class at least once, whatever the dice said
  for (const [i, h] of heroes.entries()) {
    const cl = classes[i % classes.length].class;
    if (h.class !== cl) await sql(`select public.lab_setup_one($1, $2, $3, $4, null)`, [h.id, h.user_id, { free: true, class: cl, role: 'auto', spec: 'auto', skills: 'auto', gear: 'auto' }, i + 1]);
  }
  const got = {};
  const hit = (k, v) => { if (v) got[k] = (got[k] ?? 0) + 1; };
  const broken = [];
  for (const [i, h] of heroes.entries()) {
    if (i % 3 === 0) await clime({ on: false }); else await clime({ on: true, night: i % 3 === 1 });
    let s = await same(h.user_id, `${h.name}, fresh`);
    seen.classes.add(s.character.class); seen.races.add(s.character.race);
    // hero i takes the traits in a different order and stops at three points on the way to look
    const mine = names.filter((_, k) => (k * 7 + i * 3) % 4 !== 0);
    for (const [k, t] of mine.entries()) {
      await sql('savepoint trait');
      try { await sql(TRAITS[t].replaceAll('$1', '$1::uuid'), [h.id]); await sql('release savepoint trait'); hit(`set:${t}`, true); }
      catch (e) { await db.query('rollback to savepoint trait'); if (!broken.includes(`${t}: ${e.message}`)) broken.push(`${t}: ${e.message}`); }
      if (k % 12 === 11 || k === mine.length - 1) {
        s = await same(h.user_id, `${h.name} (${s.character.class}, ${s.character.race}, level ${s.character.level}) with ${mine.slice(0, k + 1).join(', ')}`);
        hit('mount', s.mount); hit('curse', s.inventory.some((x) => x.curse)); hit('unknown curse', s.inventory.length); hit('quiver', s.quiver.length); hit('masteries', s.masteries.length);
        hit('bank', s.bank); hit('late', s.bank?.late); hit('gather', s.gather); hit('hides', s.hides); hit('night', s.clime.night); hit('underground', s.clime.underground);
        hit('gloom', s.clime.gloom > 0); hit('camp', s.clime.my_camp); hit('relics', s.relics.length); hit('sigils', Object.keys(s.skill_sigils).length); hit('trainings', Object.keys(s.trainings).length);
        hit('reps', Object.keys(s.reps).length); hit('writs', Object.keys(s.border_writs).length); hit('salvage', s.inventory.some((x) => x.salvage)); hit('repair', s.inventory.some((x) => x.repair_cost));
        hit('answer', s.answer); hit('written', s.written && Object.keys(s.written).length); hit('tune', s.tune); hit('temper', s.inventory.some((x) => x.temper)); hit('heart', s.inventory.some((x) => x.heart)); hit('reforged', s.inventory.some((x) => x.reforged)); hit('meal', mine.slice(0, k + 1).includes('meal'));
      }
    }
  }
  assert.deepEqual(broken, [], 'traits that could not be given');
  assert.equal(seen.classes.size, classes.length, 'every class was looked at');
  if (process.env.STATE_SHOW) console.log(heroes.length, 'heroes', seen.races, got);
  for (const k of ['mount', 'curse', 'quiver', 'masteries', 'bank', 'late', 'gather', 'hides', 'night', 'underground', 'gloom', 'camp', 'relics', 'sigils', 'trainings', 'reps', 'writs', 'salvage', 'repair', 'temper', 'heart', 'reforged', 'meal'])
    assert.ok(got[k] > 0, `no hero had: ${k}`);
});

test('the same in the middle of things: fights, parties, guild wars, journeys, ships, camps, trades of blows', { timeout: 600_000 }, async () => {
  await sql(reference);
  const make = async (name, level = 30, zone = 'mossy_hollow') => {
    const p = await Player.create(name);
    await sql(`update public.characters set level = $2, str = 60, vit = 80, gold = 500000, pvp_safe_until = null where id = $1`, [p.heroId, level]);
    await p.moveTo(zone);
    await sql('select public.set_hp($1, 100000)', [p.heroId]);
    await sql(`insert into public.monster_records (character_id, monster_id, kills) values ($1, 'thornrat', 100), ($1, 'bramble_wolf', 100) on conflict (character_id, monster_id) do update set kills = 100`, [p.heroId]);
    return p;
  };
  const both = async (p, what) => { const s = await same(p.userId, what); await sameNearby(p.userId, what); return s; };
  const nobody = await Player.create();   // an account without a hero
  await as(nobody.userId);
  assert.deepEqual((await sql('select pg_temp.ref_get_my_state() o, public.get_my_state() n'))[0], { o: null, n: null });

  await clime({ on: true, night: true });
  const a = await make('Middlea'), b = await make('Middleb'), c = await make('Middlec', 28), d = await make('Middled', 29);
  for (const p of [a, b, c, d]) await p.call('nearby');
  let s = await both(a, 'an idle hero at night');
  assert.equal(s.battle, null);

  // a fight alone, then a won one
  await a.call('start_fight', { p_monster: 'thornrat' });
  s = await both(a, 'a hero in a fight');
  assert.equal(s.battle.status, 'active');
  for (let i = 0; i < 60 && (await a.call('fight_action', { p_action: 'attack' })).status === 'active'; i++);
  await both(a, 'a hero after a fight');

  // guilds, one in the same guild, one at war with us; a cargo that is worth robbing; a bounty
  const guild = async (name, tag, side) => (await sql(`insert into public.guilds (name, tag, side, treasury) values ($1, $2, $3, 100000) returning id`, [name, tag, side]))[0].id;
  const g1 = await guild('Flat Lances', 'FLA', 'sunreach'), g2 = await guild('Flat Holdfast', 'FHO', 'kaldmark');
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $3, 'leader'), ($1, $4, 'member'), ($2, $5, 'leader')`, [g1, g2, a.heroId, b.heroId, c.heroId]);
  await sql(`update public.characters set side = case when id = $1 then 'kaldmark' else 'sunreach' end where id = any($2)`, [c.heroId, [a.heroId, b.heroId, c.heroId]]);
  await sql(`insert into public.guild_invites (guild_id, character_id, invited_by) values ($1, $2, $3)`, [g1, d.heroId, a.heroId]);
  await sql(`insert into public.guild_wars (attacker, defender, status, opens_at, ends_at, declared_by, claims) values ($1, $2, 'open', now(), now() + interval '3 days', $3, '{}')`, [g1, g2, a.heroId]);
  await sql(`insert into public.war_sides (war_id, guild_id, side, joined_at) select w.id, x.g, x.s, now() from public.guild_wars w, (values ($1::uuid, 'a'), ($2::uuid, 'd')) x(g, s) where w.attacker = $1::uuid`, [g1, g2]);
  await sql(`insert into public.character_resources (character_id, resource_id, qty) select $1, id, 500 from public.resources where kind = 'cargo' order by id limit 1 on conflict (character_id, resource_id) do update set qty = 500`, [c.heroId]);
  await sql(`update public.characters set pvp_bounty = 30, wanted_until = now() + interval '1 hour', escort_until = now() + interval '1 hour' where id = $1`, [c.heroId]);
  for (const p of [a, b, c, d]) await both(p, 'heroes of guilds at war');
  const sees = (await a.call('nearby')).here.find((h) => h.id === c.heroId);
  assert.deepEqual([sees.war, sees.loaded, sees.wanted, sees.escort, sees.bounty], [true, true, true, true, 30]);

  // a duel: asked, live, over; then somebody attacked in the open
  await a.call('pvp_challenge', { p_target: b.heroId, p_stake: 5 });
  await both(b, 'a hero with a challenge'); await both(a, 'a hero who challenged');
  const [{ id: duel }] = await sql(`select id from public.pvp_fights where status = 'pending' and target = $1`, [b.heroId]);
  await b.call('pvp_accept', { p_id: duel });
  s = await both(a, 'a hero in a duel');
  assert.equal(s.pvp_id, Number(duel));
  await both(d, 'a hero who watches a duel');
  await sql(`update public.pvp_fights set status = 'done', winner = 'a', ended_at = now(), turn_ends_at = null, open = true where id = $1`, [duel]);
  await sql(`update public.characters set action = null, action_zone = null where id = any($1)`, [[a.heroId, b.heroId]]);
  for (const p of [a, b]) assert.equal((await sameNearby(p.userId, 'after a duel')).recent.length, 1);

  // a party, its fight, a call for help, Group Auto-Battle
  const [{ id: party }] = await sql(`insert into public.parties (leader_id) values ($1) returning id`, [a.heroId]);
  await sql(`insert into public.party_members (party_id, character_id) select $1, unnest($2::uuid[])`, [party, [a.heroId, b.heroId]]);
  await both(a, 'a party'); await both(d, 'a hero who sees a party');
  await a.call('party_start_fight', { p_monster: 'bramble_wolf' });
  await sql(`update public.party_fights set open_help = true, called_by = $1 where status = 'active'`, [a.heroId]);
  s = await both(a, 'a fight of a party');
  assert.ok(s.battle.group_id);
  await both(d, 'a hero who hears a call for help');
  await sql(`update public.battles set status = 'won', ended_at = now() where group_id is not null and status = 'active'`);
  await sql(`update public.party_fights set status = 'won', ended_at = now() where status = 'active'`);
  await sql(`update public.characters set action = null, action_zone = null where id = any($1)`, [[a.heroId, b.heroId]]);
  await a.call('party_auto_start', { p_monster: 'thornrat', p_opts: {} });
  s = await both(b, 'Group Auto-Battle');
  assert.ok(s.character.group_auto);
  await a.call('party_auto_stop');

  // alone: Auto-Battle, gathering, a road, a camp, a guest at it, a ban
  await d.call('start_auto', { p_monster: 'thornrat' });
  await d.call('sync');
  s = await both(d, 'Auto-Battle');
  assert.equal(s.character.auto_monster, 'thornrat');
  await d.call('stop_auto');
  const [{ id: quarry }] = await sql(`select id from public.zones where gather = 'mine' and gather_tier = 1 and dungeon is null and region is not null order by id limit 1`);
  await d.moveTo(quarry);
  await d.call('gather', { p_times: 5 });
  s = await both(d, 'gathering');
  assert.equal(s.character.action, 'gather');
  await d.call('gather_stop');
  await d.moveTo('mossy_hollow');
  await sql(`update public.characters set action = null where id = $1`, [d.heroId]);
  const [{ id: camp }] = await sql(`insert into public.camps (owner_id, zone_id, lit_until, open_to) values ($1, 'mossy_hollow', now() + interval '2 hours', 'all') returning id`, [d.heroId]);
  await both(d, 'the owner of a camp');
  await sql(`update public.characters set camp_sit = $2, camp_sit_at = now() where id = $1`, [b.heroId, camp]);
  assert.ok((await both(b, 'a guest at a camp')).clime.sit_camp);
  await sql(`update public.characters set banned_until = now() + interval '1 hour' where id = $1`, [b.heroId]);
  await as(b.userId);
  assert.deepEqual((await sql('select pg_temp.ref_get_my_state() o, public.get_my_state() n'))[0], { o: null, n: null });

  // a captain in the harbour and at sea
  const parts = { plank: 'plank_1', ingot: 'ingot_1', leather: 'leather_1', cutgem: 'cutgem_1', herb: 'herb_1' };
  const cap = await make('Middlecap', 30, 'mosshithe');
  await sql(`update public.characters set city_spot = 'mosshithe_harbour' where id = $1`, [cap.heroId]);
  const [{ id: ship }] = await sql(`insert into public.ships (owner_id, name, hull, build, parts, state, city, hp, sailors, rations)
    select $1, 'The Flat', 'skiff', 'even', $2::jsonb, 'docked', 'mosshithe', (public.ship_spec('skiff', 'even', $2::jsonb) ->> 'hp')::numeric, (public.ship_spec('skiff', 'even', $2::jsonb) ->> 'sailors')::int, 100 returning id`, [cap.heroId, JSON.stringify(parts)]);
  await cap.call('ship_board', { p_ship: ship });
  await both(cap, 'aboard in the harbour');
  const [{ id: water }] = await sql(`select w.id from public.sea_ports p join public.sea_waters w on p.region = any(w.shore) where p.city = 'mosshithe' order by w.id limit 1`);
  await cap.call('ship_sail', { p_ship: ship, p_route: [water] });
  s = await both(cap, 'at sea');
  assert.equal(s.character.action, 'sail');
});

test('prices, the effects of the sky and the weather map are what they were', { timeout: 600_000 }, async () => {
  await sql(reference);
  // one made-up piece of every sort of thing (of every fourth without STATE_FULL): odd rarities, tempers, hearts, makers, reforged ones
  const [r] = await sql(`with t as (select t.*, row_number() over (order by md5(t.id)) n from (select * from public.item_templates order by md5(id) limit ${FULL ? 'all' : 1500}) t),
      i as (select t.n, (jsonb_populate_record(null::public.inventory, jsonb_build_object('id', t.n, 'item_id', t.id, 'quality_mult', (array[0.8, 1, 1.15, 1.3])[1 + t.n % 4], 'enchanted', t.n % 9 = 0,
              'rarity', (array[null, 'trash', 'common', 'rare', 'epic', 'legendary', 'mythical'])[1 + t.n % 7], 'maker', case when t.n % 5 < 2 then 'Smith' end, 'durability', t.n % 30, 'max_durability', case when t.n % 8 <> 0 then 40 end,
              'bonus', (array['{}', '{"str": 2}', '{"str": 2, "agi": 1, "crit": 0.01}', '{"vit": 5, "str": 1}'])[1 + t.n % 4]::jsonb,
              'temper_bonus', (array[null, '{"str": 2}', '{"str": 3}'])[1 + t.n % 3]::jsonb, 'heart_bonus', (array[null, null, '{"agi": 1}', '{"vit": 5}', '{"vit": 4}'])[1 + t.n % 5]::jsonb,
              'reforged', case when t.n % 6 = 0 then (select x.id from t x where x.n = 1 + (t.n * 7) % 1500) when t.n % 97 = 0 then 'no such thing' end)))::public.inventory as i from t)
    select count(*)::int n, count(*) filter (where i.i is null)::int empty,
           count(*) filter (where public.junk_pay(i.i, x) is distinct from pg_temp.ref_junk_pay(i.i, x))::int pay,
           count(*) filter (where public.inv_value(i.i, x) is distinct from pg_temp.ref_inv_value(i.i, x))::int val,
           count(*) filter (where public.repair_cost(i.i, x) is distinct from pg_temp.ref_repair_cost(i.i, x))::int fix,
           count(distinct public.junk_pay(i.i, x))::int kinds
      from i join public.item_templates x on x.id = (i.i).item_id`);
  assert.deepEqual([r.empty, r.pay, r.val, r.fix], [0, 0, 0, 0]);
  assert.ok(r.n >= (FULL ? 5000 : 1500) && r.kinds > 300, `${r.n} pieces, ${r.kinds} prices`);
  for (const night of [true, false]) {
    await clime({ on: true, night });
    const [w] = await sql(`select count(*)::int n, count(*) filter (where public.clime_fx(r.id, k, t) is distinct from pg_temp.ref_clime_fx(r.id, k, t))::int off,
        count(*) filter (where (public.clime_fx_all(r.id, array[k], t) ->> k)::numeric is distinct from pg_temp.ref_clime_fx(r.id, k, t))::int off2
        from (select id from public.regions order by md5(id) limit 40) r, unnest(array['travel', 'gloom', 'y_herbs', 'xp', 'nothing']) k, (select now() + i * interval '31 hours' t from generate_series(0, 9) i) t`);
    assert.deepEqual([w.n, w.off, w.off2], [2000, 0, 0]);
  }
  // The map of the weather: worked out on the spot, written down, written down for another block or season, and with the sky off.
  const map = async (what, some = true) => {
    const [{ o, n }] = await sql('select pg_temp.ref_clime_map() o, public.clime_map() n');
    const { roads, ...rest } = n;   // 0326 added what the sky makes of a road; tests/db/mirrors.test.mjs compares it with clime_fx()
    assert.equal(roads !== null, some, `roads, ${what}`);
    assert.deepEqual(diff(o, rest), [], `weather map, ${what}`);
    assert.equal(Object.keys(n.weather).length > 50, some, what);
  };
  await clime({ on: true });
  await sql('delete from public.weather_now where true');
  await map('nothing written down');
  const [{ lands }] = await sql('select public.weather_fill() lands');
  assert.ok(lands > 500);
  await map('written down');
  assert.equal((await sql('select public.weather_fill() n'))[0].n, 0, 'nothing to do twice');
  await sql(`update public.weather_now set kind = 'storm', block = block - 1, until = now() where region in (select region from public.weather_now order by region limit 300)`);
  await sql(`update public.weather_now set kind = 'storm', season = 'no such season', until = now() where region in (select region from public.weather_now order by region desc limit 300)`);
  await map('of another block or season');
  assert.equal((await sql('select public.weather_fill() n'))[0].n, 600);
  await map('filled again');
  await clime({ on: false });
  await map('the sky switched off', false);
  // another rule of the weather: what was written down is forgotten
  await sql(`update public.weather_kinds set id = id where true`);
  assert.equal((await sql('select count(*)::int n from public.weather_now'))[0].n, 0);
});
