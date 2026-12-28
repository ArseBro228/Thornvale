// What is played. Every scenario begins on fresh copies of the world (world.mjs) at the same moment. A step is
//   call(hero, function, args)   a call of a player on both sides; the answer from before the change says how it goes on
//   arrange(sql)                 something done by hand on both sides
//   ask(sql, args)               a look into the database from before the change
//   wait(seconds)                time goes by; every step takes one second by itself
import { heldHashes, mergeParts, whole } from '../../src/lib/parts.ts';

const heroes = (H) => Object.keys(H).filter((h) => H[h]?.uid && h !== 'Boss');
const oneOfEach = (H) => heroes(H).filter((h) => H[h].class);

/** Puts a hero somewhere with nothing to do and full health. `spot`: the kind of a place in the city, or the end of its id. */
async function put({ H, arrange }, h, zone, spot) {
  const id = H[h].id;
  await arrange(`update public.battles set status = 'lost', ended_at = now() where character_id = '${id}' and status = 'active';
    update public.characters set location = '${zone}', city_spot = null, action = null, action_zone = null, action_started_at = null, action_ends_at = null, hp_updated_at = now(), mana_updated_at = now(), mana = 100000 where id = '${id}';
    ${spot ? `update public.characters set city_spot = (select id from public.city_spots where city = '${zone}' and (kind = '${spot}' or id = '${zone}_${spot}') order by id = '${zone}_${spot}' desc, id limit 1) where id = '${id}';` : ''}
    select public.set_hp('${id}', 100000000)`);
}

// ---------------------------------------------------------------- questions

// What the screens of the game ask without an argument: about the hero, about the city around it, about the world.
const HERO = ['get_my_state', 'get_skill_points', 'nearby', 'profession_sheet', 'rune_state', 'chronicle', 'pulse', 'mail_count', 'mail_state', 'friends_state', 'my_guild', 'party_state', 'trade_state', 'pvp_poll', 'pvp_state', 'while_away', 'battles_recent',
  'auto_sessions_mine', 'larder', 'ground_here', 'camp_info', 'homes_state', 'home_bosses', 'help_far', 'my_chat_status', 'ship_state', 'settlement_state', 'war_board', 'siege_state', 'court_state', 'charter_state', 'water_sources', 'camps_here', 'online_now',
  'shops_open', 'secret_board', 'caravan_toll_state', 'auto_salvage_explain', 'combo_book', 'cook_hint'];
const TOWN = ['get_city_state', 'get_town', 'tavern_state', 'town_orders_state', 'junk_state', 'grocer_goods', 'embassy_state', 'bank_state', 'orders_state', 'engine_state', 'auction_browse', 'auction_browse_resources', 'auction_my_resources', 'trade_ledger', 'trade_news', 'home_street', 'enchant_info'];
const WORLD = ['clime_map', 'clime_almanac', 'ship_catalog', 'guild_list', 'guild_ladder', 'guild_banners', 'pvp_ladder', 'fallen_board', 'monster_variants_info', 'content_revs', 'rng_seeds', 'play_info', 'is_admin', 'support_state', 'guild_hall_state', 'kingdom_state', 'diplo_state', 'war_state', 'sea_ships', 'tr_languages'];

async function questions({ H, call }) {
  for (const [i, h] of heroes(H).entries()) {
    for (const fn of HERO) await call(h, fn);
    if (i % 3 === 0) for (const fn of TOWN) await call(h, fn);
  }
  for (const h of ['Gwarden', 'Gnecromancer', 'Trader', 'Newcomer']) for (const fn of [...WORLD, ...TOWN]) await call(h, fn);
}

async function questionsAbout({ H, call, ask }) {
  const all = heroes(H);
  for (const [i, h] of all.entries()) await call(all[(i + 5) % all.length], 'hero_look', { p_name: h });
  for (const [h, other] of [['Gwarden', 1], ['Gnecromancer', 0]]) {
    for (const p_region of ['sedgemoor', 'blackwater', 'frogmire']) await call(h, 'siege_quote', { p_region });
    await call(h, 'war_quote', { p_guild: H.guilds[other] });
    await call(h, 'city_works', { p_id: H.city });
  }
  for (const p_prof of ['smithing', 'alchemy', 'woodworking']) await call('Gmarshal', 'order_catalog_for', { p_prof });
  const [home] = await ask('select id::int from public.homes order by id limit 1');
  for (const h of ['Homeowner', 'Gartificer']) await call(h, 'home_look', { p_home: home.id });
  for (const args of [{ p_slot: 'chest' }, { p_search: 'a', p_sort: 'price' }, { p_filters: { rarity: 'rare' } }]) await call('Gtwinsoul', 'auction_browse', args);
  await call('Gtwinsoul', 'auction_browse_resources', { p_kind: 'ore' });
  for (const p_method of ['boil', 'roast', 'stew']) await call('Gbard', 'cook_preview', { p_items: { ing_oats: 2, ing_onions: 1, ing_well_water: 1 }, p_method });
  for (const h of ['Gwarden', 'Gmimic', 'Goathsworn', 'Gmonk']) {
    for (const { id } of await ask('select id::int from public.inventory where character_id = $1 order by equipped desc, id limit 3', [H[h].id])) await call(h, 'reforge_look', { p_inv: id, p_keep: true });
  }
  await call('Gunwritten', 'desk_preview', { p_slot: 'wr_1', p_a: 'strike', p_b: 'burn', p_ink: 'black' });
}

/** The client asks for several things in one request, says what it holds, and gets only what is new. Compared is what it holds in the end. */
async function batches({ H, both, compare, now, note }) {
  const ASKED = ['sync', 'get_my_state', 'nearby', 'party_state', 'ground_here', 'pvp_poll', 'trade_state'];
  for (const h of heroes(H).filter((_, i) => i % 4 === 0)) {
    const held = [{}, {}]; // before, after
    let n = 0;
    const send = async (fns, act) => {
      if (act) n++;
      const batch = (mine) => ({ p: { ...(act ? { k: `golden-${h}-${n}`, i: 'golden', n, t: Math.floor(now() * 1000) } : {}), c: [...(act ? [act] : []), ...fns.map((f) => ({ f, p: heldHashes(mine[f]) }))] } });
      const answers = await both(h, 'play', batch(held[0]), batch(held[1]));
      if (answers.some((a) => a.e)) return compare(...answers, h, 'play', { fns, act });
      const [x, y] = answers.map(({ r }, side) => {
        const parts = act ? r.r.slice(1) : r.r;
        for (const [i, e] of parts.entries()) {
          if (e.u || e.s || e.e) continue; // nothing new, the same, or an error
          const merged = mergeParts(held[side][fns[i]], e);
          if (merged) held[side][fns[i]] = merged;
          else note(`${h}: the pieces of ${fns[i]} do not fit ${side ? 'after' : 'before'} the change`);
        }
        return { r: { act: act && r.r[0], state: Object.fromEntries(fns.map((f) => [f, held[side][f] && whole(held[side][f])])) } };
      });
      compare(x, y, h, 'play', { fns, act });
    };
    await send(ASKED);
    await send(ASKED);
    await send(['sync', 'get_my_state'], { f: 'set_portrait', a: { p_look: null } });
    await send(['sync', 'get_my_state'], { f: 'equip_belt', a: { p_id: 'bandage', p_slot: 'belt1' } });
    await send(ASKED);
    // All pieces together are the whole answer.
    const full = await both(h, 'get_my_state');
    for (const [side, { r }] of full.entries()) {
      const mine = held[side].get_my_state && whole(held[side].get_my_state);
      const off = Object.keys(r ?? {}).filter((k) => mine && !['server_time', 'now', '_rev', 'hp', 'mana'].includes(k) && JSON.stringify(sorted(mine[k])) !== JSON.stringify(sorted(r[k])));
      if (off.length) note(`${h}: what the client holds is not the whole answer ${side ? 'after' : 'before'} the change: ${off.join(', ')}`);
    }
  }
}
const sorted = (v) => (Array.isArray(v) ? v.map(sorted) : v && typeof v === 'object' ? Object.fromEntries(Object.keys(v).sort().map((k) => [k, sorted(v[k])])) : v);

// ---------------------------------------------------------------- fights

/** What only heroes of one class can do and takes no turn: `cm` is what the fight tells about their class, `n` counts up. */
function ownWay(cls, cm = {}, skills, n) {
  const turn = (list) => list[n % list.length];
  switch (cls) {
    case 'marshal': return turn(['order:shields', 'order:focus', 'order:strike', 'plan:asg', 'plan:off']);
    case 'hourkeeper': return turn(['back:1', 'back:2', 'back:3']);
    case 'augur': return `omen:${turn(skills.filter((s) => s.id !== 'heavy_blow')).id}:${1 + (n % 2)}:${turn(['a', 's', 'n'])}`;
    case 'oathsworn': return !cm.o?.length && cm.kn?.length ? `swear:${turn(cm.kn).i}` : null;
    case 'tidecaller': return cm.bc?.length ? `take:${cm.bc[0]}` : null;
    case 'unwritten': return turn(['rewrite:burning', 'rewrite:marked', 'rewrite:cursed']);
    case 'twinsoul': return 'swap';
    default: return null;
  }
}
const skillsOf = ({ H, ask }, h) => ask('select k.skill_id id, s.kind, s.mana from public.character_skills k join public.skills s on s.id = k.skill_id where k.character_id = $1 and k.equipped order by k.skill_id', [H[h].id]);

/** What a player does next: the skill used least of those that are ready, within reach and affordable; now and then something else. */
function choose(b, skills, used, n) {
  const own = n % 3 === 1 && ownWay(b.hero?.class, b.h_state?.cm, skills, Math.floor(n / 3));
  if (own) return own;
  const flank = (b.m_state?.pack ?? []).findIndex((m) => m.in); // turning on another monster takes no turn either
  if (n % 5 === 3 && flank >= 0) return `target:${flank}`;
  if (n % 7 === 5) return 'guard';
  if (n % 11 === 9) return 'bandage';
  const reach = b.hero?.gear?.reach ?? 1;
  const [best] = skills.filter((s) => !b.skill_cds?.[s.id] && s.mana <= b.mana && (s.kind === 'support' || b.distance <= (s.kind === 'magic' ? 5 : reach)))
    .sort((x, y) => (used[x.id] ?? 0) - (used[y.id] ?? 0));
  if (!best || n % 5 === 4) return 'attack'; // or a step closer
  used[best.id] = (used[best.id] ?? 0) + 1;
  return `skill:${best.id}`;
}

async function fight(game, h, b, turns) {
  const skills = await skillsOf(game, h), used = {};
  for (let n = 0; n < turns && b?.status === 'active'; n++) {
    game.wait(3); // a turn cannot be played faster
    b = await game.call(h, 'fight_action', { p_action: choose(b, skills, used, n), p_since: null, p_battle: b.id }) ?? b;
  }
  return b;
}

/** Monsters of a kind at about a level, always the same ones for the same `seed`: [{ id, zone }]. */
const monsters = ({ ask }, where, level, seed) => ask(`select m.id, z.id zone from (select * from public.monsters m where m.level between $1 - 3 and $1 + 1 and ${where} order by md5(m.id || $2) limit 5) m
  join public.zones z on m.zone_id in (z.id, z.roam) where public.monster_here(m.id, z.id) order by md5(m.id || $2), z.id limit 1`, [level, seed]);

async function fights(game) {
  const { H, call, ask, wait } = game;
  for (const h of [...oneOfEach(H), 'Newcomer', 'Islander', 'Climber']) {
    const [{ level }] = await ask('select level from public.characters where id = $1', [H[h].id]);
    const [plain] = await monsters(game, `m.kind = 'normal' and cardinality(m.tricks) = 0 and m.pack is null and cardinality(m.traits) > ${level > 8 ? 0 : -1}`, level, `plain ${h}`);
    const [pack] = await monsters(game, `m.kind = 'normal' and cardinality(m.tricks) = 0 and m.pack is not null`, level, `pack ${h}`);
    const [boss] = await monsters(game, `m.kind = 'boss' and cardinality(m.tricks) = 0`, level, `boss ${h}`);
    // One with everything the hero can do, one against a pack on instinct, one against a boss that is broken off.
    if (plain) {
      await put(game, h, plain.zone);
      await fight(game, h, await call(h, 'start_fight', { p_monster: plain.id }), 24);
      await call(h, 'get_my_state');
    }
    if (pack) {
      await put(game, h, pack.zone);
      await call(h, 'start_fight', { p_monster: pack.id });
      for (let i = 0; i < 6; i++) {
        wait(31);
        await call(h, 'fight_action', { p_action: 'tick' });
      }
    }
    if (boss) {
      await put(game, h, boss.zone);
      const b = await fight(game, h, await call(h, 'start_fight', { p_monster: boss.id }), 9);
      if (b?.status === 'active') for (let i = 0; i < 3; i++) { wait(3); if ((await call(h, 'fight_action', { p_action: 'flee' }))?.status !== 'active') break; }
      await call(h, 'battles_recent', { p_limit: 5 });
    }
  }
}

/** A party fights: every hero with its own skills, `lazy` ones leave it to instinct. */
async function together(game, names, rounds, lazy = []) {
  const { call, wait } = game, active = names.filter((h) => !lazy.includes(h));
  const skills = {}, used = {};
  for (const h of active) { skills[h] = await skillsOf(game, h); used[h] = {}; }
  for (let n = 0; n < rounds; n++) {
    wait(lazy.length ? 31 : 3);
    let on = false;
    for (const h of active) {
      const { fight: f } = await call(h, 'party_state') ?? {};
      if (f?.status !== 'active' || f.mine?.status !== 'active') continue;
      on = true;
      if (f.heroes.find((x) => x.name === h).done) continue; // has played this turn: the others are not ready yet
      await call(h, 'fight_action', { p_action: choose(f.mine, skills[h], used[h], n) });
    }
    if (!on) break;
  }
  for (const h of names) await call(h, 'party_state');
}

async function parties(game) {
  const { H, call, arrange } = game;
  await together(game, ['Partya', 'Partyb', 'Partyc'], 8, ['Partyc']);
  await call('Partya', 'party_say', { p_body: 'Well fought.' });
  for (const h of ['Partyb', 'Partyc']) await call(h, 'get_my_state');
  // Against a pack, with three classes that do everything in ways of their own.
  await arrange(`update public.party_autos set ended_at = now(), end_reason = 'stopped' where ended_at is null; update public.characters set group_auto = null, auto_monster = null, action = null, action_ends_at = null where name like 'Group%'`);
  const [pack] = await monsters(game, `m.kind = 'normal' and cardinality(m.tricks) = 0 and m.pack is not null`, 40, 'party');
  for (const h of ['Groupone', 'Grouptwo', 'Groupthree']) await put(game, h, pack.zone);
  await call('Groupone', 'party_start_fight', { p_monster: pack.id });
  await together(game, ['Groupone', 'Grouptwo', 'Groupthree'], 30);
  await call('Partyc', 'party_leave');
  await call('Partya', 'party_kick', { p_char: H.Partyb.id });
  await call('Partya', 'party_state');
}

async function giants(game) {
  const { H, call } = game;
  const five = ['Giantone', 'Gianttwo', 'Giantthree', 'Giantfour', 'Giantfive'];
  await call('Giantone', 'party_start_fight', { p_monster: H.giant });
  await together(game, five, 40);
}

/** The world boss: blows with and without a skill, the last one, and what everybody who struck gets for it. */
async function worldBoss(game) {
  const { H, call, wait, ask, arrange } = game;
  const names = oneOfEach(H).slice(0, 8);
  for (let round = 0; round < 3; round++) {
    for (const h of names) {
      const [skill] = await ask('select skill_id id from public.character_skills where character_id = $1 and equipped order by skill_id offset $2 limit 1', [H[h].id, round]);
      await call(h, 'attack_boss', round && skill ? { p_skill: skill.id } : {});
    }
    wait(45);
  }
  await call(names[0], 'attack_boss');
  await call(names[0], 'attack_boss'); // refused: too soon
  await arrange('update public.world_boss set hp = 1 where id = 1');
  await call(names[1], 'attack_boss');
  for (const h of names) for (const fn of ['get_my_state', 'mail_state']) await call(h, fn);
}

// ---------------------------------------------------------------- heroes in every condition

const PLACES = { head: ['head'], shoulders: ['shoulders'], chest: ['chest'], hands: ['hands'], legs: ['legs'], feet: ['feet'], belt: ['belt'], backpack: ['backpack'], ring: ['ring1', 'ring2'], necklace: ['necklace'], artifact: ['artifact'], mount: ['mount'], weapon: ['hand1', 'hand2'] };

/** Heroes as chance makes them (always the same chance): any gear with any bonus, broken, cursed, enchanted; passives, training, meals, wounds, hunger, the deep. What is their sheet, what do others see, how do they fight? */
async function conditions(game) {
  const { H, call, arrange, ask, wait } = game, all = oneOfEach(H);
  let seed = 7;
  const chance = () => (seed = (seed * 48271) % 2147483647) / 2147483647, below = (n) => Math.floor(chance() * n), pick = (list) => list[below(list.length)], yes = (p) => chance() < p;
  const ids = async (sql) => (await ask(sql)).map((r) => r.id);
  const items = Map.groupBy(await ask('select id, slot, min_level from public.item_templates order by id'), (t) => t.slot);
  const perks = await ask('select id, class, max_rank, (grow is not null or rule_key is not null or sigil is not null or mastery is not null) special from public.perks order by id');
  const trainings = await ask('select id, master, max_rank from public.trainings order by id'), nodes = await ask('select id, max_rank from public.charter_nodes order by id');
  const roles = await ask('select id, class from public.class_roles order by id'), races = await ids('select id from public.races order by 1'), masteries = await ids('select id from public.masteries order by 1'), hides = await ids('select trait id from public.hides order by 1');
  const bonuses = await ids(`select distinct k id from public.inventory i, jsonb_object_keys(i.bonus) k order by 1`), grand = await ids('select id from public.grand_enchants order by 1'), words = await ids('select id from public.rune_words order by 1');
  const zones = await ids('select id from public.zones where not coalesce(city, false) order by id'), monster = await ask(`select id, zone_id from public.monsters where kind = 'normal' and cardinality(tricks) = 0 and level < 12 order by id`);

  for (const [i, h] of [...all, ...all].entries()) {
    const id = H[h].id, level = pick([1, 3, 9, 20, 35, 52, 71, 100]), sql = [];
    const role = pick(roles.filter((r) => r.class === H[h].class)), m = pick(monster);
    const wear = (slot, place) => {
      const near = items.get(slot).filter((t) => Math.abs(t.min_level - level) < 25), bonus = {};
      for (let k = below(4); k > 0; k--) bonus[pick(bonuses)] = pick([0.05, 0.1, 0.125]);
      if (yes(0.2)) bonus[`grand:${pick(grand)}`] = 1 + below(500);
      if (yes(0.2)) bonus[`word:${pick(words)}`] = 1 + below(4);
      if (yes(0.2)) bonus[`res_${pick(['fire', 'frost', 'poison', 'arcane', 'physical'])}`] = 0.05 * (1 + below(5));
      sql.push(`select public.roll_item('${id}', '${pick(near.length ? near : items.get(slot)).id}')`,
        `update public.inventory set equipped = true, equip_slot = '${place}', bonus = bonus || '${JSON.stringify(bonus)}', upgrade = ${below(6)}, durability = ${yes(0.1) ? 0 : 'durability'} where id = (select max(id) from public.inventory where character_id = '${id}')`);
      if (yes(0.15)) sql.push(`select public.curse_item((select max(id) from public.inventory where character_id = '${id}'))`);
    };
    sql.push(`update public.inventory set equipped = false, equip_slot = null where character_id = '${id}'`);
    for (const [slot, places] of Object.entries(PLACES)) for (const place of places) if (yes(0.75)) wear(place === 'hand2' && yes(0.6) ? 'shield' : slot, place);
    for (const t of ['character_perks', 'character_trainings', 'character_masteries', 'character_hides', 'character_charter_nodes']) sql.push(`delete from public.${t} where character_id = '${id}'`);
    const own = perks.filter((p) => p.class === H[h].class || yes(0.02)), special = own.filter((p) => p.special);
    const some = (list, n) => [...new Map(Array.from({ length: n }, () => pick(list)).map((x) => [x.id ?? x, x])).values()];
    for (const p of [...some(own, pick([2, 20, 90])), ...some(special, 12)]) sql.push(`insert into public.character_perks (character_id, perk_id, rank) values ('${id}', '${p.id}', ${1 + below(p.max_rank)}) on conflict do nothing`);
    for (const t of some(trainings.filter((x) => x.master === H[h].class), below(12))) sql.push(`insert into public.character_trainings (character_id, training_id, rank) values ('${id}', '${t.id}', ${1 + below(t.max_rank)}) on conflict do nothing`);
    for (const x of some(masteries, below(4))) sql.push(`insert into public.character_masteries (character_id, mastery_id) values ('${id}', '${x}') on conflict do nothing`);
    for (const x of some(hides, below(4))) sql.push(`insert into public.character_hides (character_id, trait, worn) values ('${id}', '${x}', ${yes(0.7)}) on conflict do nothing`);
    for (const x of some(nodes, below(6))) sql.push(`insert into public.character_charter_nodes (character_id, node_id, rank) values ('${id}', '${x.id}', ${1 + below(x.max_rank)}) on conflict do nothing`);
    sql.push(`insert into public.hero_deeds (character_id, d) values ('${id}', '${JSON.stringify(Object.fromEntries(['blows', 'night', 'combos', 'boss', 'wins', 'kills', 'crits', 'long', 'close', 'clean'].map((k) => [k, below(600)])))}') on conflict (character_id) do update set d = excluded.d`);
    const zone = yes(0.6) ? m.zone_id : pick(zones);
    sql.push(`update public.characters set level = ${level}, role = ${yes(0.8) && role ? `'${role.id}'` : 'null'}, race = '${pick(races)}', ${['str', 'agi', 'intellect', 'vit', 'dex', 'spirit', 'resolve'].map((k) => `${k} = ${5 + below(180)}`).join(', ')},
      hp = ${below(2500)}, hp_updated_at = now() - make_interval(secs => ${pick([0, 5, 90, 5000])}), mana = ${below(300)}, mana_updated_at = now() - make_interval(secs => ${below(400)}), hunger = ${pick([0, 30, 100])}, thirst = ${pick([0, 60, 100])}, food_at = now(),
      feast_until = ${yes(0.3) ? "now() + interval '1 hour'" : 'null'}, ward_until = ${yes(0.3) ? "now() + interval '2 minutes'" : 'null'}, location = '${zone}', city_spot = null, action = null, action_zone = null, action_ends_at = null, auto_monster = null where id = '${id}'`,
    `update public.battles set status = 'lost', ended_at = now() where character_id = '${id}' and status = 'active'`);
    await arrange(sql.join(';\n'));
    await arrange(`select jsonb_build_object('stats', (select to_jsonb(s) from public.char_stats('${id}') s), 'gear', public.gear_info('${id}'), 'bag', public.bag_capacity('${id}'), 'hp', public.current_hp('${id}'), 'mana', public.current_mana('${id}')) r`);
    for (const fn of ['get_my_state', 'nearby', 'get_skill_points']) await call(h, fn);
    await call(all[(i + 1) % all.length], 'hero_look', { p_name: h });
    wait(600); // some health comes back, hunger grows
    await call(h, 'get_my_state');
    await put(game, h, m.zone_id);
    await fight(game, h, await call(h, 'start_fight', { p_monster: m.id }), 5);
  }
}

// ---------------------------------------------------------------- hours that go by

async function autoBattle({ H, call, wait }) {
  const autos = heroes(H).filter((h) => h.startsWith('Auto'));
  for (const minutes of [2, 60, 360]) { // a look now and then, and for two of them a night away
    wait(minutes * 60);
    for (const h of minutes < 100 ? autos : autos.slice(0, 2)) {
      for (let i = 0; i < 6; i++) if (!(await call(h, 'sync'))?.catching_up) break;
      for (const fn of ['while_away', 'auto_sessions_mine', 'get_my_state']) await call(h, fn);
    }
  }
  for (const h of autos) {
    await call(h, 'stop_auto');
    for (const fn of ['get_my_state', 'chronicle', 'battles_recent']) await call(h, fn);
  }
}

async function groupAuto({ H, call, wait, arrange }) {
  const group = heroes(H).filter((h) => h.startsWith('Group'));
  const look = async () => { for (const h of group) for (const fn of ['sync', 'party_auto_state', 'party_state']) await call(h, fn); };
  for (const minutes of [1, 2, 5, 15]) { // somebody looks in, and the server's own minute goes on with it in between
    wait(minutes * 60);
    await arrange('call public.minute_run()');
    await look();
  }
  for (let i = 0; i < 2; i++) { // nobody is there
    wait(600);
    await arrange('call public.minute_run()');
  }
  await look();
  await call('Groupone', 'party_auto_stop');
  for (const h of group) for (const fn of ['sync', 'while_away', 'auto_sessions_mine', 'get_my_state']) await call(h, fn);
}

async function work(game) {
  const { H, call, wait, ask, arrange } = game;
  for (const minutes of [2, 30, 240]) {
    wait(minutes * 60);
    for (const h of ['Gatherer', 'Traveller', 'Crafter', 'Camper']) for (const fn of ['sync', 'get_my_state']) await call(h, fn);
  }
  await call('Gatherer', 'gather_stop');
  await call('Camper', 'camp_info');
  await call('Camper', 'camp_strike');
  // On the road: along it, and on foot over land.
  await call('Traveller', 'stop_route');
  const road = (await ask(`select case when a = z.region then b else a end id from public.region_roads r, public.zones z, public.characters c where c.id = $1 and z.id = c.location and r.kind = 'road' and z.region in (a, b) order by 1 limit 1`, [H.Traveller.id]))[0];
  if (road) await call('Traveller', 'journey', { p_region: road.id });
  wait(3600);
  for (const fn of ['sync', 'nearby', 'chronicle']) await call('Traveller', fn);
  const [next] = await ask('select case when p.a = c.location then p.b else p.a end id from public.zone_paths p, public.characters c where c.id = $1 and c.location in (p.a, p.b) order by p.seconds, 1 limit 1', [H.Climber.id]);
  await call('Climber', 'travel', { p_zone: next.id });
  wait(1200);
  for (const fn of ['sync', 'get_town', 'nearby']) await call('Climber', fn);
  // Made by hand: things to wear, medicine, a meal.
  for (const [h, prof] of [['Crafter', 'smithing'], ['Goathsworn', 'leatherworking'], ['Gpriest', 'alchemy'], ['Gmonk', 'tailoring'], ['Gdruid', 'woodworking']]) {
    for (const r of await ask('select id, station from public.recipes where prof = $1 and prof_level <= 10 order by md5(id) limit 2', [prof])) {
      await put(game, h, 'rimeholt', { general: 'workshop', alchemy: 'herbs' }[r.station] ?? `workshop_${r.station}`);
      await arrange(`insert into public.character_resources (character_id, resource_id, qty) select '${H[h].id}', e.key, 50 from public.recipes r, jsonb_each_text(r.inputs) e where r.id = '${r.id}' on conflict (character_id, resource_id) do update set qty = 50`);
      await call(h, 'craft', { p_recipe: r.id, p_times: 2 });
      wait(900);
      await call(h, 'sync');
    }
    await call(h, 'profession_sheet');
  }
  await put(game, 'Gbard', 'rimeholt', 'tavern');
  await call('Gbard', 'cook', { p_items: { ing_oats: 2, ing_onions: 1, ing_well_water: 1 }, p_method: 'boil', p_times: 2 });
  await call('Gbard', 'larder');
  const [dish] = await ask('select dish_id::int id from public.character_dishes where character_id = $1 order by 1 limit 1', [H.Gbard.id]);
  if (dish) await call('Gbard', 'eat_dish', { p_dish: dish.id });
  await call('Gbard', 'get_my_state');
}

async function night({ call, wait, now }) {
  wait((22.5 * 3600 - (now() % 86400) + 86400) % 86400);
  for (const minutes of [0, 3, 12, 45, 300]) {
    wait(minutes * 60);
    for (const h of ['Nightman', 'Gdeathless', 'Gmimic', 'Gtidecaller', 'Gaugur', 'Camper', 'Climber']) for (const fn of ['pulse', 'sync', 'get_my_state']) await call(h, fn);
  }
}

/** The work of the server's own minute at moments of three days, and what everybody finds afterwards. */
async function minutes({ H, call, wait, arrange }) {
  // Without Auto-Battle: it has scenarios of its own, and three days of it would take minutes.
  await arrange(`update public.auto_sessions set ended_at = now() where ended_at is null; update public.party_autos set status = 'ended', ended_at = now() where status = 'active';
    update public.characters set auto_monster = null, group_auto = null, action = null, action_ends_at = null where auto_monster is not null or group_auto is not null`);
  for (const hours of [0.02, 1, 9, 24, 38]) {
    wait(hours * 3600);
    await arrange('call public.minute_run()');
  }
  for (const h of heroes(H)) for (const fn of ['sync', 'get_my_state', 'while_away', 'mail_state', 'chronicle', 'siege_state', 'war_board']) await call(h, fn);
}

// ---------------------------------------------------------------- money and goods

async function shops(game) {
  const { H, call, ask, arrange } = game;
  for (const h of ['Gtwinsoul', 'Gmarshal', 'Captain']) {
    const id = H[h].id, at = (spot) => put(game, h, 'rimeholt', spot);
    const [{ cls, stock }] = await ask(`select class cls, (select item_id from public.shop_stock where npc = 'weaponsmith' order by price, 1 limit 1) stock from public.characters where id = $1`, [id]);
    await arrange(`update public.inventory set durability = durability / 2 where character_id = '${id}'`); // by many fights
    await at('weapons');
    await call(h, 'buy_item', { p_item: stock, p_count: 1 });
    await call(h, 'equip_item', { p_inventory_id: (await ask('select max(id)::int id from public.inventory where character_id = $1', [id]))[0].id });
    const bag = await ask('select id::int, equipped from public.inventory where character_id = $1 order by equipped desc, id', [id]);
    const worn = bag.filter((x) => x.equipped).map((x) => x.id), loose = bag.filter((x) => !x.equipped).map((x) => x.id);
    await call(h, 'unequip_item', { p_inventory_id: worn[0] });
    await at('smith');
    await call(h, 'upgrade_item', { p_inventory_id: worn[0] });
    await call(h, 'repair_items', { p_inventory_id: worn[1] });
    await call(h, 'repair_items');
    await call(h, 'dismantle_items', { p_ids: [loose[0]] });
    await call(h, 'dismantle_item', { p_inv: loose.at(-1) });
    await at('junk');
    await call(h, 'lock_item', { p_inventory_id: loose[1], p_locked: true });
    await call(h, 'sell_item', { p_inventory_id: loose[1] }); // refused: it is locked
    await call(h, 'lock_item', { p_inventory_id: loose[1], p_locked: false });
    await call(h, 'sell_item', { p_inventory_id: loose[1] });
    await call(h, 'sell_items', { p_ids: [loose[2]] });
    await call(h, 'sell_resource', { p_res: 'ore_1', p_qty: 7 });
    await call(h, 'junk_sell_bulk', { p_items: loose.slice(3, -1), p_res: { wood_1: 5 }, p_cons: { bandage: 1 } });
    await at('apothecary');
    await call(h, 'buy_consumable', { p_id: 'bandage', p_qty: 1 });
    await at('grocer');
    await call(h, 'buy_food', { p_res: 'ing_oats', p_qty: 4 });
    await at(cls);
    await call(h, 'trainer_reset_stats');
    await call(h, 'allocate_stat', { p_stat: 'vit', p_amount: 5 });
    await call(h, 'trainer_reset_tree');
    let last;
    for (let i = 0; i < 3; i++) { // a passive next to the start or to one that is there
      const [p] = await ask(`with mine as (select perk_id from public.character_perks where character_id = $1)
        select p.id from public.perks p, public.characters c where c.id = $1 and p.class = 'web' and p.kind not in ('start', 'gate') and p.req_level <= c.level and p.req_start is null and p.id not in (table mine)
          and exists (select 1 from public.perks o where (o.start_class = c.class or o.id in (table mine)) and (o.id = any(p.links) or p.id = any(o.links))) order by p.id limit 1`, [id]);
      await call(h, 'learn_perk', { p_perk: last = p.id });
    }
    await call(h, 'refund_perk', { p_perk: last });
    for (const s of await ask(`select s.id from public.skills s, public.characters c where c.id = $1 and s.class = c.class and s.min_level <= c.level
      and not exists (select 1 from public.character_skills k where k.character_id = c.id and k.skill_id = s.id) order by s.min_level, s.id limit 2`, [id])) await call(h, 'learn_skill', { p_skill: s.id });
    for (const fn of ['get_skill_points', 'get_my_state']) await call(h, fn);
  }
}

/** Everything a hero is paid for or pays for beside the shops: quests, tasks of the court, orders, runes, enchantments, a garden, companions. */
async function errands(game) {
  const { H, call, ask, arrange, wait } = game;
  const give = (h, list) => arrange(`insert into public.character_resources (character_id, resource_id, qty) select '${H[h].id}', e.key, e.value::int from jsonb_each_text('${JSON.stringify(list)}') e on conflict (character_id, resource_id) do update set qty = excluded.qty`);
  // Quests: taken, done, paid; and one that is given up again.
  for (const h of ['Gwarden', 'Gmonk', 'Partya']) {
    await put(game, h, 'rimeholt', 'board');
    const [a, b] = await ask(`select q.id from public.quests q, public.characters c where c.id = $1 and q.npc = 'board' and q.requires is null and c.level between q.min_level and coalesce(q.max_level, 999) order by q.min_level desc, q.id limit 2`, [H[h].id]);
    for (const q of [a, b]) await call(h, 'accept_quest', { p_id: q.id });
    await arrange(`update public.character_quests set progress = 9999, status = 'ready' where character_id = '${H[h].id}' and quest_id = '${a.id}'`);
    await call(h, 'claim_quest', { p_id: a.id });
    await call(h, 'claim_quest', { p_id: a.id }); // refused: it is paid
    await call(h, 'abandon_quest', { p_id: b.id });
  }
  // The court.
  for (const h of ['Gwarden', 'Gbard', 'Gdruid']) {
    const court = await call(h, 'court_state');
    await put(game, h, court.city, 'court');
    for (const t of court.tasks.slice(0, 3)) await call(h, 'court_take', { p_task: t.id });
    await arrange(`update public.character_court set progress = need, status = 'ready' where character_id = '${H[h].id}' and status = 'active' and task_id in ('${court.tasks[0].id}', '${court.tasks[2].id}')`);
    await call(h, 'court_claim', { p_task: court.tasks[0].id });
    await call(h, 'court_claim', { p_task: court.tasks[1].id }); // refused: not done
    await call(h, 'court_drop', { p_task: court.tasks[1].id });
    await call(h, 'court_claim', { p_task: court.tasks[2].id });
  }
  // Orders of a town, and the contract of a merchant.
  for (const [h, spot] of [['Crafter', 'workshop'], ['Gmonk', 'herbs']]) {
    await put(game, h, 'rimeholt', spot);
    for (const o of (await call(h, 'town_orders_state')).orders) {
      if (o.kind === 'item') await arrange(`select public.roll_item('${H[h].id}', '${o.what}') from generate_series(1, ${o.qty})`);
      else if (o.kind === 'resource') await give(h, { [o.what]: o.qty });
      else await arrange(`insert into public.character_consumables (character_id, consumable_id, qty) values ('${H[h].id}', '${o.what}', ${o.qty}) on conflict (character_id, consumable_id) do update set qty = excluded.qty`);
      await call(h, 'town_order_fill', { p_id: o.id });
    }
  }
  const [k] = await ask('select zone, res, qty from public.merchant_contracts where character_id = $1 and done_at is null', [H.Trader.id]);
  await put(game, 'Trader', k.zone, 'market');
  await call('Trader', 'contract_deliver'); // refused: not enough of it
  await give('Trader', { [k.res]: k.qty });
  await call('Trader', 'contract_deliver');
  // Runes and enchantments, a temper, a new pattern.
  await put(game, 'Gmonk', 'rimeholt', 'smith');
  await give('Gmonk', Object.fromEntries(Array.from({ length: 10 }, (_, i) => [[`essence_${i + 1}`, 200], [`cutgem_${i + 1}`, 20]]).flat()));
  await arrange(`insert into public.character_proficiencies (character_id, prof_id, xp) select '${H.Gmonk.id}', p, 1000000 from unnest(array['runecrafting', 'enchanting']) p on conflict (character_id, prof_id) do update set xp = excluded.xp;
    insert into public.character_runes (character_id, kind, rank) select '${H.Gmonk.id}', k, 1 from unnest(array['uruz', 'uruz', 'uruz', 'laguz']) k`);
  const runes = (await ask('select id::int from public.character_runes where character_id = $1 order by 1', [H.Gmonk.id])).map((r) => r.id);
  await call('Gmonk', 'rune_combine', { p_rune: runes[0] });
  const [socketed] = await ask(`select i.id::int from public.inventory i where character_id = $1 and public.rune_sockets(i.id) > 0 order by equipped desc, 1 limit 1`, [H.Gmonk.id]);
  await call('Gmonk', 'rune_socket', { p_rune: runes[3], p_inv: socketed.id });
  await call('Gmonk', 'rune_refine', { p_rune: runes[3] });
  await call('Gmonk', 'rune_unsocket', { p_rune: runes[3] });
  const worn = (await ask(`select i.id::int from public.inventory i join public.item_templates t on t.id = i.item_id where character_id = $1 and equipped and t.slot in ('chest', 'legs', 'weapon', 'ring') order by t.slot, 1`, [H.Gmonk.id])).map((r) => r.id);
  await call('Gmonk', 'enchant_random', { p_inv: worn[0] });
  await call('Gmonk', 'enchant_targeted', { p_inv: worn[1], p_stats: ['vit'] });
  await call('Gmonk', 'unequip_item', { p_inventory_id: worn[0] });
  await call('Gmonk', 'disenchant', { p_inv: worn[0] });
  // A garden, a night in one's own bed, a companion who learns.
  await put(game, 'Homeowner', 'rimeholt', 'homes');
  wait(1800);
  await call('Homeowner', 'home_plant', { p_plant: 'herb_1', p_beds: 2 });
  wait(86400);
  await call('Homeowner', 'home_harvest', { p_again: true });
  await call('Homeowner', 'home_sleep');
  for (const fn of ['homes_state', 'get_my_state']) await call('Homeowner', fn);
  await put(game, 'Gdruid', 'rimeholt', 'tavern');
  await arrange(`update public.character_companions set level = 12 where character_id = '${H.Gdruid.id}'`);
  for (const { id } of await ask('select id::int from public.character_companions where character_id = $1 order by 1', [H.Gdruid.id])) {
    await call('Gdruid', 'companion_train', { p_id: id });
    const [node] = await ask(`select n.id from public.companion_nodes n, public.character_companions c, public.companion_rarities r where c.id = $1 and r.id = c.rarity and n.branch = any(r.branches) and n.depth = 0 and n.cls is null order by 1 limit 1`, [id]);
    await call('Gdruid', 'companion_learn', { p_id: id, p_node: node.id });
    await call('Gdruid', 'companion_tree_reset', { p_id: id });
  }
}

async function betweenPlayers(game) {
  const { H, call, ask, wait } = game;
  // The auction.
  for (const h of ['Gmarshal', 'Gartificer', 'Granger', 'Gtwinsoul']) await put(game, h, 'rimeholt', 'auction');
  const lots = await ask(`select id::int from public.auction_listings where status = 'open' order by id`);
  await call('Gmarshal', 'auction_buy', { p_listing: lots[0].id });
  await call('Granger', 'auction_cancel', { p_listing: lots[4].id });
  const [stack] = await ask(`select id::int from public.resource_listings where status = 'open' order by id`);
  await call('Gmarshal', 'auction_buy_resource', { p_listing: stack.id, p_qty: 5 });
  // A trade from hand to hand.
  for (const h of ['Gbard', 'Gmarshal']) await put(game, h, 'rimeholt', 'gate');
  const trade = await call('Gbard', 'trade_open', { p_char: H.Gmarshal.id });
  const p_trade = trade?.id ?? (await ask('select max(id)::int id from public.trades'))[0].id;
  await call('Gmarshal', 'trade_answer', { p_trade, p_yes: true });
  await call('Gbard', 'trade_set', { p_trade, p_items: [], p_gold: 40 });
  await call('Gmarshal', 'trade_set_goods', { p_trade, p_goods: { ore_1: 5 } });
  for (const h of ['Gbard', 'Gmarshal']) {
    const s = await call(h, 'trade_state');
    await call(h, 'trade_accept', { p_trade, p_seen: s?.stamp ?? s?.trade?.stamp ?? null });
  }
  // The post.
  wait(1800);
  for (const h of ['Gwarden', 'Gbard']) {
    await put(game, h, 'rimeholt', 'gate');
    await call(h, 'mail_state');
    for (const { id } of await ask('select id::int from public.mail where to_id = $1 order by 1', [H[h].id])) {
      await call(h, 'mail_read', { p_id: id });
      await call(h, 'mail_collect', { p_id: id });
    }
  }
  // The bank, a house, the trading post, the work of a guild.
  await call('Banker', 'bank_take', { p_gold: 1500 });
  await call('Banker', 'bank_repay', { p_gold: 500 });
  await call('Banker', 'bank_fetch', { p_items: [], p_goods: { ore_1: 4 } });
  await call('Banker', 'bank_state');
  await call('Homeowner', 'home_take', { p_items: [], p_goods: { plank_1: 2 } });
  await call('Homeowner', 'homes_state');
  await put(game, 'Trader', 'mosshithe', 'trade');
  await call('Trader', 'trade_sell', { p_res: H.load, p_qty: 2 });
  await call('Trader', 'trade_ledger');
  await call('Gpriest', 'guild_donate', { p_amount: 77 });
  await call('Gpriest', 'guild_res_donate', { p_res: 'ore_1', p_qty: 9 });
  await call('Gwarden', 'guild_res_give_member', { p_res: 'ore_3', p_qty: 5, p_member: H.Gpriest.id });
  await put(game, 'Gpriest', H.cityZone);
  await call('Gpriest', 'city_build_give', { p_id: H.city, p_fac: 'junk', p_what: 'gold', p_qty: 500 });
  await call('Gwarden', 'my_guild');
  await call('Goathsworn', 'orders_state');
}

/** Two guilds: who belongs to them, what their land brings in, what they build, what they promise and do to each other. */
async function guilds(game) {
  const { H, call, arrange, ask, wait } = game, [gold, silver] = H.guilds;
  await call('Gwarden', 'guild_invite', { p_char: H.Granger.id });
  await call('Granger', 'guild_invite_answer', { p_guild: gold, p_accept: true });
  await call('Gwarden', 'guild_set_rank', { p_char: H.Granger.id, p_rank: 'officer' });
  await put(game, 'Gunwritten', 'crownwatch', 'guild');
  await call('Gunwritten', 'guild_request', { p_guild: silver });
  await call('Gnecromancer', 'guild_answer', { p_char: H.Gunwritten.id, p_accept: true });
  await call('Gmarshal', 'guild_set_rank', { p_char: H.Granger.id, p_rank: 'member' }); // refused: not the leader
  await call('Gwarden', 'guild_kick', { p_char: H.Gmarshal.id });
  await call('Gwarden', 'guild_settings', { p_motto: 'Gold holds.', p_open: true, p_color: '#d0a040' });
  await call('Gnecromancer', 'diplo_offer', { p_guild: gold, p_kind: 'pact', p_days: 3 });
  const [offer] = await ask('select max(id)::int id from public.diplo_offers');
  await call('Gwarden', 'diplo_answer', { p_offer: offer.id, p_accept: true });
  // Half a day later the siege is over and the land has brought something in.
  wait(12 * 3600);
  await arrange('call public.minute_run()');
  for (const { id, zone, track } of await ask(`select s.id::int, s.zone, (select k from jsonb_object_keys(t.tracks) k order by k limit 1) track from public.settlements s join public.settlement_types t on t.id = s.type where s.guild_id = $1 order by s.id`, [gold])) {
    await put(game, 'Gwarden', zone);
    await call('Gwarden', 'settlement_collect', { p_id: id });
    await call('Gwarden', 'settlement_improve', { p_id: id, p_track: track });
    await call('Gwarden', 'settlement_upgrade', { p_id: id });
    await call('Gwarden', 'settlement_garrison', { p_id: id, p_soldiers: 2 });
  }
  const [land] = await ask('select x + 0.35 x, y - 0.3 y from public.regions r where r.id = (select region from public.settlements where id = $1)', [H.city]);
  await call('Gwarden', 'settlement_build', { p_type: 'watchtower', p_name: 'Goldwatch', p_x: land.x, p_y: land.y });
  // The city: a building paid out of the storehouse, a visit when it stands, its laws.
  await put(game, 'Gwarden', H.cityZone);
  for (const { res, n } of await ask(`select e.key res, e.value::int n from public.city_builds b, jsonb_each_text(public.city_build_left(b)) e where b.settlement_id = $1 and b.facility = 'junk' order by 1`, [H.city])) await call('Gwarden', 'city_build_give', { p_id: H.city, p_fac: 'junk', p_what: res, p_qty: n, p_from: 'store' });
  wait(3 * 86400);
  await call('Gwarden', 'city_works', { p_id: H.city });
  await call('Gwarden', 'city_set_policy', { p_id: H.city, p_policy: { craft_tax: 0.05, auction_tax: 0.04 }, p_governor: H.Goathsworn.id });
  await put(game, 'Gwarden', 'crownwatch', 'guild');
  await call('Gwarden', 'guild_upgrade_buy', { p_upgrade: 'banner' });
  // The pact is over: a war is declared, and peace is made.
  await call('Gnecromancer', 'war_quote', { p_guild: gold });
  await call('Gnecromancer', 'war_declare', { p_guild: gold, p_claims: ['sedgemoor'], p_hours: 24 });
  const [war] = await ask('select max(id)::int id from public.guild_wars');
  if (war.id) {
    wait(30 * 3600);
    await arrange('call public.minute_run()');
    await call('Gwarden', 'war_peace', { p_war: war.id });
    await call('Gnecromancer', 'war_peace_answer', { p_war: war.id, p_accept: true });
  }
  await call('Gbard', 'guild_leave');
  for (const h of ['Gwarden', 'Gnecromancer', 'Granger']) for (const fn of ['my_guild', 'settlement_state', 'siege_state', 'war_state', 'war_board', 'diplo_state', 'kingdom_state', 'get_my_state']) await call(h, fn);
}

async function duels(game) {
  const { H, call, wait } = game, all = oneOfEach(H);
  for (let i = 0; i < all.length; i += 2) {
    const [a, b] = [all[i], all[i + 1]];
    for (const h of [a, b]) await put(game, h, 'rimeholt', 'gate');
    const id = await call(a, 'pvp_challenge', { p_target: H[b].id, p_stake: 100 });
    let s = await call(b, 'pvp_accept', { p_id: id });
    for (let n = 0; n < 16 && s?.status === 'active'; n++) {
      wait(3);
      const h = s.fighters[s.actor].name, mine = (await call(h, 'pvp_state', { p_id: id }))?.me;
      const ready = (mine?.skills ?? []).filter((k) => !k.cd && k.reach && k.mana_ok);
      s = await call(h, 'pvp_act', { p_id: id, p_action: n % 6 === 5 ? 'guard' : ready.length && n % 3 ? `skill:${ready[n % ready.length].id}` : 'attack' }) ?? await call(h, 'pvp_state', { p_id: id });
    }
    if (s?.status === 'active') for (const h of [a, b]) await call(h, 'pvp_act', { p_id: id, p_action: 'yield' }); // whoever's turn it is
    await call(a, 'pvp_state', { p_id: id });
  }
  await call(all[0], 'pvp_ladder');
}

async function siege(game) {
  const { H, call, wait } = game;
  for (const h of ['Gnecromancer', 'Gbard']) await put(game, h, H.cityZone);
  for (const h of ['Gwarden', 'Goathsworn']) await put(game, h, H.cityZone);
  await call('Gnecromancer', 'siege_strike');
  wait(60);
  await call('Gbard', 'siege_strike');
  for (const h of ['Gwarden', 'Gnecromancer']) for (const fn of ['siege_state', 'pvp_state', 'war_board']) await call(h, fn);
}

async function sea({ H, call, ask, wait }) {
  const [port] = await ask(`select w.id::int from public.sea_ports p join public.sea_waters w on p.region = any(w.shore) where p.city = 'mosshithe' order by w.id limit 1`);
  const [out] = await ask(`select n.id::int from public.sea_waters w, unnest(w.near) x(id) join public.sea_waters n on n.id = x.id where w.id = $1 and n.kind = 1 order by n.id limit 1`, [port.id]);
  await call('Captain', 'ship_sail', { p_ship: H.ship, p_route: [port.id, out.id] });
  for (let i = 0; i < 5; i++) {
    wait(1500);
    for (const h of ['Captain', 'Shipguest']) for (const fn of ['sync', 'ship_state', 'sea_ships']) await call(h, fn);
  }
  await call('Shipguest', 'get_my_state');
  await call('Captain', 'ship_halt', { p_ship: H.ship });
}

export const SCENARIOS = [
  { name: 'questions', what: 'every question of every screen, asked by all heroes', play: questions },
  { name: 'questions_about', what: 'questions with an argument: heroes, houses, lands, goods, what a craft would give', play: questionsAbout },
  { name: 'batches', what: 'several questions in one request, answered with what changed: put together it is the whole answer', play: batches },
  { name: 'fights', what: 'three fights of every class: with every skill, against a pack on instinct, against a boss', play: fights },
  { name: 'conditions', what: 'heroes as chance makes them: any gear, curses, passives, meals, wounds; their sheets and a few blows', play: conditions },
  { name: 'parties', what: 'three heroes against one monster and against a pack, one of them left to instinct', play: parties },
  { name: 'giants', what: 'five heroes against a giant', play: giants },
  { name: 'world_boss', what: 'eight heroes strike the world boss, with and without skills, until it falls', play: worldBoss },
  { name: 'auto_battle', what: 'Auto-Battle of five heroes: two minutes, an hour, and a night away for two of them', play: autoBattle },
  { name: 'group_auto', what: 'Group Auto-Battle: with somebody looking in, and twenty minutes without anybody', play: groupAuto },
  { name: 'work', what: 'gathering, crafting, cooking, a camp, a journey: started, left alone, finished', play: work },
  { name: 'shops', what: 'buying, selling, wearing, repairing, upgrading, taking apart, learning', play: shops },
  { name: 'errands', what: 'quests, tasks of the court, orders of towns and merchants, runes, enchantments, a garden, companions', play: errands },
  { name: 'between_players', what: 'auction, trade, letters, bank, houses, trading post, the work of a guild', play: betweenPlayers },
  { name: 'guilds', what: 'members, a siege that ends, land that brings something in, a building, a pact, a war and its peace', play: guilds },
  { name: 'duels', what: 'nine duels, every class against another', play: duels },
  { name: 'siege', what: 'blows at the gate of a besieged city', play: siege },
  { name: 'sea', what: 'a ship leaves the harbour with a guest on board', play: sea },
  { name: 'night', what: 'midnight: the gloom takes health, monsters come to those who stand in it', play: night },
  { name: 'minutes', what: 'what the server does every minute, at five moments of three days, and what everybody finds afterwards', play: minutes },
];
