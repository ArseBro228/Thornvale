-- v0.45.4 "The Night the Rivers Came Back": the main continent grows from 318 to 467 lands, the isle from 5 to 9, the ocean is wider,
-- and a river runs along every border between the kingdoms and around Ashcross.
-- Written by scripts/rivers/gen.ts from scripts/rivers/body.sql and the lists beside it. Change those, not this file.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

create temp table tv_at (id text primary key, x numeric, y numeric) on commit drop;
create temp table tv_land (id text primary key, name text, description text, lvl int, x numeric, y numeric, side text, isle boolean, terrain text, place text, place_name text, place_desc text, boss text, bounty text, gather text, river boolean, rich boolean) on commit drop;
create temp table tv_mon (id text primary key, zone text, name text, lvl int, kind text, hpf numeric, atkf numeric, dmg text, resist jsonb, flavor text, pack text, rage text) on commit drop;
create temp table tv_loot (id text primary key, name text, slot text, typ text, rarity text, lvl int, seed jsonb, flavor text, zone_id text, monster_id text, chance numeric) on commit drop;
create temp table tv_more (monster_id text, item_id text) on commit drop;
create temp table tv_road (a text, b text, seconds int, crossing text, name text) on commit drop;
create temp table tv_sea (id int primary key, name text, about text, level int, x numeric, y numeric, kind int, near int[], shore text[], poly numeric[]) on commit drop;
--@at
--@lands
--@mons
--@items
--@more
--@roads
insert into tv_sea values
--@waters
;

-- ---------------------------------------------------------------------------------------------------------------
-- What a river is: it runs between two lands of the mainland whose banks differ. A road across it is a bridge, a ford or a swim.
-- ---------------------------------------------------------------------------------------------------------------
alter table public.regions add column if not exists bank text;
alter table public.region_roads add column if not exists crossing text check (crossing in ('bridge', 'ford', 'swim'));
alter table public.region_roads add column if not exists name text;
comment on column public.regions.bank is 'Which side of the rivers a land of the mainland lies on. Two neighbours with different banks have a river between them (v0.45.4).';
comment on column public.region_roads.crossing is 'How the road crosses a river: the main bridge of a border (no delay), a ford (+20 min), or straight through the water (+60 min). The seconds hold it already.';

create or replace function public.on_isle(p_region text) returns boolean language sql immutable as $$
  select p_region in ('hearthmoor_vale', 'hollin_farm', 'quarry_road', 'millbrook', 'eastmarch', 'gull_meadows', 'driftwood_shore', 'cloudberry_moor', 'beacon_hill')
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- The old lands move, the Southern Pass goes (sealed since the first day, no place in it, no road to it).
-- ---------------------------------------------------------------------------------------------------------------
delete from public.regions r where r.id = 'southern_pass' and not exists (select 1 from public.zones z where z.region = r.id);
update public.regions r set x = t.x, y = t.y from tv_at t where t.id = r.id and (r.x, r.y) is distinct from (t.x, t.y);

-- ---------------------------------------------------------------------------------------------------------------
-- The lost lands
-- ---------------------------------------------------------------------------------------------------------------
insert into public.regions (id, name, description, min_level, x, y, entry, open, sort, terrain, owner_kind, owner_name, owner_ref,
                            owner_note, owner_color, owner_since, contestable, ruler_kind, ruler_name, ruler_ref, ruler_note, ruler_color, side, parent)
select l.id, l.name, l.description, l.lvl, l.x, l.y, null, true, 3000 + row_number() over (order by not l.isle, l.side, l.lvl, l.id), l.terrain,
       case when l.isle then h.owner_kind else 'monster' end, case when l.isle then h.owner_name else m.name end, case when l.isle then h.owner_ref else m.id end,
       case when l.isle then h.owner_note else m.flavor end, case when l.isle then h.owner_color else coalesce(s.color, '#8a6d4f') end, now(), true,
       case when l.isle then h.ruler_kind else 'monster' end, case when l.isle then h.ruler_name else m.name end, case when l.isle then h.ruler_ref else m.id end,
       case when l.isle then h.ruler_note else m.flavor end, case when l.isle then h.ruler_color else coalesce(s.color, '#8a6d4f') end, l.side, case when l.isle then h.parent end
  from tv_land l
  join tv_mon m on m.id = l.boss
  join public.regions h on h.id = 'hollin_farm'
  left join public.sides s on s.id = l.side
on conflict (id) do nothing;
update public.regions r set bank = case when r.continent is null and not coalesce(r.water, false) and not public.on_isle(r.id) then coalesce(r.side, 'wild') end;

insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region)
select l.place, l.place_name, l.place_desc, l.lvl,
       coalesce((select z.hunt_seconds from public.zones z join public.regions r on r.id = z.region
                  where not z.city and z.gather is null and z.dungeon is null and r.continent is null
                    and exists (select 1 from public.monsters m where m.zone_id = z.id and m.kind = 'normal')
                  order by abs(z.min_level - l.lvl), z.id limit 1), 30),
       6000 + row_number() over (order by l.lvl, l.id), false, l.id
  from tv_land l
on conflict (id) do nothing;
update public.regions r set entry = l.place from tv_land l where r.id = l.id and r.entry is null;

-- What kind of creature the new names mean. (v0390 kin)
select pg_temp.patch('public.monster_kin(text)', $a$    when p_name in ('The Rot Sovereign', 'The Unlit') then 'horror'$a$, $b$    when p_name in ('The Rot Sovereign', 'The Unlit') then 'horror'
    when p_name in ('Cave Newt', 'Moor Adder', 'Tusked Otter', 'Mud Lamprey', 'Nest Robber Crow', 'Mud Hippo', 'Salt Hare', 'Reed Cobra', 'Frost Heron', 'Ice Pike', 'Old Hundred-Teeth', 'Old Sobek-Tooth') then 'beast'
    when p_name in ('Willow Nixie', 'Rusalka Oriel', 'Rusalka Seren', 'Rusalka Vesna', 'Two-Moons-in-the-Water') then 'spirit'
    when p_name in ('Reed Drowner', 'Marl the Weir-Drowner', 'Tibb the Weir-Drowner') then 'undead'$b$);

-- The monsters. Health and attack: the middle of what the mainland's monsters within four levels have, moved to the level (+6% health and
-- +4.5% attack a level, as everywhere) and nudged for the tough and the brittle. How one fights comes from its own kind, or from the nearest in level.
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor, dmg_type, resist, reach, move, traits,
                             moves, move_every, phase2, pack, pack_max, pack_chance)
select m.id, m.zone, m.name, m.lvl, greatest(1, round(b.hp * m.hpf))::int, greatest(1, round(b.atk * m.atkf))::int,
       'normal', t.heavy_every, m.flavor, m.dmg, m.resist, t.reach, t.move, t.traits, t.moves, t.move_every, null,
       m.pack, case when m.pack is null then 0 else 2 end, case when m.pack is null then 0 else 0.35 end
  from tv_mon m
  cross join lateral (select percentile_cont(0.5) within group (order by x.hp * power(1.06, m.lvl - x.level)) hp,
                             percentile_cont(0.5) within group (order by x.atk * power(1.045, m.lvl - x.level)) atk
                        from public.monsters x join public.zones z on z.id = x.zone_id join public.regions r on r.id = z.region
                       where x.kind = 'normal' and z.dungeon is null and r.continent is null and abs(x.level - m.lvl) <= 4) b
  cross join lateral (select x.* from public.monsters x join public.zones z on z.id = x.zone_id join public.regions r on r.id = z.region
                       where x.kind = 'normal' and z.dungeon is null and r.continent is null
                       order by x.name <> m.name, abs(x.level - m.lvl) + case when x.dmg_type = m.dmg then 0 else 2.5 end, x.id limit 1) t
 where m.kind = 'normal'
on conflict (id) do nothing;
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor, dmg_type, resist, reach, move, traits,
                             moves, move_every, phase2, pack, pack_max, pack_chance)
select m.id, m.zone, m.name, m.lvl,
       greatest(1, round(t.hp * power(1.06, m.lvl - t.level)))::int, greatest(1, round(t.atk * power(1.045, m.lvl - t.level)))::int,
       m.kind, t.heavy_every, m.flavor, m.dmg, m.resist, t.reach, t.move, t.traits, t.moves, t.move_every,
       case when t.phase2 is null then null else jsonb_set(t.phase2, '{text}', to_jsonb(m.rage)) end, null, t.pack_max, t.pack_chance
  from tv_mon m
  cross join lateral (select x.* from public.monsters x join public.zones z on z.id = x.zone_id join public.regions r on r.id = z.region
                       where x.kind = m.kind and z.dungeon is null and r.continent is null
                       order by abs(x.level - m.lvl) + case when x.dmg_type = m.dmg then 0 else 2.5 end, x.id limit 1) t
 where m.kind <> 'normal'
on conflict (id) do nothing;

-- A mine, a wood or herb patch, and a place to fish where the land lies on a river.
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier, water)
select 'g_' || g.kind || '_' || l.id,
       regexp_replace(l.name, '^The ', '') || case g.kind when 'mine' then ' Diggings' when 'forest' then ' Timberwood' when 'herbs' then ' Herb Glade' else ' River' end,
       case g.kind when 'mine' then 'Old workings in the rock. Bring a pickaxe; ore and sometimes gems wait inside.'
                   when 'forest' then 'Tall timber, good for planks and hafts. Bring a woodaxe.'
                   when 'herbs' then 'Herbs grow thick here between the thorns. Bring a sickle.'
                   else 'The river came back in one night and brought its fish with it. Bring a fishing rod: river fish and crayfish.' end,
       l.lvl, 60, 7000 + row_number() over (order by l.lvl, l.id, g.kind), false, l.id, g.kind, public.level_tier(l.lvl),
       case when g.kind = 'water' then 'river' end
  from tv_land l
  cross join lateral (select 'mine' kind union all select l.gather union all select case l.gather when 'herbs' then 'forest' else 'herbs' end where l.rich
    union all select 'water' where l.river) g
on conflict (id) do nothing;
-- Varnholt's own woods of tier 6 and 7 lay two hours from its cities on the wider map: Dwarfgate and Kilnunder get one.
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier)
select 'g_forest_' || r.id, r.name || ' Timberwood', 'Tall timber, good for planks and hafts. Bring a woodaxe.', r.min_level, 60, 7990, false, r.id, 'forest', public.level_tier(r.min_level)
  from public.regions r where r.id in ('kl_kilnunder', 'dwarfgate')
on conflict (id) do nothing;
insert into public.zone_paths (a, b, seconds)
select r.entry, 'g_forest_' || r.id, 75 from public.regions r where r.id in ('kl_kilnunder', 'dwarfgate')
   and not exists (select 1 from public.zone_paths p where 'g_forest_' || r.id in (p.a, p.b));
insert into public.zone_paths (a, b, seconds)
select l.place, z.id, 75 from tv_land l join public.zones z on z.region = l.id and z.gather is not null
 where not exists (select 1 from public.zone_paths p where (p.a = l.place and p.b = z.id) or (p.b = l.place and p.a = z.id));

-- ---------------------------------------------------------------------------------------------------------------
-- Roads: the mainland gets its new net, everything else keeps its own. The isle joins its four new lands.
-- ---------------------------------------------------------------------------------------------------------------
delete from public.region_roads rr using public.regions a, public.regions b
 where a.id = rr.a and b.id = rr.b and rr.kind = 'road' and a.bank is not null and b.bank is not null;
insert into public.region_roads (a, b, seconds, kind, fare, crossing, name)
select t.a, t.b, t.seconds, 'road', 0, t.crossing, t.name from tv_road t
 where not exists (select 1 from public.region_roads r where (r.a = t.a and r.b = t.b) or (r.a = t.b and r.b = t.a));
-- The ferries: the sea is wider, the fares are not.
update public.region_roads rr
   set seconds = case when public.on_isle(rr.a) or public.on_isle(rr.b) then rr.seconds
                      when 'last_wharf_land' in (rr.a, rr.b) then 5400 else 4800 end
 where rr.kind = 'ship' and (rr.a in ('varrow_landing_land', 'dustwater_land', 'last_wharf_land') or rr.b in ('varrow_landing_land', 'dustwater_land', 'last_wharf_land'));
-- A planned route is kept as far as its roads still exist.
update public.characters c set route = coalesce((
  select array_agg(q.n order by q.o) from (
    select u.n, u.o, bool_and(exists (select 1 from public.region_roads r where (r.a = u.p and r.b = u.n) or (r.b = u.p and r.a = u.n))) over (order by u.o) good
      from (select n, o, coalesce(lag(n) over (order by o), (select z.region from public.zones z where z.id = coalesce(case when c.action = 'travel' then c.action_zone end, c.location))) p
              from unnest(c.route) with ordinality x(n, o)) u) q where q.good), '{}')
 where cardinality(c.route) > 0;

-- ---------------------------------------------------------------------------------------------------------------
-- Loot: plain pieces of the nearest old place and warlord, signature pieces and keepsakes (as in v0.18.3)
-- ---------------------------------------------------------------------------------------------------------------
insert into public.monster_loot (monster_id, item_id, chance)
select m.id, ml.item_id, ml.chance
  from tv_mon m
  cross join lateral (select x.id from public.monsters x join public.zones z on z.id = x.zone_id join public.regions r on r.id = z.region
                       where x.kind = 'boss' and z.dungeon is null and r.continent is null and x.id not in (select id from tv_mon)
                         and exists (select 1 from public.monster_loot y where y.monster_id = x.id and y.chance is null)
                       order by abs(x.level - m.lvl), x.id limit 1) t
  join public.monster_loot ml on ml.monster_id = t.id and ml.chance is null
 where m.kind = 'boss'
on conflict (monster_id, item_id) do nothing;
insert into public.zone_loot (zone_id, item_id, chance)
select l.place, zl.item_id, zl.chance
  from tv_land l
  cross join lateral (select z.id from public.zones z join public.regions r on r.id = z.region
                       where r.continent is null and r.id not in (select id from tv_land) and z.gather is null and not z.city and z.dungeon is null
                         and exists (select 1 from public.zone_loot q where q.zone_id = z.id and q.item_id not like 'loc\_%')
                       order by abs(z.min_level - l.lvl), z.id limit 1) t
  join public.zone_loot zl on zl.zone_id = t.id and zl.item_id not like 'loc\_%'
on conflict (zone_id, item_id) do nothing;

do $$
declare r record; t public.item_templates; base public.item_templates;
begin
  for r in select * from tv_loot u where not exists (select 1 from public.item_templates i where i.id = u.id) order by lvl, id loop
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
  select monster_id, id, chance from tv_loot where monster_id is not null
  union all select monster_id, item_id, 0.03 from tv_more
  on conflict (monster_id, item_id) do nothing;
  insert into public.zone_loot (zone_id, item_id, chance)
  select zone_id, id, chance from tv_loot where zone_id is not null
  on conflict (zone_id, item_id) do nothing;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Bounties, and the quests of the rivers: everybody's steward sends you to a main bridge, then into the water beside it.
-- ---------------------------------------------------------------------------------------------------------------
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, land)
select 'land_' || l.id, 'board', 'Bounty: ' || l.name, l.bounty, greatest(1, l.lvl - 1), 'land', l.id, 15, l.lvl + 1,
       public.quest_gold('land', 15, l.lvl + 1, false), public.quest_xp('land', 15, l.lvl + 1, false), true, 100 + l.lvl, l.id
  from tv_land l
on conflict (id) do nothing;
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, land)
select 'wanted_' || b.id, 'board', 'Wanted: ' || b.name,
       format('%s holds %s. The Watch has put a price on that head. Look for the lair; do not go alone if you can help it.', b.name, l.name),
       greatest(1, b.level - 2), 'kill', b.id, 1, b.level,
       public.quest_gold('kill', 1, b.level, true), public.quest_xp('kill', 1, b.level, true), true, 200 + b.level, l.id
  from tv_land l join public.monsters b on b.id = l.boss
on conflict (id) do nothing;
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, requires) values
  ('rivers_1', 'steward', 'The Night the Rivers Came Back',
   'You felt it too, I think. Everybody did. The dead Heartstone under Ashcross beat once, one single time, and all over the continent the thorns let go of the rivers they drank dry forty years ago. By morning there was water along every border, and behind the water lay lands our maps had already crossed out. The masons went out the same day, and every border has one great bridge again. Go and cross one. Come back and tell me whether it holds, and what they say about us on the other side.',
   8, 'do', 'bridge', 1, 10, 900, 3000, false, -40, null),
  ('rivers_2', 'steward', 'Where There Is No Bridge',
   'A bridge is a place where somebody can wait for you. The smugglers never use one, and in a war neither will we. There are fords on every border, where the water comes up to your belt, and with enough patience you can swim it anywhere. Cross a river away from the bridge, at a ford or straight through. Dry your boots before you come back in, please. The carpet is new.',
   10, 'do', 'ford', 1, 12, 1200, 4200, false, -39, 'rivers_1')
on conflict (id) do nothing;

select pg_temp.patch('public.quest_afar(public.quests)', $a$  if q.npc = 'surveyor' then return true; end if;   /* v0338 */$a$,
  $b$  if q.npc = 'surveyor' or q.id like 'rivers\_%' then return true; end if;   /* v0338, v0390 */$b$);
select pg_temp.patch('public.chronicle()', $a$(q.id like 'story\_%' or q.id like 'first\_%')$a$, $b$(q.id like 'story\_%' or q.id like 'first\_%' or q.id like 'rivers\_%')$b$);

-- On the road: the journal says how you cross, and the quests count it.
select pg_temp.patch('public.journey_leg_untolled(uuid, text, timestamptz)', $a$declare c public.characters; r public.regions; cur text;$a$, $b$declare over text; bridge text; c public.characters; r public.regions; cur text;$b$);
select pg_temp.patch('public.journey_leg_untolled(uuid, text, timestamptz)', $a$then rr.chain else (rr.chain + 4) % 8 end into secs, bt, ch from$a$,
  $b$then rr.chain else (rr.chain + 4) % 8 end, rr.crossing, rr.name into secs, bt, ch, over, bridge from$b$);
select pg_temp.patch('public.journey_leg_untolled(uuid, text, timestamptz)', $a$  if hold > 0 then perform public.write_log($a$,
  $b$  if over is not null then   /* v0390 the rivers */
    perform public.quest_do(cid, case when over = 'bridge' then 'bridge' else 'ford' end, 1);
    perform public.write_log(cid, 'info', case over when 'bridge' then format('Your road crosses the river on %s.', bridge)
      when 'ford' then 'Your road goes through a ford. The water is cold, and you go slowly.'
      else 'There is no bridge and no ford on this road. You look for a quiet stretch of the river and swim.' end);
  end if;
  if hold > 0 then perform public.write_log($b$);
-- The world is wider, and so is the longest route one may plan.
select pg_temp.patch('public.plan_route(text[])', 'cardinality(p_regions) > 40', 'cardinality(p_regions) > 70');
select pg_temp.patch('public.ship_sail(bigint, integer[], text)', 'cardinality(p_route) > 80', 'cardinality(p_route) > 140');

-- ---------------------------------------------------------------------------------------------------------------
-- The wider ocean (from scripts/rivers/seas.ts). Every water keeps its number and its name and moves with the coast beside it; new ones fill the gaps.
-- ---------------------------------------------------------------------------------------------------------------
do $$
declare waters int;
begin
  select count(*) into waters from tv_sea where id > 0;
  if waters = 0 then return; end if;   -- first pass of the generator
  if exists (select 1 from public.sea_waters w where not exists (select 1 from tv_sea t where t.id = w.id)) then raise exception 'rivers: a water of the old sea is missing'; end if;
  update public.sea_waters w set x = t.x, y = t.y, kind = t.kind, level = t.level, near = t.near, shore = t.shore, poly = t.poly from tv_sea t where t.id = w.id;
  update public.zones z set gather_tier = public.level_tier(least(t.level, 70)) from tv_sea t where t.id > 0 and z.id = 'sea_' || t.id and z.gather_tier <> public.level_tier(least(t.level, 70));
  insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier, water, site)
  select 'sea_' || id, name, about, 1, 60, 200000 + id, false, null, 'water', public.level_tier(least(level, 70)), 'sea', 'safe' from tv_sea where id > 0
  on conflict (id) do nothing;
  insert into public.sea_waters (id, x, y, kind, level, near, shore, poly) select id, x, y, kind, level, near, shore, poly from tv_sea where id > 0
  on conflict (id) do nothing;
  -- A ship under way reaches the water it is heading for at the time it was promised. The rest of its course is kept as far as it still holds together.
  update public.ships s set
    from_x = coalesce((select w.x from public.sea_waters w where w.id = s.water), (select r.x from public.sea_ports p join public.regions r on r.id = p.region where p.city = s.city), s.from_x),
    from_y = coalesce((select w.y from public.sea_waters w where w.id = s.water), (select r.y from public.sea_ports p join public.regions r on r.id = p.region where p.city = s.city), s.from_y)
   where s.state = 'sailing';
  update public.ships s set route = coalesce((
    select array_agg(q.n order by q.o) from (
      select u.n, u.o, bool_and(exists (select 1 from public.sea_waters w where w.id = u.p and u.n = any (w.near))) over (order by u.o) good
        from (select n, o, coalesce(lag(n) over (order by o), s.to_water, s.water) p from unnest(s.route) with ordinality x(n, o)) u) q where q.good), '{}')
   where cardinality(s.route) > 0;
  update public.ships s set dock_at = null
   where s.dock_at is not null and s.state = 'sailing'
     and not exists (select 1 from public.sea_ports p join public.sea_waters w on w.id = coalesce(s.route[cardinality(s.route)], s.to_water) where p.city = s.dock_at and p.region = any (w.shore));
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Where everything stands inside its land (from scripts/placegen.ts)
-- ---------------------------------------------------------------------------------------------------------------
--@spots

-- Half as many lands again, so half as many bounties: a board shows more of them, and what lies close by comes first.
select pg_temp.patch('public.board_posts(integer, text, text)', $a$/ 60.0, q.id$a$, $b$/ 15.0, q.id$b$);
select pg_temp.patch('public.board_posts(integer, text, text)', $a$     limit 24) o), '{}');$a$, $b$     limit 32) o), '{}');$b$);

-- The names of the bridges are words of the world like those of the lands.
select pg_temp.patch('public.tr_content_rows()', $a$    union all select 'Announcements', body, 'System channel message'$a$,
  $b$    union all select 'Places', name, 'Main bridge: ' || a || ' - ' || b from public.region_roads where name is not null
    union all select 'Announcements', body, 'System channel message'$b$);

select public.gloom_rebuild();
select public.war_refresh_lands();
select public.tr_content_sync();
