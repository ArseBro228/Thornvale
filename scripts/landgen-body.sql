-- (hand-written part of 0141, appended by scripts/landgen.mjs)

-- ---------------------------------------------------------------- the lands and their places
insert into public.regions (id, name, description, min_level, x, y, entry, open, sort, terrain, owner_kind, owner_name, owner_ref,
                            owner_note, owner_color, owner_since, contestable, ruler_kind, ruler_name, ruler_ref, ruler_note, ruler_color, side)
select l.id, l.name, l.description, l.lvl, l.x, l.y, null, true, 400 + row_number() over (order by l.side, l.lvl, l.id), l.terrain,
       'monster', m.name, m.id, m.flavor, coalesce(s.color, '#8a6d4f'), now(), true,
       'monster', m.name, m.id, m.flavor, coalesce(s.color, '#8a6d4f'), l.side
  from tv_kl_land l
  join tv_kl_mon m on m.id = l.boss
  left join public.sides s on s.id = l.side
on conflict (id) do nothing;

insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region)
select l.place, l.place_name, l.place_desc, l.lvl,
       coalesce((select z.hunt_seconds from public.zones z
                  where not z.city and z.gather is null and z.id not like 'kp\_%'
                    and exists (select 1 from public.monsters m where m.zone_id = z.id and m.kind = 'normal')
                  order by abs(z.min_level - l.lvl), z.id limit 1), 30),
       1000 + row_number() over (order by l.lvl, l.id), false, l.id
  from tv_kl_land l
on conflict (id) do nothing;
update public.regions r set entry = l.place from tv_kl_land l where r.id = l.id and r.entry is null;

-- A mine and a wood or herb patch in every land, of the tier its level calls for.
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier)
select 'g_' || g.kind || '_' || l.id,
       regexp_replace(l.name, '^The ', '') || case g.kind when 'mine' then ' Diggings' when 'forest' then ' Timberwood' else ' Herb Glade' end,
       case g.kind when 'mine' then 'Old workings in the rock. Bring a pickaxe; ore and sometimes gems wait inside.'
                   when 'forest' then 'Tall timber, good for planks and hafts. Bring a woodaxe.'
                   else 'Herbs grow thick here between the thorns. Bring a sickle.' end,
       l.lvl, 60, 3000 + row_number() over (order by l.lvl, l.id, g.kind), false, l.id, g.kind,
       case when l.lvl < 5 then 1 when l.lvl < 10 then 2 when l.lvl < 15 then 3 when l.lvl < 20 then 4
            when l.lvl < 25 then 5 when l.lvl < 30 then 6 else 7 end
  from tv_kl_land l
  cross join lateral (values ('mine'),
    (case when l.terrain in ('fungal', 'fen', 'meadow', 'wither', 'fog') or hashtext(l.id) % 2 = 0 then 'herbs' else 'forest' end)) g(kind)
on conflict (id) do nothing;
insert into public.zone_paths (a, b, seconds)
select l.place, z.id, 75 from tv_kl_land l join public.zones z on z.region = l.id and z.gather is not null
 where not exists (select 1 from public.zone_paths p where (p.a = l.place and p.b = z.id) or (p.b = l.place and p.a = z.id));

-- ---------------------------------------------------------------- the monsters
-- Numbers come from the existing monster of the same kind nearest in level (all of its newer columns too),
-- moved to the new level and nudged for tanky or glassy monsters.
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor, dmg_type, resist, reach, move, traits,
                             moves, move_every, phase2, pack, pack_max, pack_chance)
select m.id, m.zone, m.name, m.lvl,
       greatest(1, round(t.hp * power(1.06, m.lvl - t.level) * m.hpf))::int,
       greatest(1, round(t.atk * power(1.045, m.lvl - t.level) * m.atkf))::int,
       m.kind, t.heavy_every, m.flavor, m.dmg, m.resist, t.reach, t.move, t.traits, t.moves, t.move_every,
       case when t.phase2 is null then null else jsonb_set(t.phase2, '{text}', to_jsonb(m.rage)) end,
       case when m.kind = 'normal' then m.pack end, t.pack_max, t.pack_chance
  from tv_kl_mon m
  cross join lateral (select * from public.monsters x
                       where x.kind = m.kind and x.id not in (select id from tv_kl_mon)
                       order by abs(x.level - m.lvl), x.id limit 1) t
on conflict (id) do nothing;

-- A warlord drops from the list of the warlord its numbers came from (the plain and named pieces of that level).
insert into public.monster_loot (monster_id, item_id, chance)
select m.id, ml.item_id, ml.chance
  from tv_kl_mon m
  cross join lateral (select x.id from public.monsters x
                       where x.kind = 'boss' and x.id not in (select id from tv_kl_mon)
                         and exists (select 1 from public.monster_loot y where y.monster_id = x.id and y.chance is null)
                       order by abs(x.level - m.lvl), x.id limit 1) t
  join public.monster_loot ml on ml.monster_id = t.id and ml.chance is null
 where m.kind = 'boss'
on conflict (monster_id, item_id) do nothing;

-- A place drops the plain pieces of the old place nearest in level.
insert into public.zone_loot (zone_id, item_id, chance)
select l.place, zl.item_id, zl.chance
  from tv_kl_land l
  cross join lateral (select z.id from public.zones z
                       where z.region not in (select id from tv_kl_land) and z.gather is null and not z.city
                         and exists (select 1 from public.zone_loot q where q.zone_id = z.id)
                       order by abs(z.min_level - l.lvl), z.id limit 1) t
  join public.zone_loot zl on zl.zone_id = t.id and zl.item_id not like 'loc\_%'
on conflict (zone_id, item_id) do nothing;

-- ---------------------------------------------------------------- signature pieces and keepsakes (as in v0.18.3)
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

-- ---------------------------------------------------------------- roads
-- Rebuilt between every pair of lands that share a border; the ships stay. A hero already on a journey keeps going.
delete from public.region_roads;
insert into public.region_roads (a, b, seconds, kind) select a, b, seconds, kind from tv_road;
