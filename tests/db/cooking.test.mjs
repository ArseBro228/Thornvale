// v0.21.8: Cooking: the pot formula, kitchens and campfires, the Larder and meal bonuses.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql, plainCooking, clime } from './helpers.mjs';

useDb();

const STEW = { ing_barley: 2, ing_turnips: 1, ing_well_water: 1, ing_rock_salt: 1 };
const give = (p, items, n = 1) => Promise.all(Object.entries(items).map(([k, q]) => sql('select public.res_add($1::uuid, $2::text, $3::int)', [p.heroId, k, q * n])));

test('the same pot is always the same dish, whatever the order', async () => {
  const [a] = await sql(`select (public.pot_dish($1, 'stew')).*`, [STEW]);
  const [b] = await sql(`select (public.pot_dish($1, 'stew')).*`, [{ ing_rock_salt: 1, ing_well_water: 1, ing_turnips: 1, ing_barley: 2 }]);
  assert.equal(a.sig, b.sig);
  assert.equal(a.name, 'Hearty Barley Stew');
  assert.equal(a.main, 'hearty');
  assert.ok(Number(a.strength) > 0 && a.minutes >= 30 && a.minutes <= 90);
  const [hi] = await sql(`select (public.pot_dish($1, 'bake')).*`, [{ ing_thorn_wheat: 3, ing_briarbeast_heart: 2, ing_cheese_wheel: 1 }]);
  assert.ok(Number(hi.strength) > 5 * Number(a.strength), 'tier 10 pots are much stronger');
});

test('a pot needs 2-6 ingredients and what its method asks for', async () => {
  const p = await Player.create('Cookie');
  for (const [items, method] of [[{ ing_barley: 2 }, 'stew'], [{ ing_barley: 1, ing_turnips: 1 }, 'brew'], [{ ing_turnips: 1, ing_onions: 1 }, 'bake'],
    [{ ing_turnips: 1, ing_onions: 1 }, 'stew'], [{ ing_turnips: 1, ing_onions: 1 }, 'grill']]) {
    await assert.rejects(p.call('cook_preview', { p_items: items, p_method: method }), GameError);
  }
});

test('cooking in a kitchen makes portions, discovers the dish, and eating it gives its bonus', async () => {
  const p = await Player.create('Chef');
  await sql(`update public.characters set location = 'hearthmoor', city_spot = 'hearthmoor_kitchen' where id = $1`, [p.heroId]);
  await give(p, STEW, 3);
  await plainCooking();
  const r = await p.cook({ p_items: STEW, p_method: 'stew', p_times: 3 });
  assert.equal(r.new, true);
  assert.ok(r.made + r.burnt * 0 > 0, JSON.stringify(r));
  const [{ left }] = await sql(`select coalesce(sum(qty), 0)::int left from public.character_resources where character_id = $1 and resource_id like 'ing\\_%'`, [p.heroId]);
  assert.equal(left, 0);
  const l = await p.call('larder');
  const dish = l.dishes.find((d) => d.id === r.dish_id);
  assert.equal(dish.discovered_name, 'Chef');
  assert.ok(dish.first);
  const [{ hp0 }] = await sql('select max_hp hp0 from public.char_stats($1)', [p.heroId]);
  await p.call('eat_dish', { p_dish: r.dish_id });
  const [{ hp1 }] = await sql('select max_hp hp1 from public.char_stats($1)', [p.heroId]);
  assert.ok(hp1 > hp0, `${hp0} -> ${hp1}`);
  const l2 = await p.call('larder');
  assert.equal(l2.active.length, 1);
  const [{ xp }] = await sql(`select xp from public.character_proficiencies where character_id = $1 and prof_id = 'cooking'`, [p.heroId]);
  assert.ok(xp > 0);
  // a second cook of the same pot is no discovery
  const q = await Player.create('Copycat');
  await sql(`update public.characters set location = 'hearthmoor', city_spot = 'hearthmoor_kitchen' where id = $1`, [q.heroId]);
  await give(q, STEW);
  const r2 = await q.cook({ p_items: STEW, p_method: 'stew' });
  assert.equal(r2.dish_id, r.dish_id);
  assert.equal(r2.new, false);
});

// v0.31.9: cooking takes time, dishes have a quality, drinks help work and travel.
test('cooking is a timed job: ingredients are checked at the start and taken when the pots are done', async () => {
  const p = await Player.create('Slowpot');
  await give(p, STEW, 2);
  const s = await p.call('cook', { p_items: STEW, p_method: 'stew', p_times: 2 });
  assert.equal(s.started, true);
  assert.equal(s.n, 2);
  assert.ok(s.secs >= 8, `${s.secs}`);
  const h = await p.hero();
  assert.equal(h.action, 'craft');
  assert.ok(h.craft_job.cook);
  // busy: a second pot waits
  await assert.rejects(p.call('cook', { p_items: STEW, p_method: 'stew' }), GameError);
  // not done yet: nothing taken
  const [{ n0 }] = await sql(`select coalesce(sum(qty), 0)::int n0 from public.character_resources where character_id = $1 and resource_id like 'ing\\_%'`, [p.heroId]);
  assert.equal(n0, 10);
  // stopped after one pot: one pot is cooked
  await sql(`update public.characters set action_started_at = now() - make_interval(secs => $2 * 1.5) where id = $1`, [p.heroId, Number(s.secs)]);
  await p.call('craft_stop');
  const h2 = await p.hero();
  assert.equal(h2.action, null);
  assert.equal(h2.craft_last.n, 1);
  const [{ n1 }] = await sql(`select coalesce(sum(qty), 0)::int n1 from public.character_resources where character_id = $1 and resource_id like 'ing\\_%'`, [p.heroId]);
  assert.equal(n1, 5);
  // too little for the pots asked
  await assert.rejects(p.call('cook', { p_items: STEW, p_method: 'stew', p_times: 2 }), GameError);
});

test('skill and a Kitchen make better dishes; each quality is its own dish line, stronger and longer', async () => {
  const novice = await Player.create('Novice');
  await sql(`update public.characters set location = 'mossy_hollow', city_spot = null where id = $1`, [novice.heroId]);
  const pv0 = await novice.call('cook_preview', { p_items: STEW, p_method: 'stew' });
  assert.equal(pv0.kitchen, false);
  assert.equal(pv0.quality.length, 4);
  assert.ok(Math.abs(pv0.quality.reduce((a, b) => a + Number(b), 0) - 1) < 0.01);
  assert.equal(Number(pv0.quality[3]), 0, 'no Masterwork for a novice at a campfire');
  const master = await Player.create('Masterchef');
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, 'cooking', public.prof_xp_for(90))
             on conflict (character_id, prof_id) do update set xp = excluded.xp`, [master.heroId]);
  await sql(`update public.characters set location = 'hearthmoor', city_spot = 'hearthmoor_kitchen' where id = $1`, [master.heroId]);
  const pv1 = await master.call('cook_preview', { p_items: STEW, p_method: 'stew' });
  assert.equal(pv1.kitchen, true);
  assert.ok(Number(pv1.quality[2]) + Number(pv1.quality[3]) > 0.5, JSON.stringify(pv1.quality));
  assert.ok(Number(pv1.burn) <= Number(pv0.burn));
  await give(master, STEW, 10);
  const r = await master.cook({ p_items: STEW, p_method: 'stew', p_times: 10 });
  assert.ok(r.made > 0);
  assert.ok(r.quality.fine + r.quality.masterwork > 0, JSON.stringify(r));
  const rows = await sql(`select d.id, d.quality, d.strength, d.minutes, d.base_id, b.strength bs, b.minutes bm from public.character_dishes cd
                            join public.dishes d on d.id = cd.dish_id left join public.dishes b on b.id = d.base_id
                           where cd.character_id = $1 and d.quality > 0`, [master.heroId]);
  assert.ok(rows.length > 0);
  for (const x of rows) {
    assert.equal(Number(x.base_id), Number(r.dish_id));
    assert.ok(Number(x.strength) > Number(x.bs) && x.minutes >= x.bm);
  }
  // the world list counts the dish once
  const l = await master.call('larder');
  assert.equal(l.world.filter((w) => Number(w.id) === Number(r.dish_id)).length, 1);
  assert.ok(l.world.every((w) => !rows.some((x) => Number(x.id) === Number(w.id))));
});

test('drinks help work and travel instead of fights', async () => {
  const p = await Player.create('Brewer');
  await plainCooking();
  const BREW = { ing_well_water: 2, ing_barley: 2 };
  await give(p, BREW);
  const r = await p.cook({ p_items: BREW, p_method: 'brew' });
  const [d] = await sql(`select public.dish_bonus(d) b, d.main from public.dishes d where id = $1`, [r.dish_id]);
  const keys = Object.keys(d.b);
  assert.ok(keys.every((k) => ['gloom_res', 'craft_speed', 'ambush_res', 'gather_pct', 'road_pct', 'prof_xp', 'field_regen', 'gather_extra'].includes(k)), keys.join());
  // every virtue's drink effect lands somewhere
  for (const [v, k] of [['hearty', 'gloom_res'], ['fiery', 'craft_speed'], ['stony', 'ambush_res'], ['keen', 'gather_pct'], ['swift', 'road_pct'],
                        ['bright', 'prof_xp'], ['vigor', 'field_regen'], ['lucky', 'gather_extra']]) {
    const [{ e }] = await sql('select public.food_effect($1, true) e', [v]);
    assert.equal(e, k);
  }
  // a swift drink makes roads shorter, a bright one gives more profession XP, a stony one fewer ambushes
  const [{ id: dish }] = await sql(`insert into public.dishes (sig, name, name_parts, method, drink, tier, strength, main, side, harmony, minutes, ingredients)
     values ('test|drink', 'Test Drink', '{}', 'brew', true, 5, 10, 'swift', 'bright', 0.5, 60, '{}') returning id`);
  const [{ a0, x0 }] = await sql(`select public.side_fx($1, 'road_pct') a0, public.road_ambush_chance($1) x0`, [p.heroId]);
  await sql(`insert into public.character_meals (character_id, slot, dish_id, until) values ($1, 'drink', $2, now() + interval '1 hour')
             on conflict (character_id, slot) do update set dish_id = excluded.dish_id, until = excluded.until`, [p.heroId, dish]);
  const [{ a1, xp }] = await sql(`select public.side_fx($1, 'road_pct') a1, public.food_fx($1, 'prof_xp') xp`, [p.heroId]);
  assert.ok(Number(a1) < Number(a0), `${a0} -> ${a1}`);
  assert.ok(Number(xp) > 0);
  await sql(`update public.dishes set main = 'stony', side = null where id = $1`, [dish]);
  const [{ x1 }] = await sql(`select public.road_ambush_chance($1) x1`, [p.heroId]);
  assert.ok(Number(x1) < Number(x0), `${x0} -> ${x1}`);
  // drinks no longer add to fight stats
  const [{ hp }] = await sql(`select public.food_fx($1, 'hp_pct') hp`, [p.heroId]);
  assert.equal(Number(hp), 0);
});

test('a hearty drink holds the night gloom back while it lasts', async () => {
  await clime({ on: true, night: true });
  const [{ id: zone }] = await sql(`select z.id from public.zones z join public.regions r on r.id = z.region
     where not z.city and z.dungeon is null and r.gloom >= 3 order by r.gloom, z.id limit 1`);
  const mk = async (name) => {
    const p = await Player.create(name);
    await p.moveTo(zone);
    await sql(`update public.characters set level = 30, hp = 100000, hp_updated_at = now() - interval '10 minutes' where id = $1`, [p.heroId]);
    return p;
  };
  const a = await mk('Coldone'), b = await mk('Warmone');
  const [{ id: dish }] = await sql(`insert into public.dishes (sig, name, name_parts, method, drink, tier, strength, main, side, harmony, minutes, ingredients)
     values ('test|warm', 'Warm Drink', '{}', 'brew', true, 5, 20, 'hearty', null, 0.5, 60, '{}') returning id`);
  await sql(`insert into public.character_meals (character_id, slot, dish_id, until) values ($1, 'drink', $2, now() + interval '1 hour')`, [b.heroId, dish]);
  const [{ ha }] = await sql('select public.current_hp($1) ha', [a.heroId]);
  const [{ hb }] = await sql('select public.current_hp($1) hb', [b.heroId]);
  assert.ok(hb > ha, `${ha} vs ${hb}`);
});

// v0.32.0: Hunger and Thirst, hidden previews, the first cook's XP, the Master Cook's tips.
test('eating fills Hunger and Thirst, water fills Thirst, and both drain with time', async () => {
  const p = await Player.create('Hungry');
  await plainCooking();
  await give(p, STEW, 1);
  const r = await p.cook({ p_items: STEW, p_method: 'stew' });
  let l = await p.call('larder');
  assert.equal(Number(l.hunger), 0);
  await p.call('eat_dish', { p_dish: r.dish_id });
  l = await p.call('larder');
  assert.ok(Number(l.hunger) > 20 && Number(l.thirst) > 20, `${l.hunger} ${l.thirst}`);
  await sql(`select public.res_add($1::uuid, 'ing_well_water', 2)`, [p.heroId]);
  const w = await p.call('drink_water', { p_res: 'ing_well_water' });
  assert.ok(Number(w.thirst) >= Number(l.thirst) + 10);
  await assert.rejects(p.call('drink_water', { p_res: 'ing_barley' }), GameError);
  // three hours later: 30 less of each
  await sql(`update public.characters set food_at = food_at - interval '3 hours' where id = $1`, [p.heroId]);
  const l2 = await p.call('larder');
  assert.ok(Math.abs(Number(l2.thirst) - (Number(w.thirst) - 30)) < 1, `${w.thirst} -> ${l2.thirst}`);
  assert.equal(Number((await p.call('larder')).hunger), Math.max(0, Math.round((Number(l.hunger) - 30) * 10) / 10));
});

test('a full stomach heals faster, a full flask takes gloom off; nothing bad when empty', async () => {
  await clime({ on: true, night: false });
  const [{ id: zone }] = await sql(`select z.id from public.zones z join public.regions r on r.id = z.region
     where not z.city and z.dungeon is null and r.gloom >= 2 order by r.gloom, z.id limit 1`);
  const mk = async (name, hunger) => {
    const p = await Player.create(name);
    await p.moveTo(zone);
    await sql(`update public.characters set level = 30, hp = 10, hp_updated_at = now() - interval '30 seconds',
                 hunger = $2, food_at = now() where id = $1`, [p.heroId, hunger]);
    return p;
  };
  const a = await mk('Empty', 0), b = await mk('Full', 100);
  const [{ ha }] = await sql('select public.current_hp($1) ha', [a.heroId]);
  const [{ hb }] = await sql('select public.current_hp($1) hb', [b.heroId]);
  assert.ok(hb > ha, `${ha} vs ${hb}`);
});

test('an undiscovered pot shows only its main virtue; the first cook learns more', async () => {
  const p = await Player.create('Explorer');
  await plainCooking();
  const POT = { ing_barley: 3, ing_well_water: 2 };
  const pv = await p.call('cook_preview', { p_items: POT, p_method: 'boil' });
  assert.equal(pv.hidden, true);
  assert.equal(pv.name, undefined);
  assert.ok(pv.main && pv.strength_lo <= pv.strength_hi);
  await give(p, POT, 2);
  await p.cook({ p_items: POT, p_method: 'boil' });
  const [{ xp: x1 }] = await sql(`select xp from public.character_proficiencies where character_id = $1 and prof_id = 'cooking'`, [p.heroId]);
  await p.cook({ p_items: POT, p_method: 'boil' });
  const [{ xp: x2 }] = await sql(`select xp from public.character_proficiencies where character_id = $1 and prof_id = 'cooking'`, [p.heroId]);
  assert.ok(x1 >= 4 * (x2 - x1), `${x1} then +${x2 - x1}`);
  const pv2 = await p.call('cook_preview', { p_items: POT, p_method: 'boil' });
  assert.ok(pv2.name && !pv2.hidden);
});

test('the Master Cook gives a tip once in a while, in a city only', async () => {
  const p = await Player.create('Pupil');
  const h = await p.call('cook_hint');
  assert.ok(h.virtue && h.method && h.a && h.b && h.a !== h.b, JSON.stringify(h));
  await assert.rejects(p.call('cook_hint'), GameError);
  const l = await p.call('larder');
  assert.equal(l.hints.length, 1);
  assert.ok(l.hint_at);
  const q = await Player.create('Wanderer');
  await q.moveTo('mossy_hollow');
  await assert.rejects(q.call('cook_hint'), GameError);
});

// v0.32.1: dishes on the auction house and in the mail.
async function seller(name) {
  const p = await Player.create(name);
  await sql(`update public.characters set gold = 100000, level = 20 where id = $1`, [p.heroId]);
  await p.moveTo('hearthmoor');
  const [s] = await sql(`select id from public.city_spots where city = 'hearthmoor' and kind = 'auction' limit 1`);
  await sql(`update public.characters set city_spot = $2, action = null where id = $1`, [p.heroId, s.id]);
  return p;
}
const dishQty = async (p, id) => Number((await sql('select qty from public.character_dishes where character_id = $1 and dish_id = $2', [p.heroId, id]))[0]?.qty ?? 0);

test('dishes go on the auction house like materials and land in the buyer\'s Larder', async () => {
  const s = await seller('Saucier');
  const b = await seller('Gourmand');
  await plainCooking();
  await give(s, STEW, 4);
  await sql(`update public.characters set city_spot = 'hearthmoor_kitchen' where id = $1`, [s.heroId]);
  const r = await s.cook({ p_items: STEW, p_method: 'stew', p_times: 4 });
  const [a] = await sql(`select id from public.city_spots where city = 'hearthmoor' and kind = 'auction' limit 1`);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [s.heroId, a.id]);
  const have = await dishQty(s, r.dish_id);
  const lid = await s.call('auction_list_dish', { p_dish: r.dish_id, p_qty: 3, p_unit_price: 40 });
  assert.equal(await dishQty(s, r.dish_id), have - 3);
  await assert.rejects(s.call('auction_list_dish', { p_dish: r.dish_id, p_qty: 99, p_unit_price: 40 }), GameError);
  const seen = (await b.call('auction_browse_resources', { p_kind: 'dish' })).find((e) => Number(e.id) === Number(lid));
  assert.ok(seen && seen.kind === 'dish' && seen.name === 'Hearty Barley Stew' && Number(seen.dish_id) === Number(r.dish_id), JSON.stringify(seen));
  assert.ok((await b.call('auction_browse_resources', { p_search: 'barley stew' })).some((e) => Number(e.id) === Number(lid)));
  const g0 = (await s.hero()).gold;
  await b.call('auction_buy_resource', { p_listing: lid, p_qty: 2 });
  assert.equal(await dishQty(b, r.dish_id), 2);
  assert.equal((await s.hero()).gold, g0 + 80 - Math.ceil(80 * 0.05));
  // the rest comes back
  await s.call('auction_cancel_resource', { p_listing: lid });
  assert.equal(await dishQty(s, r.dish_id), have - 2);
  // materials still work
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'ore_1', 5)`, [s.heroId]);
  const ml = await s.call('auction_list_resource', { p_res: 'ore_1', p_qty: 5, p_unit_price: 3 });
  await b.call('auction_buy_resource', { p_listing: ml, p_qty: 5 });
});

test('dishes can be sent in a parcel', async () => {
  const s = await seller('Packer');
  const b = await seller('Receiver');
  await plainCooking();
  await give(s, STEW, 2);
  const r = await s.cook({ p_items: STEW, p_method: 'stew', p_times: 2 });
  const have = await dishQty(s, r.dish_id);
  const m = await s.call('mail_send', { p_to: 'Receiver', p_subject: 'Supper', p_body: '', p_post: 'hearthmoor', p_res: { [`dish:${r.dish_id}`]: 2 } });
  assert.equal(await dishQty(s, r.dish_id), have - 2);
  await sql(`update public.mail set arrives_at = now() - interval '1 second' where id = $1`, [m.id]);
  const st = await b.call('mail_state');
  const got = st.inbox.find((x) => Number(x.id) === Number(m.id));
  assert.equal(got.res[0].name, 'Hearty Barley Stew');
  await b.call('mail_collect', { p_id: m.id });
  assert.equal(await dishQty(b, r.dish_id), 2);
});
