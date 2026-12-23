-- ---------------------------------------------------------------------------------------------------------------
-- 5. The lands
-- ---------------------------------------------------------------------------------------------------------------
insert into public.regions (id, name, description, min_level, x, y, entry, open, sort, terrain, owner_kind, owner_name, owner_ref,
                            owner_note, owner_color, owner_since, contestable, ruler_kind, ruler_name, ruler_ref, ruler_note, ruler_color, side, continent)
select l.id, l.name, l.description, l.lvl, l.x, l.y, null, true, 1500 + l.n, l.terrain,
       'monster', m.name, m.id, m.flavor, '#8b8f98', now(), false,
       'monster', m.name, m.id, m.flavor, '#8b8f98', null, 'worldsend'
  from tv_we_land l join tv_we_mon m on m.id = l.boss
on conflict (id) do update set name = excluded.name, description = excluded.description, min_level = excluded.min_level, terrain = excluded.terrain;

insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region)
select l.place, l.place_name, l.place_desc, l.lvl, 30, 2400 + row_number() over (order by l.lvl, l.id), false, l.id from tv_we_land l
on conflict (id) do nothing;
update public.regions r set entry = l.place from tv_we_land l where r.id = l.id and r.entry is null;

-- The monsters. The measure is a usual monster of level 70, as on Whalefall (0288) and the Sunless Coast (0294); the heroes who come here wear what the Sunless Coast gave them.
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor, dmg_type, resist, reach, move, traits, moves, move_every, phase2, pack, pack_max, pack_chance, tricks)
select m.id, m.zone, m.name, m.lvl, greatest(1, round(b.hp * m.hpf * f.hp))::int, greatest(1, round(b.atk * m.atkf * f.atk))::int,
       m.kind, null, m.flavor, m.dmg, m.resist, 1, 1, m.traits, m.moves, 2,
       case when m.kind = 'boss' then jsonb_build_object('hp', case when m.part = 'end' then 0.8 else 0.6 end, 'atk', 1.15, 'every', 2, 'moves', to_jsonb(m.moves), 'traits', '["enrage"]'::jsonb, 'text', m.rage) end,
       null, 0, 0, m.tricks
  from tv_we_mon m
  cross join lateral (select percentile_cont(0.5) within group (order by x.hp * power(1.06, 70 - x.level)) hp, percentile_cont(0.5) within group (order by x.atk * power(1.045, 70 - x.level)) atk
                        from public.monsters x join public.zones z on z.id = x.zone_id
                       where x.kind = 'normal' and z.dungeon is null and x.level between 66 and 70 and x.zone_id not like 'ip\_%' and x.zone_id not like 'wp\_%' and x.zone_id not like 'sp\_%' and x.zone_id not like 'ep\_%') b
  cross join lateral (select case when m.kind = 'aggressive' then power(1.06, m.lvl - 70) else (9.0 + (m.lvl - 91) * 3.0 / 9) * case when m.kind <> 'boss' then 1 when m.part = 'end' then 1.2 else 1.1 end end hp,
                             case when m.kind = 'aggressive' then power(1.045, m.lvl - 70) else (5.2 + (m.lvl - 91) * 1.0 / 9) * case when m.kind <> 'boss' then 1 when m.part = 'end' then 0.95 else 1.05 end end atk) f
on conflict (id) do nothing;
update public.monsters m set kin = t.kin from tv_we_mon t where m.id = t.id and m.kin is distinct from t.kin;

-- The harbour, and seven villages with a hearth.
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region)
select v.id, v.name, v.description, 1, 10, 970, true, v.region from tv_we_home v where v.size = 'city'
on conflict (id) do nothing;
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, trade)
select v.id, v.name, v.description, 70, 60, 5480 + row_number() over (order by v.id)::int, false, v.region, v.size from tv_we_home v where v.size <> 'city'
on conflict (id) do nothing;
insert into public.trade_posts (zone, size, makes, needs) select v.id, v.size, v.makes, v.needs from tv_we_home v on conflict (zone) do nothing;
insert into public.hearths (zone, radius) select v.id, 0 from tv_we_home v on conflict (zone) do nothing;
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select v.id || substr(s.id, length('varrow_landing') + 1), v.id, s.name, s.kind, s.npc, s.area, s.x, s.y, s.blurb, s.sort, s.station
  from public.city_spots s cross join tv_we_home v where s.city = 'varrow_landing' and v.size = 'city' and s.kind <> 'embassy'   -- no caravan gets here
on conflict (id) do nothing;
insert into public.sea_ports (city, region) select v.id, v.region from tv_we_home v where v.size = 'city' on conflict (city) do update set region = excluded.region;
select pg_temp.patch('public.grocer_tier(text)', $a$when 'wickhaven' then 15$a$, $b$when 'wickhaven' then 15 when 'brink' then 15$b$);

-- What can be dug, cut and picked: the materials of item level 90.
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier, water, site)
select 'g_' || g.kind || '_' || l.id, g.name, g.description, l.lvl, 60, 6300 + row_number() over (order by l.lvl, l.id, g.kind), false, l.id, g.kind, 18, case when g.kind = 'water' then g.water end, 'wild'
  from tv_we_land l join tv_we_dig g on g.land = l.id
on conflict (id) do nothing;
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier, water, site)
select 'g_water_' || v.id, v.name || ' Rope Quay', 'The fishermen sit here with a rope round the waist, and the other end is tied to the church. The fish are good. Bring a fishing rod.', 1, 60, 5512, false, v.region, 'water', 15, 'sea', 'safe'
  from tv_we_home v where v.size = 'city'
on conflict (id) do nothing;

insert into public.zone_paths (a, b, seconds)
select x.a, x.b, x.s from (
  select r.entry a, z.id b, case when z.city then 90 when z.trade is not null then 90 else 75 end s
    from tv_we_land l join public.regions r on r.id = l.id join public.zones z on z.region = l.id and z.id <> r.entry and z.settlement is null
   where (z.gather is not null and coalesce(z.site, '') <> 'safe') or z.trade is not null or z.city
  union all select v.id, 'g_water_' || v.id, 60 from tv_we_home v where v.size = 'city') x
 where not exists (select 1 from public.zone_paths p where (p.a = x.a and p.b = x.b) or (p.b = x.a and p.a = x.b));

insert into public.region_roads (a, b, seconds, kind, fare, chain)
select t.a, t.b, t.seconds, 'road', 0, t.chain from tv_we_road t
 where not exists (select 1 from public.region_roads r where (r.a = t.a and r.b = t.b) or (r.a = t.b and r.b = t.a));
update public.regions r set rim = t.rim from tv_we_rim t where r.id = t.id and r.rim is distinct from t.rim;

-- Where a boat can be pulled up.
update public.sea_waters w set shore = (select array_agg(distinct x order by x) from unnest(w.shore || t.shore) x), kind = 4, level = greatest(w.level, 70)
  from tv_we_water t where t.id = w.id and t.shore <> '{}' and (not t.shore <@ w.shore or w.kind < 4 or w.level < 70);

select pg_temp.patch('public.road_bandit(uuid)', $a$and m.zone_id not like 'sp\_%'$a$, $b$and m.zone_id not like 'sp\_%' and m.zone_id not like 'ep\_%'$b$);

-- The hoards under the dungeons kept the materials of item level 90 until there was a land for them. Now every tier above the fifteenth comes from its own land, and only from there.
select pg_temp.patch('public.deep_hoard(uuid, integer, integer)', $a$tier := case when p_floor >= 7 then 18 else 15 end;$a$, $b$tier := 15;$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 6. What is found
-- ---------------------------------------------------------------------------------------------------------------
-- Named pieces of item level 90: one for each kind of giant, one for each piece of the land, what the Last Titan keeps, and what lies between the teeth of the Leviathan.
do $$
declare r record; t public.item_templates; base public.item_templates;
begin
  for r in select * from tv_we_item u where not exists (select 1 from public.item_templates i where i.id = u.id) order by id loop
    base := null;
    select it.* into base from public.item_templates it
     where it.min_level = 90 and it.base_id is null and it.slot = r.slot and coalesce(it.wtype, it.armor_type, '') = r.typ and it.id ~ '^(shop|craft)_'
     order by it.id ~ '^shop_(heavy|medium|light|robe)_' desc, it.id !~ '^shop_spiked_' desc, it.rarity = 'trash' desc, it.id limit 1;
    if base.id is null then raise exception 'worldsend: no plain piece for % (% %)', r.id, r.slot, r.typ; end if;
    t := jsonb_populate_record(base, jsonb_build_object('id', r.id, 'name', r.name, 'rarity', r.rarity, 'min_level', 90, 'flavor', r.flavor, 'str', 0, 'dex', 0, 'agi', 0, 'intellect', 0, 'spirit', 0, 'vit', 0, 'resolve', 0, 'value', 1, 'made_value', 0)
      || (select coalesce(jsonb_object_agg(key, value::int), '{}'::jsonb) from jsonb_each_text(r.seed)));
    insert into public.item_templates select t.* on conflict (id) do nothing;
    perform public.named_item_fit(r.id);
    update public.item_templates set value = greatest(1, round(value * 0.7)) where id = r.id;
  end loop;
end $$;
insert into public.monster_loot (monster_id, item_id, chance)
select m.id, i.id, case m.kind when 'boss' then null when 'normal' then 0.03 else 0.02 end
  from tv_we_mon m join tv_we_item i on (m.kind <> 'boss' and i.kind = m.name) or (m.kind = 'boss' and i.kind = m.part)
on conflict (monster_id, item_id) do nothing;
insert into public.maw_pieces (item_id) select id from tv_we_item where kind = 'maw' on conflict (item_id) do nothing;
-- A lord may also leave a plain piece of the tier; every place hides one of its piece of the land.
insert into public.monster_loot (monster_id, item_id, chance)
select m.id, i.id, null from tv_we_mon m join public.item_templates i on i.min_level = 90 and i.base_id is null and i.id like 'shop\_%' and abs(hashtext(m.id || i.id)) % 12 = 0
 where m.kind = 'boss' and m.part <> 'end'
on conflict (monster_id, item_id) do nothing;
insert into public.zone_loot (zone_id, item_id, chance)
select l.place, i.id, 0.006 from tv_we_land l join tv_we_item i on i.kind = l.part
on conflict (zone_id, item_id) do nothing;
insert into public.zone_loot (zone_id, item_id, chance)
select l.place, i.id, 0.012 from tv_we_land l join public.item_templates i on i.min_level = 90 and i.base_id is null and i.id like 'shop\_%' and abs(hashtext(l.place || i.id)) % 10 = 0
on conflict (zone_id, item_id) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 7. Work for a party: the board of Brink
-- ---------------------------------------------------------------------------------------------------------------
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, land)
select 'land_' || r.id, 'board', 'Bounty: ' || r.name,
       'Whatever lives in ' || r.name || ' leans on the same chain as we do. Five less of them, and it creaks less. Go together, look at the wind first, and do not all stand in one place.',
       70, 'land', r.id, 5, 74, public.quest_gold('land', 5, 74, false) * 3, public.quest_xp('land', 15, 70, false), true, 100 + r.min_level, r.id
  from public.regions r join tv_we_land l on l.id = r.id
on conflict (id) do nothing;
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, land)
select 'wanted_' || b.id, 'board', 'Wanted: ' || b.name, format('%s has settled in %s, and the ground there is no longer level. Bring a party, and bring somebody who can heal. Brink pays for the proof. Do not bring the whole of it; we have to think of the weight.', b.name, l.name),
       70, 'kill', b.id, 1, b.level, public.quest_gold('kill', 1, 74, true) * 2, public.quest_xp('kill', 1, 70, true), true, 200 + b.level, l.id
  from tv_we_land l join public.monsters b on b.id = l.boss
on conflict (id) do nothing;
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, land) values
  ('chains_worldsend', 'board', 'Walk the chains', 'Somebody has to look at the chains from close by, and from close by means from on top. Cross eight of them, whichever you like, and tell us which of them creak. Look at the wind before you go: when it blows across, nobody crosses.',
   70, 'do', 'chain', 8, 70, public.quest_gold('land', 5, 74, false) * 2, public.quest_xp('land', 10, 70, false), true, 90, 'we_tether')
on conflict (id) do nothing;
select pg_temp.patch('public.journey_leg_untolled(uuid, text, timestamptz)', $a$  if hold > 0 then perform$a$, $b$  if ch is not null then perform public.quest_do(cid, 'chain', 1); end if;
  if hold > 0 then perform$b$);

-- @placegen

select public.gloom_rebuild();
select public.war_refresh_lands();
select public.tr_content_sync();

-- What only the server may call.
do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace
     and p.proname in ('wind_until', 'chain_course', 'rim_open', 'chain_wait', 'chain_pace', 'galleon_on_leave', 'galleon_on_death', 'leviathan_no', 'gi_stand', 'giant_chain', 'giant_break', 'gi_duty', 'galleon_pay', 'galleon_helm_ok', 'galleon_heir', 'leviathan_up', 'leviathan_get', 'leviathan_tick', 'leviathan_json',
       'leviathan_join', 'leviathan_step', 'leviathan_part', 'leviathan_paid', 'leviathan_owed') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;
