-- (hand-written part of 0150, appended by scripts/continentgen.mjs)

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

alter table public.regions add column if not exists continent text;
alter table public.region_roads add column if not exists fare int not null default 0;
comment on column public.regions.continent is 'v0.21.4: which continent across the Open Sea a land lies on (null: the round world)';
comment on column public.region_roads.fare is 'v0.21.4: gold a hero pays to take this ship (both ways)';

-- ---------------------------------------------------------------------------------------------------------------
-- Gear of tiers 8-10 (levels 42, 52, 62): every tier-7 weapon, armour piece, belt, pack and jewel, made of the new
-- materials. Numbers go on as they climbed from tier 6 to tier 7 (a straight line through the old tiers), so a
-- level 62 sword is to a level 30 sword what a level 30 one is to a level 1 one, roughly.
-- ---------------------------------------------------------------------------------------------------------------
create or replace function pg_temp.tier_name(p text, n int) returns text language plpgsql immutable as $$
declare r text := p; k int := n - 7;
begin
  r := replace(r, 'Briar Diamond', (array['Abyssal Opal', 'Stormheart Ruby', 'Heartstone'])[k]);
  r := replace(r, 'Thornsteel', (array['Duskiron', 'Skyforged', 'Heartstone'])[k]);
  r := replace(r, 'Thornwood', (array['Ghostbark', 'Skyroot', 'Heartwood'])[k]);
  r := replace(r, 'Elderthorn', (array['Ghostbark', 'Skyroot', 'Heartwood'])[k]);
  r := replace(r, 'Throneplate', (array['Duskplate', 'Skyplate', 'Heartplate'])[k]);
  r := replace(r, 'Thronewoven', (array['Duskwoven', 'Skywoven', 'Heartwoven'])[k]);
  r := replace(r, 'Thornleather', (array['Wyrmleather', 'Titanleather', 'Heartleather'])[k]);
  r := replace(r, 'Thornscale', (array['Duskscale', 'Skyscale', 'Heartscale'])[k]);
  r := replace(r, 'Thornhorn', (array['Duskhorn', 'Skyhorn', 'Hearthorn'])[k]);
  r := replace(r, 'Thornbeast', (array['Wyrm', 'Titan', 'Heartbeast'])[k]);
  r := replace(r, 'Thornhide', (array['Wyrmhide', 'Titanhide', 'Heartbeast'])[k]);
  r := replace(r, 'Soulbound', (array['Voidbound', 'Starbound', 'Heartbound'])[k]);
  r := replace(r, 'Soulsteel', (array['Voidsteel', 'Starsteel', 'Heartsteel'])[k]);
  r := regexp_replace(r, '^Thorn ', (array['Dusk ', 'Sky ', 'Heart '])[k]);
  if r = p then r := (array['Duskforged ', 'Skyforged ', 'Heartforged '])[k] || p; end if;
  return r;
end $$;

do $$
declare rc record; t7 public.item_templates; t6 public.item_templates; n int; lvl int; k numeric; j jsonb; e record;
        nid text; v6 numeric; v7 numeric; nv numeric; ratio numeric;
begin
  for n in 8..10 loop
    lvl := (array[42, 52, 62])[n - 7];
    k := (lvl - 30) / 5.0;
    for rc in select * from public.recipes where tier = 7 and out_kind = 'item' and kind in ('armor', 'weapon', 'gear', 'jewelry')
                 and out_id like '%\_7' order by id loop
      nid := regexp_replace(rc.out_id, '_7$', '_' || n);
      if exists (select 1 from public.item_templates where id = nid) then continue; end if;
      select * into t7 from public.item_templates where id = rc.out_id;
      select * into t6 from public.item_templates where id = regexp_replace(rc.out_id, '_7$', '_6');
      j := '{}'::jsonb;
      -- Every number that grew from tier 6 to tier 7 keeps growing at the same pace.
      for e in select key, value from jsonb_each(to_jsonb(t7)) where jsonb_typeof(value) = 'number'
                 and key not in ('min_level', 'value', 'prof_level', 'tool_tier') loop
        v7 := (e.value #>> '{}')::numeric;
        v6 := coalesce((to_jsonb(t6) ->> e.key)::numeric, v7);
        if v7 = v6 or v7 = 0 then continue; end if;
        nv := v7 + (v7 - v6) * k;
        if v7 = round(v7) then nv := round(nv); else nv := round(nv, 3); end if;
        j := j || jsonb_build_object(e.key, greatest(nv, 0));
      end loop;
      ratio := power(lvl / 30.0, 1.8);
      j := j || jsonb_build_object('id', nid, 'name', pg_temp.tier_name(t7.name, n), 'min_level', lvl,
        'value', round(t7.value * ratio), 'prof_level', case when t7.prof_level > 0 then public.prof_need(n) else 0 end,
        'flavor', coalesce(t7.flavor, ''));
      insert into public.item_templates select (jsonb_populate_record(t7, j)).* on conflict (id) do nothing;
      insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
      values (regexp_replace(rc.id, '_7$', '_' || n), pg_temp.tier_name(rc.name, n), rc.kind, rc.out_kind, nid, rc.out_qty,
              (select jsonb_object_agg(regexp_replace(key, '_7$', '_' || n), value) from jsonb_each(rc.inputs)),
              round(rc.gold * ratio), n, rc.sort + (n - 7), rc.prof, least(100, rc.prof_level + 10 * (n - 7)), rc.station)
      on conflict (id) do nothing;
      insert into public.shop_stock (npc, item_id, price, sort)
      select s.npc, nid, round(s.price * ratio), s.sort + (n - 7) from public.shop_stock s where s.item_id = rc.out_id
      on conflict do nothing;
    end loop;
  end loop;
end $$;

-- Six new brews for the far shores (alchemy only, like the best ones before them). Numbers are guesses.
insert into public.consumables (id, name, heal_pct, mana_pct, price, min_level, flavor, sort, slot, category, atk_pct, ward_pct,
                                crit_pct, buff_turns, bomb_mult, bomb_type, brewed_only)
values
  ('duskbloom_salve', 'Duskbloom Salve', 0.75, 0, 260, 44, 'A dark salve that closes wounds as night closes a day.', 60, 'heal', 'medical', 0, 0, 0, 0, 0, null, true),
  ('void_bomb', 'Void Bomb', 0, 0, 280, 46, 'A flask of nothing. Where it breaks, the world forgets to be.', 61, 'other', 'other', 0, 0, 0, 0, 3.0, 'shadow', true),
  ('skyreed_tonic', 'Skyreed Tonic', 0, 1.00, 300, 52, 'Thin and cold as mountain air. It fills you to the brim with power.', 62, 'mana', 'mana', 0, 0, 0, 0, 0, null, true),
  ('titan_brew', 'Titan Brew', 0, 0, 320, 54, 'Brewed from titan blood. For four turns you hit like one.', 63, 'other', 'other', 0.75, 0, 0.12, 4, 0, null, true),
  ('heartstone_ward', 'Heartstone Ward', 0, 0, 360, 60, 'A sliver of the living stone. For five turns it beats with you and takes the blows.', 64, 'other', 'other', 0, 0.45, 0, 5, 0, null, true),
  ('heartvine_draught', 'Heartvine Draught', 0.95, 0.70, 420, 62, 'Pressed from the vine that grows around the world''s heart.', 65, 'heal', 'potion', 0, 0, 0, 0, 0, null, true)
on conflict (id) do nothing;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station)
select 'r_' || v.id, v.name, 'medicine', 'consumable', v.id, 1, v.inputs, v.gold, v.tier, 400 + v.s, 'alchemy', v.prof, 'alchemy'
  from (values
    ('duskbloom_salve', 'Duskbloom Salve', '{"herb_8": 4, "hide_8": 1}'::jsonb, 150, 8, 60, 1),
    ('void_bomb', 'Void Bomb', '{"herb_8": 2, "essence_8": 2}'::jsonb, 160, 8, 62, 2),
    ('skyreed_tonic', 'Skyreed Tonic', '{"herb_9": 3, "essence_9": 3}'::jsonb, 180, 9, 70, 3),
    ('titan_brew', 'Titan Brew', '{"herb_9": 3, "hide_9": 1, "cutgem_9": 1}'::jsonb, 190, 9, 72, 4),
    ('heartstone_ward', 'Heartstone Ward', '{"herb_10": 2, "cutgem_10": 1, "essence_10": 2}'::jsonb, 220, 10, 80, 5),
    ('heartvine_draught', 'Heartvine Draught', '{"herb_10": 4, "cutgem_10": 1, "essence_10": 2}'::jsonb, 240, 10, 82, 6)
  ) as v(id, name, inputs, gold, tier, prof, s)
on conflict (id) do nothing;

-- Gathering of tiers 8-10 now exists, so each tier caps its experience just above the next tier's need.
create or replace function public.gather_xp_cap(p_tier integer) returns integer language sql immutable as $$
  select case when p_tier >= 10 then 100 else public.prof_need(p_tier + 1) + 10 end
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- The three ports: free towns with every service of a capital (no steward: they belong to no kingdom).
-- ---------------------------------------------------------------------------------------------------------------
insert into public.regions (id, name, description, min_level, x, y, entry, open, sort, terrain, owner_kind, owner_name, owner_ref,
                            owner_note, owner_color, contestable, ruler_kind, ruler_name, ruler_ref, ruler_note, ruler_color, side, continent)
select c.port || '_land', c.port_name, c.port_desc, c.lo, c.x, c.y, null, true, 260 + c.sort, c.port_terrain,
       'none', null, null, 'A free port. It belongs to no kingdom.', '#a89f91', false,
       'none', null, null, null, '#a89f91', null, c.id
  from tv_cl_cont c
on conflict (id) do update set x = excluded.x, y = excluded.y, continent = excluded.continent;
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region)
select c.port, c.port_name, c.port_desc, 1, 10, 930 + c.sort, true, c.port || '_land' from tv_cl_cont c
on conflict (id) do nothing;
update public.regions r set entry = c.port from tv_cl_cont c where r.id = c.port || '_land' and r.entry is null;
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select c.port || substr(s.id, length('aurelis') + 1), c.port, s.name, s.kind, s.npc, s.area, s.x, s.y, s.blurb, s.sort, s.station
  from public.city_spots s cross join tv_cl_cont c
 where s.city = 'aurelis' and s.kind <> 'quests'
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- The lands and their places
-- ---------------------------------------------------------------------------------------------------------------
insert into public.regions (id, name, description, min_level, x, y, entry, open, sort, terrain, owner_kind, owner_name, owner_ref,
                            owner_note, owner_color, owner_since, contestable, ruler_kind, ruler_name, ruler_ref, ruler_note, ruler_color, side, continent)
select l.id, l.name, l.description, l.lvl, l.x, l.y, null, true, 700 + row_number() over (order by l.cont, l.lvl, l.id), l.terrain,
       'monster', m.name, m.id, m.flavor, '#8a6d4f', now(), true,
       'monster', m.name, m.id, m.flavor, '#8a6d4f', null, l.cont
  from tv_cl_land l
  join tv_cl_mon m on m.id = l.boss
on conflict (id) do nothing;

insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region)
select l.place, l.place_name, l.place_desc, l.lvl,
       coalesce((select z.hunt_seconds from public.zones z
                  where not z.city and z.gather is null and z.id not like 'cp\_%'
                    and exists (select 1 from public.monsters m where m.zone_id = z.id and m.kind = 'normal')
                  order by abs(z.min_level - l.lvl), z.id limit 1), 30),
       1500 + row_number() over (order by l.lvl, l.id), false, l.id
  from tv_cl_land l
on conflict (id) do nothing;
update public.regions r set entry = l.place from tv_cl_land l where r.id = l.id and r.entry is null;

-- A mine and a wood or herb patch in every land, of the tier its level calls for (8-10).
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier)
select 'g_' || g.kind || '_' || l.id,
       regexp_replace(l.name, '^The ', '') || case g.kind when 'mine' then ' Diggings' when 'forest' then ' Timberwood' else ' Herb Glade' end,
       case g.kind when 'mine' then 'Old workings in the rock. Bring a pickaxe; ore and sometimes gems wait inside.'
                   when 'forest' then 'Tall timber, good for planks and hafts. Bring a woodaxe.'
                   else 'Herbs grow thick here between the thorns. Bring a sickle.' end,
       l.lvl, 60, 3500 + row_number() over (order by l.lvl, l.id, g.kind), false, l.id, g.kind, public.level_tier(l.lvl)
  from tv_cl_land l
  cross join lateral (values ('mine'),
    (case when l.terrain in ('fungal', 'fen', 'meadow', 'wither', 'fog') or hashtext(l.id) % 2 = 0 then 'herbs' else 'forest' end)) g(kind)
on conflict (id) do nothing;
insert into public.zone_paths (a, b, seconds)
select l.place, z.id, 75 from tv_cl_land l join public.zones z on z.region = l.id and z.gather is not null
 where not exists (select 1 from public.zone_paths p where (p.a = l.place and p.b = z.id) or (p.b = l.place and p.a = z.id));

-- ---------------------------------------------------------------------------------------------------------------
-- The monsters: numbers from the existing monster of the same kind nearest in level, moved to the new level
-- (+6% health and +4.5% attack a level, as everywhere) and nudged for tanky or glassy monsters.
-- ---------------------------------------------------------------------------------------------------------------
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor, dmg_type, resist, reach, move, traits,
                             moves, move_every, phase2, pack, pack_max, pack_chance)
select m.id, m.zone, m.name, m.lvl,
       greatest(1, round(t.hp * power(1.06, m.lvl - t.level) * m.hpf))::int,
       greatest(1, round(t.atk * power(1.045, m.lvl - t.level) * m.atkf))::int,
       m.kind, t.heavy_every, m.flavor, m.dmg, m.resist, t.reach, t.move, t.traits, t.moves, t.move_every,
       case when t.phase2 is null then null else jsonb_set(t.phase2, '{text}', to_jsonb(m.rage)) end,
       case when m.kind = 'normal' then m.pack end, t.pack_max, t.pack_chance
  from tv_cl_mon m
  cross join lateral (select * from public.monsters x
                       where x.kind = m.kind and x.id not in (select id from tv_cl_mon)
                       order by abs(x.level - m.lvl), x.id limit 1) t
on conflict (id) do nothing;

-- A warlord drops the plain pieces of its tier: the tier 8-10 shop gear nearest its level.
insert into public.monster_loot (monster_id, item_id, chance)
select m.id, i.id, null
  from tv_cl_mon m
  join public.item_templates i on i.id ~ ('_' || public.level_tier(least(m.lvl, 70)) || '$')
   and exists (select 1 from public.shop_stock s where s.item_id = i.id)
   and hashtext(m.id || i.id) % 3 = 0
 where m.kind = 'boss'
on conflict (monster_id, item_id) do nothing;

-- A place drops the plain pieces of its tier too, but fewer of them.
insert into public.zone_loot (zone_id, item_id, chance)
select l.place, i.id, 0.01
  from tv_cl_land l
  join public.item_templates i on i.id ~ ('_' || public.level_tier(l.lvl) || '$')
   and exists (select 1 from public.shop_stock s where s.item_id = i.id)
   and hashtext(l.place || i.id) % 10 = 0
on conflict (zone_id, item_id) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- Signature pieces and keepsakes (as in v0.18.3 and v0.20.4)
-- ---------------------------------------------------------------------------------------------------------------
do $$
declare r record; t public.item_templates; base public.item_templates;
begin
  for r in select * from tv_unique_loot u where not exists (select 1 from public.item_templates i where i.id = u.id) order by lvl, id loop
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
        'atk', coalesce(base.atk, 0), 'def', coalesce(base.def, 0), 'value', 1)
      || case when base.id is null then jsonb_build_object('speed', 0, 'capacity', 0, 'belt_uses', 0, 'belt_carry', 0,
             'mount_speed', 0, 'req_str', 0, 'req_agi', 0, 'req_int', 0, 'req_dex', 0, 'spell_power', 0, 'ammo', 0,
             'prof_level', 0, 'spikes', 0, 'res_capacity', 0, 'mods', '{}'::jsonb) else '{}'::jsonb end
      || (select coalesce(jsonb_object_agg(key, value::int), '{}'::jsonb) from jsonb_each_text(r.seed)));
    insert into public.item_templates select t.* on conflict (id) do nothing;
    perform public.named_item_fit(r.id);
    update public.item_templates set value = greatest(1, round(value * 0.7)) where id = r.id;
  end loop;
  insert into public.monster_loot (monster_id, item_id, chance)
  select monster_id, id, chance from tv_unique_loot where monster_id is not null
  on conflict (monster_id, item_id) do nothing;
  insert into public.zone_loot (zone_id, item_id, chance)
  select zone_id, id, chance from tv_unique_loot where zone_id is not null
  on conflict (zone_id, item_id) do nothing;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Roads on each continent, and the ships (with their fares)
-- ---------------------------------------------------------------------------------------------------------------
insert into public.region_roads (a, b, seconds, kind, fare)
select t.a, t.b, t.seconds, t.kind, t.fare from tv_road t
 where not exists (select 1 from public.region_roads r where (r.a = t.a and r.b = t.b) or (r.a = t.b and r.b = t.a));

-- The fare is paid when the ship sails (each leg of a journey starts here). Not enough gold: no passage.
do $$
begin
  if to_regprocedure('public.journey_leg_v0214(uuid, text, timestamp with time zone)') is null then
    alter function public.journey_leg(uuid, text, timestamp with time zone) rename to journey_leg_v0214;
  end if;
end $$;
create or replace function public.journey_leg(cid uuid, p_region text, p_at timestamp with time zone)
returns timestamp with time zone language plpgsql security definer set search_path = public as $$
declare cur text; f int; g bigint; dest text;
begin
  select z.region into cur from public.characters c join public.zones z on z.id = c.location where c.id = cid;
  select r.fare into f from public.region_roads r
   where r.kind = 'ship' and r.fare > 0 and ((r.a = cur and r.b = p_region) or (r.a = p_region and r.b = cur)) limit 1;
  if f is not null then
    select gold into g from public.characters where id = cid for update;
    select name into dest from public.regions where id = p_region;
    if g < f then
      raise exception 'The passage to % costs % gold', dest, f using detail = public.err_ev('e_ship_fare', jsonb_build_array(dest, f));
    end if;
    update public.characters set gold = gold - f where id = cid;
    perform public.write_log(cid, 'info', format('You pay %s gold for the passage to %s.', f, dest));
  end if;
  return public.journey_leg_v0214(cid, p_region, p_at);
end $$;
revoke all on function public.journey_leg(uuid, text, timestamp with time zone) from public, anon, authenticated;
revoke all on function public.journey_leg_v0214(uuid, text, timestamp with time zone) from public, anon, authenticated;

-- Beyond the sea no kingdom keeps the peace: outside the ports, anyone may attack anyone (as around Ashcross).
select pg_temp.patch('public.pvp_area(text)'::regprocedure,
  $a$when r.side = 'ashcross' then 'open'$a$, $b$when r.side = 'ashcross' or r.continent is not null then 'open'$b$);
