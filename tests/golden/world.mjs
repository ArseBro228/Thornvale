// The world the comparison is played in: forty-eight heroes, each one in a situation of its own, two guilds at war, a siege, letters,
// lots at the auction. It is made at one fixed moment with fixed dice, by the calls a player makes wherever that is possible.

/** One hero of every class: [class, level, place, kind of place in a city]. */
const CLASSES = [
  ['arcanist', 12, 'crownwatch'], ['artificer', 18, 'rimeholt', 'smith'], ['augur', 25, 'mossy_hollow'], ['bard', 30, 'rimeholt', 'tavern'],
  ['deathless', 36, 'kp_hollow_wildlands'], ['druid', 42, 'v_kl_heathley'], ['hourkeeper', 48, 'mosshithe', 'market'], ['marshal', 54, 'rimeholt', 'gate'],
  ['mimic', 60, 'kp_heathley'], ['monk', 65, 'mosshithe', 'harbour'], ['necromancer', 70, 'rimeholt', 'trainer'], ['oathsworn', 22, 'rimeholt', 'smith'],
  ['priest', 28, 'crownwatch', 'apothecary'], ['ranger', 34, 'mosshithe', 'harbour'], ['tidecaller', 40, 'kp_heathley'], ['twinsoul', 46, 'rimeholt', 'auction'],
  ['unwritten', 52, 'mosshithe', 'embassy'], ['warden', 58, 'rimeholt', 'market'],
];
/** The heroes who stand for a situation: [name, class, level]. Without a class: as the story leaves them. */
const SITUATIONS = [
  ['Newcomer', null, 1], ['Islander', null, 5], ['Climber', null, 11],
  ['Shipguest', 'monk', 20], ['Captain', 'ranger', 32], ['Homeowner', 'artificer', 33], ['Banker', 'bard', 27], ['Trader', 'hourkeeper', 31],
  ['Autowarden', 'warden', 24], ['Autoarcanist', 'arcanist', 38], ['Autotide', 'tidecaller', 52], ['Autoghost', 'deathless', 66], ['Autoyoung', 'ranger', 9],
  ['Gatherer', 'druid', 21], ['Traveller', 'ranger', 19], ['Crafter', 'oathsworn', 35], ['Nightman', 'monk', 26], ['Camper', 'druid', 29],
  ['Partya', 'warden', 14], ['Partyb', 'priest', 14], ['Partyc', 'arcanist', 14],
  ['Giantone', 'warden', 70], ['Gianttwo', 'priest', 70], ['Giantthree', 'tidecaller', 70], ['Giantfour', 'deathless', 70], ['Giantfive', 'oathsworn', 70],
  ['Groupone', 'marshal', 40], ['Grouptwo', 'augur', 41], ['Groupthree', 'unwritten', 42],
];
const RACES = ['human', 'sylvan', 'stonekin', 'hrim', 'pell', 'thornblood'];
const SIDES = ['duskmere', 'kaldmark', 'sunreach', 'sylvarran', 'valdremar', 'varnholt'];
const LAND = 'sedgemoor'; // where the siege is
const MINUTES = 15;

/** Makes the world in the database of `side`, a second for every step, in the minutes before the moment T0. Answers { H: the heroes by name and what else a scenario has to know, refused: [what did not work] }. */
export async function build(side, T0) {
  const H = {}, refused = [];
  let n = 0;
  const tick = () => {
    if (++n >= MINUTES * 60) throw new Error(`The world takes more than ${MINUTES * 60} steps: MINUTES in world.mjs has to be more`);
    side.clock(T0 - MINUTES * 60 + n, `world/${n}`);
  };
  const own = (q, args) => { tick(); return side.sql(q, args); };
  const one = async (q, args) => (await own(q, args))[0];
  const call = async (h, fn, args) => {
    tick();
    const a = await side.call(H[h].uid, fn, args);
    if (a.e) refused.push(`${h} ${fn}: ${a.e[0]}`);
    return a.r;
  };
  const make = async (name) => {
    const { id: uid } = await one(`insert into auth.users (id, aud, role, is_anonymous) values (gen_random_uuid(), 'authenticated', 'authenticated', true) returning id`);
    H[name] = { name, uid };
    H[name].id = await call(name, 'create_character', { p_name: name, p_class: null });
  };
  /** Runs `f` as this account, or as nobody, on the whole connection (for functions of the test lab that players cannot call). */
  const as = async (uid, f) => {
    const set = (sub) => side.sql(`select set_config('request.jwt.claim.sub', $1, false), set_config('request.jwt.claims', $2, false)`, [sub, sub && JSON.stringify({ sub, role: 'authenticated' })]);
    await set(uid);
    try { return await f(); } finally { await set(''); }
  };
  let nth = 0;
  /** A grown hero with stats, gear and skills that fit. */
  const dress = (h, set) => as(H.Boss.uid, () => own(`select public.lab_setup_one($1, $2, $3, $4, null)`, [H[h].id, H[h].uid,
    JSON.stringify({ stats: 'auto', gear: 'auto', skills: 'auto', role: 'auto', spec: 'auto', heal: true, race: RACES[nth % 6], side: SIDES[nth % 6], profs: Math.min(100, set.level), ...set }), ++nth]));
  /** Arriving in a city puts a hero at its gate (a trigger), so the place in the city is a second step. */
  const stand = async (h, zone, spot = null) => {
    await own(`update public.characters set location = $2, city_spot = null, action = null, action_zone = null, action_ends_at = null,
      discovered = array(select distinct x from unnest(discovered || $2::text) x order by x) where id = $1`, [H[h].id, zone]);
    if (!spot) return;
    const there = await own(`update public.characters set city_spot = (select id from public.city_spots where city = $2 and (kind = $3 or id = $2 || '_' || $3) order by id = $2 || '_' || $3 desc, id limit 1)
      where id = $1 returning city_spot`, [H[h].id, zone, spot]);
    if (!there[0].city_spot) refused.push(`${h}: ${zone} has no ${spot}`);
  };
  const goods = (h, list) => own(`insert into public.character_resources (character_id, resource_id, qty) select $1, e.key, e.value::int from jsonb_each_text($2::jsonb) e
    on conflict (character_id, resource_id) do update set qty = excluded.qty`, [H[h].id, JSON.stringify(list)]);
  const purse = (h, gold) => own('update public.characters set gold = $2 where id = $1', [H[h].id, gold]);
  const loose = async (h) => (await own(`select i.id::int from public.inventory i where i.character_id = $1 and not i.equipped order by i.id`, [H[h].id])).map((r) => r.id);
  /** The nearest usual monster of a place, and enough wins against it for Auto-Battle. */
  const known = async (h, zone) => {
    const { id } = await one(`select m.id from public.monsters m, public.zones z, public.characters c where z.id = $1 and c.id = $2 and m.zone_id in (z.id, z.roam) and m.kind = 'normal'
      and m.phase2 is null and cardinality(m.tricks) = 0 order by abs(m.level - c.level), m.id limit 1`, [zone, H[h].id]);
    await own(`insert into public.monster_records (character_id, monster_id, kills) values ($1, $2, 200) on conflict (character_id, monster_id) do update set kills = excluded.kills`, [H[h].id, id]);
    return id;
  };

  // The weather comes from the server's own key, and the numbers of new rows from its sequences: both begin the same everywhere. Every sequence has a range of
  // its own high up, so that a number says by itself that it is the number of a row (compare.mjs).
  await own(`update public.rng_keys set key = decode(repeat('5a', 32), 'hex') where id = 1`);
  await own(`select setval(format('public.%I', c.relname)::regclass, 1000000000 + 4000000 * (row_number() over (order by c.relname))::int) from pg_class c where c.relkind = 'S' and c.relnamespace = 'public'::regnamespace`);

  await make('Boss');
  await own(`insert into public.admins (user_id, added_by) values ($1, 'golden')`, [H.Boss.uid]);
  await own('update public.lab_switch set enabled = true, max_bots = 200');

  // ---- the heroes
  for (const [i, [cls, level, zone, spot]] of CLASSES.entries()) {
    const h = `G${cls}`;
    await make(h);
    const side_ = ['oathsworn', 'priest', 'warden', 'marshal'].includes(cls) ? 'kaldmark' : ['necromancer', 'bard'].includes(cls) ? 'valdremar' : SIDES[i % 6];
    await dress(h, { class: cls, level, side: side_, gold: 20000 + 7000 * i });
    await stand(h, zone, spot);
    H[h].class = cls;
  }
  for (const [name, cls, level] of SITUATIONS) {
    await make(name);
    if (cls) await dress(name, { class: cls, level, gold: 100000, ...(/^(Party|Giant|Group)/.test(name) ? { side: 'sunreach' } : {}) });
    else if (level > 1) await as(H.Boss.uid, () => own(`select public.lab_setup_one($1, $2, $3, 1, null)`, [H[name].id, H[name].uid, JSON.stringify({ level })]));
  }
  // Everybody has something in the bags: a few pieces to sell, materials, food, what the belt takes.
  const pieces = (await own(`select id from public.item_templates where base_id is null and slot in ('chest', 'weapon', 'ring', 'legs') and min_level between 1 and 20 order by min_level, id limit 40`)).map((r) => r.id);
  let k = 0;
  for (const h of Object.keys(H).filter((x) => !['Boss', 'Newcomer'].includes(x))) {
    for (let j = 0; j < 4; j++) await own('select public.roll_item($1, $2)', [H[h].id, pieces[(k++ * 7) % pieces.length]]);
    await goods(h, { ore_1: 40, ore_2: 25, wood_1: 60, wood_2: 30, herb_1: 40, herb_2: 20, ingot_1: 30, ingot_2: 12, plank_1: 30, plank_2: 12, leather_1: 20, cloth_1: 20, cutgem_1: 6, ing_oats: 10, ing_onions: 10, ing_well_water: 20 });
    await own(`insert into public.character_consumables (character_id, consumable_id, qty) select $1, x.id, 5 from (select id from public.consumables order by id limit 6) x on conflict do nothing`, [H[h].id]);
  }

  // ---- two guilds: one with a city, a farm and a siege at its walls
  const guild = async (name, tag, side_, gold, glory) => (await one(`insert into public.guilds (name, tag, side, treasury, glory, color) values ($1, $2, $3, $4, $5, '#caa53d') returning id`, [name, tag, side_, gold, glory])).id;
  const g1 = await guild('Golden Hall', 'GOLD', 'kaldmark', 1000000, 300), g2 = await guild('Silver Hall', 'SILV', 'valdremar', 800000, 120);
  H.guilds = [g1, g2];
  for (const [h, g, rank] of [['Gwarden', g1, 'leader'], ['Goathsworn', g1, 'officer'], ['Gpriest', g1, 'member'], ['Gmarshal', g1, 'member'], ['Gnecromancer', g2, 'leader'], ['Gbard', g2, 'member']]) {
    await own(`insert into public.guild_members (guild_id, character_id, rank, joined_at) values ($1, $2, $3, now() - interval '20 days')`, [g, H[h].id, rank]);
  }
  await own(`update public.regions set owner_kind = 'guild', owner_ref = $2, owner_name = 'Golden Hall', owner_since = now() - interval '9 days' where id = $1`, [LAND, g1]);
  const build_ = async (type, name, dx, dy) => Number((await one(`insert into public.settlements (region, guild_id, type, name, x, y) select $1, $2, $3, $4, r.x + $5, r.y + $6 from public.regions r where r.id = $1 returning id`, [LAND, g1, type, name, dx, dy])).id);
  H.city = await build_('city', 'Goldwick', 0.3, 0);
  await build_('farm', 'Goldfield', -0.3, 0.2);
  H.cityZone = (await one('select zone from public.settlements where id = $1', [H.city])).zone;
  for (const [res, qty] of Object.entries({ ingot_5: 200, plank_5: 200, plank_1: 300, plank_2: 300, ingot_1: 300, ingot_2: 300, leather_1: 300, cloth_1: 300, ore_3: 500, wood_3: 500 })) await own('select public.guild_res_add($1, $2, $3)', [g1, res, qty]);
  for (const h of ['Gwarden', 'Gpriest']) await stand(h, H.cityZone);
  await call('Gwarden', 'city_build_start', { p_id: H.city, p_fac: 'junk' });
  await call('Gpriest', 'city_build_give', { p_id: H.city, p_fac: 'junk', p_what: 'gold', p_qty: 100 });
  await stand('Gwarden', 'crownwatch', 'guild');
  for (const u of ['banner', 'quartermaster']) await call('Gwarden', 'guild_upgrade_buy', { p_upgrade: u });
  await stand('Gwarden', H.cityZone);
  await call('Goathsworn', 'guild_say', { p_body: 'The walls hold.' });
  await call('Goathsworn', 'guild_donate', { p_amount: 500 });
  await own(`insert into public.sieges (region, attacker, attacker_name, attacker_tag, attacker_color, defender_kind, defender_ref, defender_name, declared_by, declared_at, starts_at, ends_at, garrison_max, garrison_hp, breached_at)
    values ($1, $2, 'Silver Hall', 'SILV', '#99aabb', 'guild', $3, 'Golden Hall', $4, now() - interval '9 hours', now() - interval '30 minutes', now() + interval '3 hours', 100000, 60000, null)`, [LAND, g2, String(g1), H.Gnecromancer.id]);

  // ---- the auction house, letters, friends, a word in the chat
  for (const h of ['Gartificer', 'Gtwinsoul', 'Granger', 'Ghourkeeper']) await stand(h, 'rimeholt', 'auction');
  for (const [h, price] of [['Gartificer', 900], ['Gtwinsoul', 1500], ['Granger', 700]]) {
    for (const id of (await loose(h)).slice(0, 2)) await call(h, 'auction_list', { p_inventory_id: id, p_price: price, p_scope: 'global' });
  }
  await call('Ghourkeeper', 'auction_list_resource', { p_res: 'ore_1', p_qty: 20, p_unit_price: 9, p_scope: 'global' });
  await call('Gartificer', 'auction_list_resource', { p_res: 'plank_1', p_qty: 10, p_unit_price: 14, p_scope: 'global' });
  await stand('Gbard', 'rimeholt', 'gate');
  for (const [from, to, gold] of [['Gbard', 'Gwarden', 250], ['Gartificer', 'Gbard', 0], ['Gbard', 'Traveller', 10]]) {
    await call(from, 'mail_send', { p_to: to, p_subject: 'A letter', p_body: `From ${from} to ${to}.`, p_post: 'rimeholt', p_items: (await loose(from)).slice(0, 1), p_res: { ore_1: 3 }, p_gold: gold });
  }
  await call('Gbard', 'friend_add', { p_name: 'Gwarden' });
  await call('Gwarden', 'friend_answer', { p_from: H.Gbard.id, p_accept: true });
  await call('Granger', 'friend_add', { p_name: 'Gwarden' });
  await call('Gmarshal', 'order_post', { p_prof: 'mining', p_what: 'ore_5', p_qty: 10, p_gold: 1000 });
  await call('Gmarshal', 'send_chat', { p_body: 'Anybody at the walls?' });
  await call('Gmonk', 'place_say', { p_body: 'A quiet harbour.' });

  // ---- situations
  await stand('Banker', 'rimeholt', 'bank');
  await call('Banker', 'bank_put', { p_gold: 20000 });
  await call('Banker', 'bank_lock', { p_gold: 5000, p_days: 7 });
  await call('Banker', 'bank_borrow', { p_gold: 3000, p_days: 7 });
  await call('Banker', 'bank_vault_buy', { p_grade: 1 });
  await call('Banker', 'bank_store', { p_items: (await loose('Banker')).slice(0, 1), p_goods: { ore_1: 10 } });

  await stand('Homeowner', 'rimeholt', 'homes');
  await purse('Homeowner', 900000);
  await call('Homeowner', 'home_buy');
  await call('Homeowner', 'home_store', { p_items: (await loose('Homeowner')).slice(0, 1), p_goods: { plank_1: 5 } });
  await goods('Homeowner', { plank_1: 300, plank_2: 300, ingot_1: 300, ingot_2: 300, cloth_1: 300, cloth_2: 300, leather_1: 300, leather_2: 300 });
  await call('Homeowner', 'home_room_build', { p_kind: 'garden' });
  await call('Homeowner', 'home_door', { p_door: 'all' });

  for (const h of ['Captain', 'Shipguest']) await stand(h, 'mosshithe', 'harbour');
  await purse('Captain', 500000);
  const parts = JSON.stringify({ plank: 'plank_1', ingot: 'ingot_1', leather: 'leather_1', cutgem: 'cutgem_1', herb: 'herb_1' });
  H.ship = Number((await one(`insert into public.ships (owner_id, name, hull, build, parts, state, city, hp, sailors, rations)
    select $1, 'The Golden Gull', 'cutter', 'even', $2::jsonb, 'docked', 'mosshithe', (s ->> 'hp')::numeric, (s ->> 'sailors')::int, 100 from public.ship_spec('cutter', 'even', $2::jsonb) s returning id`, [H.Captain.id, parts])).id);
  await call('Captain', 'ship_board', { p_ship: H.ship });
  await call('Captain', 'ship_open', { p_ship: H.ship, p_open: 'all' });
  await call('Shipguest', 'ship_board', { p_ship: H.ship });

  await stand('Trader', 'rimeholt', 'trade');
  H.load = (await one(`select res from public.trade_goods('rimeholt') where rel = 'makes' order by res limit 1`)).res;
  await call('Trader', 'trade_buy', { p_res: H.load, p_qty: 5 });
  await stand('Trader', 'mosshithe', 'embassy');
  await call('Trader', 'embassy_register');
  const [offer] = (await call('Trader', 'embassy_state'))?.offers ?? [];
  if (offer) await call('Trader', 'contract_take', { p_offer: offer.offer });

  // Auto-Battle: an ordinary one, a caster, two classes with ways of their own, a beginner. Each somewhere near its level.
  for (const [h, zone] of [['Autowarden', 'mossy_hollow'], ['Autoarcanist', 'kp_hollow_wildlands'], ['Autotide', 'kp_heathley'], ['Autoghost', 'kp_heathley'], ['Autoyoung', 'mossy_hollow']]) {
    await stand(h, zone);
    await call(h, 'start_auto', { p_monster: await known(h, zone) });
  }
  await stand('Gatherer', 'g_mine_ashcross_land');
  await call('Gatherer', 'gather', { p_times: 0 });
  await stand('Traveller', 'rimeholt', 'gate');
  const road = await one(`select case when a = z.region then b else a end id from public.region_roads r, public.zones z where z.id = 'rimeholt' and r.kind = 'road' and z.region in (a, b) order by 1 limit 1`);
  await call('Traveller', 'plan_route', { p_regions: [road.id] });
  await stand('Crafter', 'rimeholt', 'workshop');
  await call('Crafter', 'craft_start', { p_recipe: 'r_camp_cauldron_1', p_times: 3, p_aim: null });
  await stand('Nightman', 'kp_hollow_wildlands');
  await own('update public.characters set hp = 300, hp_updated_at = now() where id = $1', [H.Nightman.id]);
  await stand('Camper', 'mossy_hollow');
  await goods('Camper', { wood_1: 80, plank_1: 40, leather_1: 40, hide_1: 40, cloth_1: 40 });
  await call('Camper', 'camp_make');
  await stand('Climber', 'mossy_hollow');
  await stand('Islander', 'old_mill_road');
  await stand('Newcomer', 'gull_wreck');
  await stand('Gaugur', 'mossy_hollow');
  await call('Gaugur', 'start_fight', { p_monster: 'thornrat' });

  // Three parties: a fight that has begun, five heroes before a giant, a Group Auto-Battle.
  const giant = await one(`select id, zone_id from public.monsters where kind = 'normal' and cardinality(tricks) = 2 order by level, id limit 1`);
  H.giant = giant.id;
  const party = async (zone, lead, ...rest) => {
    for (const h of [lead, ...rest]) await stand(h, zone);
    for (const h of rest) {
      await call(lead, 'party_invite', { p_name: h });
      const p = await call(h, 'party_state');
      await call(h, 'party_accept', { p_party: p?.invites?.[0]?.party_id ?? 0 });
    }
  };
  await party('mossy_hollow', 'Partya', 'Partyb', 'Partyc');
  await call('Partya', 'party_start_fight', { p_monster: 'bramble_wolf' });
  await party(giant.zone_id, 'Giantone', 'Gianttwo', 'Giantthree', 'Giantfour', 'Giantfive');
  await party('kp_heathley', 'Groupone', 'Grouptwo', 'Groupthree');
  for (const h of ['Groupone', 'Grouptwo', 'Groupthree']) await call(h, 'nearby'); // somebody has to be there for it to go on
  await call('Groupone', 'party_auto_start', { p_monster: await known('Groupone', 'kp_heathley'), p_opts: { keep_going: true } });

  await stand('Gdruid', 'rimeholt', 'tavern');
  await purse('Gdruid', 900000);
  await call('Gdruid', 'tavern_state');
  for (const slot of [1, 2]) await call('Gdruid', 'tavern_hire_recruit', { p_slot: slot });
  await stand('Gdruid', 'v_kl_heathley');
  for (const h of Object.keys(H).filter((x) => H[x]?.uid && x !== 'Boss')) for (const fn of ['sync', 'nearby']) await call(h, fn); // everybody was here a moment ago
  return { H, refused, steps: n };
}
