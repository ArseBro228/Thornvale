-- (hand-written part, appended by scripts/islegen.mjs)

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- A land one can only sail to (regions.continent holds its group of islands; the map knows the names of the groups).
create or replace function public.isle_land(p_region text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.regions r where r.id = p_region and r.continent like 'isle\_%')
$$;
revoke all on function public.isle_land(text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- The islands and their places
-- ---------------------------------------------------------------------------------------------------------------
insert into public.regions (id, name, description, min_level, x, y, entry, open, sort, terrain, owner_kind, owner_name, owner_ref,
                            owner_note, owner_color, owner_since, contestable, ruler_kind, ruler_name, ruler_ref, ruler_note, ruler_color, side, continent)
select l.id, l.name, l.description, l.lvl, l.x, l.y, null, true, 1100 + row_number() over (order by g.sort, l.lvl, l.id), l.terrain,
       'monster', m.name, m.id, m.flavor, '#8a6d4f', now(), true,
       'monster', m.name, m.id, m.flavor, '#8a6d4f', null, l.grp
  from tv_il_land l
  join tv_il_group g on g.id = l.grp
  join tv_il_mon m on m.id = l.boss
on conflict (id) do nothing;

insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region)
select l.place, l.place_name, l.place_desc, l.lvl,
       coalesce((select z.hunt_seconds from public.zones z
                  where not z.city and z.gather is null and z.dungeon is null and z.id not like 'ip\_%'
                    and exists (select 1 from public.monsters m where m.zone_id = z.id and m.kind = 'normal')
                  order by abs(z.min_level - l.lvl), z.id limit 1), 30),
       1900 + row_number() over (order by l.lvl, l.id), false, l.id
  from tv_il_land l
on conflict (id) do nothing;
update public.regions r set entry = l.place from tv_il_land l where r.id = l.id and r.entry is null;

-- The monsters. Health and attack: the middle of what monsters within four levels have, moved to the level (+6% health and
-- +4.5% attack a level, as everywhere). A lord and a garrison are copied from the nearest one of their kind on the mainland.
-- Before the gathering places, because a wild one takes its lurkers from the monsters of its land.
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor, dmg_type, resist, reach, move, traits,
                             moves, move_every, phase2, pack, pack_max, pack_chance)
select m.id, m.zone, m.name, m.lvl, greatest(1, round(b.hp * m.hpf))::int, greatest(1, round(b.atk * m.atkf))::int,
       'normal', null, m.flavor, m.dmg, m.resist, m.reach, m.move, m.traits, m.moves, 2, null,
       m.pack, case when m.pack is null then 0 else 2 end, case when m.pack is null then 0 else 0.35 end
  from tv_il_mon m
  cross join lateral (select percentile_cont(0.5) within group (order by x.hp * power(1.06, m.lvl - x.level)) hp,
                             percentile_cont(0.5) within group (order by x.atk * power(1.045, m.lvl - x.level)) atk
                        from public.monsters x join public.zones z on z.id = x.zone_id
                       where x.kind = 'normal' and z.dungeon is null and abs(x.level - m.lvl) <= 4
                         and x.zone_id not like 'ip\_%') b
 where m.kind = 'normal'
on conflict (id) do nothing;
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor, dmg_type, resist, reach, move, traits,
                             moves, move_every, phase2, pack, pack_max, pack_chance)
select m.id, m.zone, m.name, m.lvl,
       greatest(1, round(t.hp * power(1.06, m.lvl - t.level)))::int, greatest(1, round(t.atk * power(1.045, m.lvl - t.level)))::int,
       m.kind, t.heavy_every, m.flavor, m.dmg, m.resist, t.reach, t.move, t.traits, t.moves, t.move_every,
       case when t.phase2 is null then null else jsonb_set(t.phase2, '{text}', to_jsonb(m.rage)) end, null, t.pack_max, t.pack_chance
  from tv_il_mon m
  cross join lateral (select x.* from public.monsters x join public.zones z on z.id = x.zone_id
                       where x.kind = m.kind and z.dungeon is null and x.zone_id not like 'ip\_%'
                       order by abs(x.level - m.lvl) + case when x.dmg_type = m.dmg then 0 else 2.5 end, x.id limit 1) t
 where m.kind <> 'normal'
on conflict (id) do nothing;

-- A mine, a wood or herb patch and a fishing place on every island.
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier, water)
select 'g_' || g.kind || '_' || l.id,
       regexp_replace(l.name, '^The ', '') || case g.kind when 'mine' then ' Diggings' when 'forest' then ' Timberwood' when 'herbs' then ' Herb Glade'
                                                          else case l.water when 'ice' then ' Ice Holes' when 'lake' then ' Lake' else ' Shore' end end,
       case g.kind when 'mine' then 'Old workings in the rock above the tide. Bring a pickaxe; ore and sometimes gems wait inside.'
                   when 'forest' then 'Wind-bent timber, tough and full of salt. Good for planks and hafts. Bring a woodaxe.'
                   when 'herbs' then 'Herbs that only grow where the spray reaches them. Bring a sickle.'
                   else case l.water when 'ice' then 'Holes cut through the ice. Bring a fishing rod and warm gloves: cold-water fish.'
                             when 'lake' then 'Still water in the middle of the island, fresh as rain. Bring a fishing rod: lake fish and crayfish.'
                             else 'Rocks and shingle where the sea comes in. Bring a fishing rod: sea fish, shellfish, roe and kelp.' end end,
       l.lvl, 60, 5200 + row_number() over (order by l.lvl, l.id, g.kind), false, l.id, g.kind, public.level_tier(l.lvl),
       case when g.kind = 'water' then l.water end
  from tv_il_land l
  cross join lateral (values ('mine'), ('water'),
    (case when l.terrain in ('fungal', 'fen', 'meadow', 'wither', 'fog') or abs(hashtext(l.id)) % 2 = 0 then 'herbs' else 'forest' end)) g(kind)
on conflict (id) do nothing;

-- One harbour village in each group: a trade post, and the hearth of its islands.
create temp table tv_il_village (id text primary key, region text, name text, size text, makes text[], needs text[], description text) on commit drop;
insert into tv_il_village values
  ('v_il_oilcan_cay', 'il_oilcan_cay', 'Lamplighters'' Row', 'hamlet', '{sea,fuel}', '{farm,craft}', 'Nine houses, nine lamps in nine windows. It is the only street in the Candle Isles that never goes dark, and they are very proud of it.'),
  ('v_il_purse_key', 'il_purse_key', 'Purse Harbour', 'town', '{luxury,drink,craft}', '{farm,timber}', 'The market of the Cutpurse Keys. Nobody asks where your goods are from, and nobody expects you to ask either.'),
  ('v_il_feverleaf', 'il_feverleaf', 'Quiet Cove', 'village', '{herbal,luxury}', '{craft,mine}', 'Forty people who moved to the noisiest islands in the world and then went looking for the one bay where the birds sleep.'),
  ('v_il_stumble', 'il_stumble', 'Stumble Harbour', 'village', '{beast,mine}', '{farm,drink}', 'A fishing village in the hollow of a very large footprint. When it rains, the main street is a pond.'),
  ('v_il_brineback', 'il_brineback', 'Sweetwater', 'hamlet', '{sea,luxury}', '{drink,timber}', 'The one well in the Saltbones that does not taste of the sea. The village grew around it, and so did the guards.'),
  ('v_il_kettle_floe', 'il_kettle_floe', 'Kettle Camp', 'village', '{beast,sea}', '{fuel,timber}', 'Skin huts around a kettle as wide as a mill wheel. It has not been off the fire in sixty years. Bring your own spoon.'),
  ('v_il_first_fang', 'il_first_fang', 'Storm Cellar', 'hamlet', '{mine,craft}', '{farm,fuel}', 'A village with no roofs at all, because it is under the ground. You find it by the row of iron rods and the smell of soup.');
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, trade)
select v.id, v.name, v.description, r.min_level, 60, 5400 + row_number() over (order by v.id)::int, false, v.region, v.size
  from tv_il_village v join public.regions r on r.id = v.region
on conflict (id) do nothing;
insert into public.trade_posts (zone, size, makes, needs) select v.id, v.size, v.makes, v.needs from tv_il_village v on conflict (zone) do nothing;
insert into public.hearths (zone, radius) select v.id, 0 from tv_il_village v on conflict (zone) do nothing;

insert into public.zone_paths (a, b, seconds)
select r.entry, z.id, case when z.trade is not null then 90 else 75 end
  from tv_il_land l join public.regions r on r.id = l.id join public.zones z on z.region = l.id and z.id <> r.entry
 where (z.gather is not null or z.trade is not null)
   and not exists (select 1 from public.zone_paths p where (p.a = r.entry and p.b = z.id) or (p.b = r.entry and p.a = z.id));

insert into public.region_roads (a, b, seconds, kind, fare)
select t.a, t.b, t.seconds, 'road', 0 from tv_il_road t
 where not exists (select 1 from public.region_roads r where (r.a = t.a and r.b = t.b) or (r.a = t.b and r.b = t.a));

-- ---------------------------------------------------------------------------------------------------------------
-- Loot: plain pieces of the tier from the lords and the places, signature pieces and keepsakes (as in v0.18.3 and v0.21.4)
-- ---------------------------------------------------------------------------------------------------------------
insert into public.monster_loot (monster_id, item_id, chance)
select m.id, i.id, null
  from tv_il_mon m
  join public.item_templates i on i.id ~ ('_' || public.level_tier(least(m.lvl, 70)) || '$')
   and exists (select 1 from public.shop_stock s where s.item_id = i.id)
   and abs(hashtext(m.id || i.id)) % 3 = 0
 where m.kind = 'boss'
on conflict (monster_id, item_id) do nothing;
insert into public.zone_loot (zone_id, item_id, chance)
select l.place, i.id, 0.01
  from tv_il_land l
  join public.item_templates i on i.id ~ ('_' || public.level_tier(l.lvl) || '$')
   and exists (select 1 from public.shop_stock s where s.item_id = i.id)
   and abs(hashtext(l.place || i.id)) % 10 = 0
on conflict (zone_id, item_id) do nothing;

do $$
declare r record; t public.item_templates; base public.item_templates;
begin
  for r in select * from tv_il_loot u where not exists (select 1 from public.item_templates i where i.id = u.id) order by lvl, id loop
    base := null;
    if r.slot = 'weapon' or r.typ <> '' or r.slot = 'shield' then
      select it.* into base from public.item_templates it
       where it.slot = r.slot and it.rarity = 'trash'
         and coalesce(it.wtype, it.armor_type, '') = r.typ
         and exists (select 1 from public.shop_stock s where s.item_id = it.id)
       order by (it.min_level <= r.lvl) desc, abs(it.min_level - r.lvl), it.id limit 1;
    end if;
    t := jsonb_populate_record(coalesce(base, null::public.item_templates),
      jsonb_build_object('id', r.id, 'name', r.name, 'slot', r.slot, 'rarity', r.rarity, 'min_level', r.lvl,
        'flavor', r.flavor, 'str', 0, 'dex', 0, 'agi', 0, 'intellect', 0, 'spirit', 0, 'vit', 0, 'resolve', 0,
        'atk', coalesce(base.atk, 0), 'def', coalesce(base.def, 0), 'value', 1, 'made_value', 0)
      || case when base.id is null then jsonb_build_object('speed', 0, 'capacity', 0, 'belt_uses', 0, 'belt_carry', 0,
             'mount_speed', 0, 'req_str', 0, 'req_agi', 0, 'req_int', 0, 'req_dex', 0, 'spell_power', 0, 'ammo', 0,
             'prof_level', 0, 'spikes', 0, 'res_capacity', 0, 'mods', '{}'::jsonb) else '{}'::jsonb end
      || (select coalesce(jsonb_object_agg(key, value::int), '{}'::jsonb) from jsonb_each_text(r.seed)));
    insert into public.item_templates select t.* on conflict (id) do nothing;
    perform public.named_item_fit(r.id);
    update public.item_templates set value = greatest(1, round(value * 0.7)) where id = r.id;
  end loop;
  insert into public.monster_loot (monster_id, item_id, chance)
  select monster_id, id, chance from tv_il_loot where monster_id is not null
  on conflict (monster_id, item_id) do nothing;
  insert into public.zone_loot (zone_id, item_id, chance)
  select zone_id, id, chance from tv_il_loot where zone_id is not null
  on conflict (zone_id, item_id) do nothing;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Bounties for the islands. Boards only post what lies on their own side of the water (board_posts).
-- ---------------------------------------------------------------------------------------------------------------
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, land)
select 'land_' || r.id, 'board', 'Bounty: ' || r.name,
       'The harbourmasters pay for every beast culled on ' || r.name || ', because ships will not land there otherwise. Fifteen will do.',
       greatest(1, r.min_level - 1), 'land', r.id, 15, r.min_level + 1,
       public.quest_gold('land', 15, r.min_level + 1, false), public.quest_xp('land', 15, r.min_level + 1, false),
       true, 100 + r.min_level, r.id
  from public.regions r join tv_il_land l on l.id = r.id
on conflict (id) do nothing;
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, land)
select 'wanted_' || b.id, 'board', 'Wanted: ' || b.name,
       format('%s holds %s. The harbourmasters have put a price on that head. Look for the lair; do not go alone if you can help it.', b.name, l.name),
       greatest(1, b.level - 2), 'kill', b.id, 1, b.level,
       public.quest_gold('kill', 1, b.level, true), public.quest_xp('kill', 1, b.level, true), true, 200 + b.level, l.id
  from tv_il_land l join public.monsters b on b.id = l.boss
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- Six port cities, one for each kingdom, each inside a coast land that is already on the map. The land keeps its name, its
-- hunting place, its monsters and its roads; you arrive where you always did, and the port is a short walk away.
-- ---------------------------------------------------------------------------------------------------------------
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region)
select p.id, p.name, p.description, 1, 10, 960 + p.sort, true, p.land from tv_il_port p
on conflict (id) do nothing;
insert into public.zone_paths (a, b, seconds)
select r.entry, p.id, 90 from tv_il_port p join public.regions r on r.id = p.land
 where not exists (select 1 from public.zone_paths q where (q.a = r.entry and q.b = p.id) or (q.b = r.entry and q.a = p.id));
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select p.id || substr(s.id, length('varrow_landing') + 1), p.id, s.name, s.kind, s.npc, s.area, s.x, s.y, s.blurb, s.sort, s.station
  from public.city_spots s cross join tv_il_port p
 where s.city = 'varrow_landing'
on conflict (id) do nothing;
insert into public.trade_posts (zone, size, makes, needs)
select p.id, 'city', v.makes, v.needs
  from tv_il_port p join (values
    ('kaldhavn', '{sea,beast,craft}'::text[], '{fuel,luxury}'::text[]), ('bellquay', '{sea,herbal,craft}', '{timber,fuel}'),
    ('lionhaven', '{sea,luxury,craft}', '{timber,drink}'), ('cindermouth', '{sea,fuel,mine,craft}', '{drink,timber}'),
    ('mosshithe', '{sea,timber,craft}', '{mine,luxury}'), ('bannerhaven', '{sea,farm,craft}', '{fuel,luxury}')) v(id, makes, needs) on v.id = p.id
on conflict (zone) do nothing;
insert into public.hearths (zone, radius) select p.id, 0 from tv_il_port p on conflict (zone) do nothing;
-- A wharf to fish from, watched by the town.
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier, water, site)
select 'g_water_' || p.id, p.name || ' Wharf', 'A plank wharf with mooring posts, watched from the town wall. Bring a fishing rod. Nothing lairs here.',
       r.min_level, 60, 5500 + p.sort, false, p.land, 'water', public.level_tier(r.min_level), 'sea', 'safe'
  from tv_il_port p join public.regions r on r.id = p.land
on conflict (id) do nothing;
insert into public.zone_paths (a, b, seconds)
select p.id, 'g_water_' || p.id, 60 from tv_il_port p
 where not exists (select 1 from public.zone_paths q where (q.a = p.id and q.b = 'g_water_' || p.id) or (q.b = p.id and q.a = 'g_water_' || p.id));

-- ---------------------------------------------------------------------------------------------------------------
-- Rules that pick places from the whole world leave the islands alone: nobody can walk or cart there.
-- ---------------------------------------------------------------------------------------------------------------
-- Home waters: robbery there is a crime as on the roads of the kingdoms (it brings a bounty), not open war.
select pg_temp.patch('public.pvp_area(text)'::regprocedure,
  $a$or r.continent is not null then 'open'$a$, $b$or (r.continent is not null and r.continent not like 'isle\_%') then 'open'$b$);
do $$
declare f regprocedure; n int := 0;
begin
  -- Contracts for carts, and trade news.
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'contract_offers' loop
    perform pg_temp.patch(f, $a$and tp.size <> 'city'$a$, $b$and tp.size <> 'city' and not public.isle_land(z.region)$b$); n := n + 1;
  end loop;
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'trade_spawn' loop
    perform pg_temp.patch(f, $a$join public.zones z on z.id = tp.zone join public.regions g on g.id = z.region
       where ($a$, $b$join public.zones z on z.id = tp.zone join public.regions g on g.id = z.region
       where not public.isle_land(g.id) and ($b$);
    perform pg_temp.patch(f, $a$from public.regions g
       where exists$a$, $b$from public.regions g
       where not public.isle_land(g.id) and exists$b$); n := n + 1;
  end loop;
  -- Robbers on the roads of the mainland are not the pirates of the islands.
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'road_bandit' loop
    perform pg_temp.patch(f, $a$and m.id not like 'guard\_%'$a$, $b$and m.id not like 'guard\_%' and m.zone_id not like 'ip\_%'$b$); n := n + 1;
  end loop;
  if n < 3 then raise exception 'islands: a function to patch is missing (% of 3)', n; end if;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Where everything stands inside its land (from scripts/placegen.ts)
-- ---------------------------------------------------------------------------------------------------------------
-- @placegen

-- An island without a road to a harbour village still belongs to one: the nearest of its group, over the water.
select pg_temp.patch('public.gloom_rebuild()'::regprocedure, $a$  update public.regions r
     set gloom = case$a$, $b$  insert into _gl   /* islands */
  select r.id, n.zone, least(6, 2 + round(n.d / 2))::int
    from public.regions r
    cross join lateral (select h.zone, sqrt(power(q.x - r.x, 2) + power(q.y - r.y, 2)) d
                          from public.hearths h join public.zones z on z.id = h.zone join public.regions q on q.id = z.region
                         where q.continent = r.continent order by 2, 1 limit 1) n
   where r.continent like 'isle\_%' and not exists (select 1 from _gl g where g.region = r.id);

  update public.regions r
     set gloom = case$b$);
select public.gloom_rebuild();
select public.war_refresh_lands();   -- no war front runs through a land with a city in it
select public.tr_content_sync();
