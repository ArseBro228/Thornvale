-- ---------------------------------------------------------------------------------------------------------------
-- 3. The lands
-- ---------------------------------------------------------------------------------------------------------------
insert into public.regions (id, name, description, min_level, x, y, entry, open, sort, terrain, owner_kind, owner_name, owner_ref,
                            owner_note, owner_color, owner_since, contestable, ruler_kind, ruler_name, ruler_ref, ruler_note, ruler_color, side, continent)
select l.id, l.name, l.description, l.lvl, l.x, l.y, null, true, 1400 + l.n, l.terrain,
       'monster', m.name, m.id, m.flavor, '#5d6aa8', now(), false,
       'monster', m.name, m.id, m.flavor, '#5d6aa8', null, 'sunless'
  from tv_sl_land l join tv_sl_mon m on m.id = l.boss
on conflict (id) do update set name = excluded.name, description = excluded.description, min_level = excluded.min_level, terrain = excluded.terrain;

insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region)
select l.place, l.place_name, l.place_desc, l.lvl, 30, 2300 + row_number() over (order by l.lvl, l.id), false, l.id from tv_sl_land l
on conflict (id) do nothing;
update public.regions r set entry = l.place from tv_sl_land l where r.id = l.id and r.entry is null;

-- The monsters. The measure is a usual monster of level 70, as on Whalefall (0288); from level 81 on a giant has 6.0 to 9.0 times its health, because by now the heroes wear what Whalefall gave them.
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor, dmg_type, resist, reach, move, traits, moves, move_every, phase2, pack, pack_max, pack_chance, tricks)
select m.id, m.zone, m.name, m.lvl, greatest(1, round(b.hp * m.hpf * f.hp))::int, greatest(1, round(b.atk * m.atkf * f.atk))::int,
       m.kind, null, m.flavor, m.dmg, m.resist, 1, 1, m.traits, m.moves, 2,
       case when m.kind = 'boss' then jsonb_build_object('hp', case when m.part = 'sun' then 0.8 else 0.6 end, 'atk', 1.15, 'every', 2, 'moves', to_jsonb(m.moves), 'traits', '["enrage"]'::jsonb, 'text', m.rage) end,
       null, 0, 0, m.tricks
  from tv_sl_mon m
  cross join lateral (select percentile_cont(0.5) within group (order by x.hp * power(1.06, 70 - x.level)) hp, percentile_cont(0.5) within group (order by x.atk * power(1.045, 70 - x.level)) atk
                        from public.monsters x join public.zones z on z.id = x.zone_id
                       where x.kind = 'normal' and z.dungeon is null and x.level between 66 and 70 and x.zone_id not like 'ip\_%' and x.zone_id not like 'wp\_%' and x.zone_id not like 'sp\_%') b
  cross join lateral (select case when m.kind = 'aggressive' then power(1.06, m.lvl - 70) else (6.0 + (m.lvl - 81) * 3.0 / 9) * case when m.kind <> 'boss' then 1 when m.part = 'sun' then 1.6 else 1.1 end end hp,
                             case when m.kind = 'aggressive' then power(1.045, m.lvl - 70) else (4.2 + (m.lvl - 81) * 1.2 / 9) * case when m.kind = 'boss' then 1.05 else 1 end end atk) f
on conflict (id) do nothing;
update public.monsters m set kin = t.kin from tv_sl_mon t where m.id = t.id and m.kin is distinct from t.kin;

-- The harbour, and six villages with a hearth.
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region)
select v.id, v.name, v.description, 1, 10, 970, true, v.region from tv_sl_home v where v.size = 'city'
on conflict (id) do nothing;
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, trade)
select v.id, v.name, v.description, 70, 60, 5470 + row_number() over (order by v.id)::int, false, v.region, v.size from tv_sl_home v where v.size <> 'city'
on conflict (id) do nothing;
insert into public.trade_posts (zone, size, makes, needs) select v.id, v.size, v.makes, v.needs from tv_sl_home v on conflict (zone) do nothing;
insert into public.hearths (zone, radius) select v.id, 0 from tv_sl_home v on conflict (zone) do nothing;
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select v.id || substr(s.id, length('varrow_landing') + 1), v.id, s.name, s.kind, s.npc, s.area, s.x, s.y, s.blurb, s.sort, s.station
  from public.city_spots s cross join tv_sl_home v where s.city = 'varrow_landing' and v.size = 'city' and s.kind <> 'embassy'   -- no caravan gets here
on conflict (id) do nothing;
insert into public.sea_ports (city, region) select v.id, v.region from tv_sl_home v where v.size = 'city' on conflict (city) do update set region = excluded.region;
select pg_temp.patch('public.grocer_tier(text)', $a$when 'ribharbour' then 15$a$, $b$when 'ribharbour' then 15 when 'wickhaven' then 15$b$);

-- What can be dug, cut and picked: the materials of item level 80.
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier, water, site)
select 'g_' || g.kind || '_' || l.id, g.name, g.description, l.lvl, 60, 6000 + row_number() over (order by l.lvl, l.id, g.kind), false, l.id, g.kind, 17, case when g.kind = 'water' then g.water end, 'wild'
  from tv_sl_land l join tv_sl_dig g on g.land = l.id
on conflict (id) do nothing;
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier, water, site)
select 'g_water_' || v.id, v.name || ' Lamp Quay', 'A long quay with a lamp on every bollard. The fishermen put out a small light on the water, and wait to see who comes. Bring a fishing rod.', 1, 60, 5511, false, v.region, 'water', 15, 'sea', 'safe'
  from tv_sl_home v where v.size = 'city'
on conflict (id) do nothing;

insert into public.zone_paths (a, b, seconds)
select x.a, x.b, x.s from (
  select r.entry a, z.id b, case when z.city then 90 when z.trade is not null then 90 else 75 end s
    from tv_sl_land l join public.regions r on r.id = l.id join public.zones z on z.region = l.id and z.id <> r.entry and z.settlement is null
   where (z.gather is not null and coalesce(z.site, '') <> 'safe') or z.trade is not null or z.city
  union all select v.id, 'g_water_' || v.id, 60 from tv_sl_home v where v.size = 'city') x
 where not exists (select 1 from public.zone_paths p where (p.a = x.a and p.b = x.b) or (p.b = x.a and p.a = x.b));

insert into public.region_roads (a, b, seconds, kind, fare)
select t.a, t.b, t.seconds, 'road', 0 from tv_sl_road t
 where not exists (select 1 from public.region_roads r where (r.a = t.a and r.b = t.b) or (r.a = t.b and r.b = t.a));

-- Where a boat can be pulled up.
update public.sea_waters w set shore = (select array_agg(distinct x order by x) from unnest(w.shore || t.shore) x), kind = greatest(w.kind, 3), level = greatest(w.level, 70)
  from tv_sl_water t where t.id = w.id and (not t.shore <@ w.shore or w.kind < 3 or w.level < 70);

select pg_temp.patch('public.road_bandit(uuid)', $a$and m.zone_id not like 'wp\_%'$a$, $b$and m.zone_id not like 'wp\_%' and m.zone_id not like 'sp\_%'$b$);

-- The hoards under the dungeons kept the materials of item level 80 until there was a land for them. Those of item level 90 stay under the seventh floor until Worldsend opens.
select pg_temp.patch('public.deep_hoard(uuid, integer, integer)', $a$when p_floor >= 7 then 18 when p_floor >= 4 then 17 else 15 end;$a$, $b$when p_floor >= 7 then 18 else 15 end;$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 4. What is found
-- ---------------------------------------------------------------------------------------------------------------
-- Named pieces of item level 80: one for each kind of giant, one for each part of the coast, and what She Who Ate the Sun keeps.
do $$
declare r record; t public.item_templates; base public.item_templates;
begin
  for r in select * from tv_sl_item u where not exists (select 1 from public.item_templates i where i.id = u.id) order by id loop
    base := null;
    select it.* into base from public.item_templates it
     where it.min_level = 80 and it.base_id is null and it.slot = r.slot and coalesce(it.wtype, it.armor_type, '') = r.typ and it.id ~ '^(shop|craft)_'
     order by it.id ~ '^shop_(heavy|medium|light|robe)_' desc, it.id !~ '^shop_spiked_' desc, it.rarity = 'trash' desc, it.id limit 1;
    if base.id is null then raise exception 'sunless: no plain piece for % (% %)', r.id, r.slot, r.typ; end if;
    t := jsonb_populate_record(base, jsonb_build_object('id', r.id, 'name', r.name, 'rarity', r.rarity, 'min_level', 80, 'flavor', r.flavor, 'str', 0, 'dex', 0, 'agi', 0, 'intellect', 0, 'spirit', 0, 'vit', 0, 'resolve', 0, 'value', 1, 'made_value', 0)
      || (select coalesce(jsonb_object_agg(key, value::int), '{}'::jsonb) from jsonb_each_text(r.seed)));
    insert into public.item_templates select t.* on conflict (id) do nothing;
    perform public.named_item_fit(r.id);
    update public.item_templates set value = greatest(1, round(value * 0.7)) where id = r.id;
  end loop;
end $$;
insert into public.monster_loot (monster_id, item_id, chance)
select m.id, i.id, case m.kind when 'boss' then null when 'normal' then 0.03 else 0.02 end
  from tv_sl_mon m join tv_sl_item i on (m.kind <> 'boss' and i.kind = m.name) or (m.kind = 'boss' and i.kind = m.part)
on conflict (monster_id, item_id) do nothing;
-- A lord may also leave a plain piece of the tier; every place hides one of its part of the coast.
insert into public.monster_loot (monster_id, item_id, chance)
select m.id, i.id, null from tv_sl_mon m join public.item_templates i on i.min_level = 80 and i.base_id is null and i.id like 'shop\_%' and abs(hashtext(m.id || i.id)) % 12 = 0
 where m.kind = 'boss' and m.part <> 'sun'
on conflict (monster_id, item_id) do nothing;
insert into public.zone_loot (zone_id, item_id, chance)
select l.place, i.id, 0.006 from tv_sl_land l join tv_sl_item i on i.kind = l.part
on conflict (zone_id, item_id) do nothing;
insert into public.zone_loot (zone_id, item_id, chance)
select l.place, i.id, 0.012 from tv_sl_land l join public.item_templates i on i.min_level = 80 and i.base_id is null and i.id like 'shop\_%' and abs(hashtext(l.place || i.id)) % 10 = 0
on conflict (zone_id, item_id) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Work for a party: the board of Wickhaven
-- ---------------------------------------------------------------------------------------------------------------
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, land)
select 'land_' || r.id, 'board', 'Bounty: ' || r.name,
       'Every beast that is put down in ' || r.name || ' is one more night that a lamp stays lit. Five will do. Go together, and bring a light that somebody can stand over.',
       70, 'land', r.id, 5, 74, public.quest_gold('land', 5, 74, false) * 3, public.quest_xp('land', 15, 70, false), true, 100 + r.min_level, r.id
  from public.regions r join tv_sl_land l on l.id = r.id
on conflict (id) do nothing;
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, land)
select 'wanted_' || b.id, 'board', 'Wanted: ' || b.name, format('%s sits in the dark of %s. Bring a party, and bring somebody who can heal. Wickhaven pays for the proof, and asks you to describe it slowly.', b.name, l.name),
       70, 'kill', b.id, 1, b.level, public.quest_gold('kill', 1, 74, true) * 2, public.quest_xp('kill', 1, 70, true), true, 200 + b.level, l.id
  from tv_sl_land l join public.monsters b on b.id = l.boss
on conflict (id) do nothing;
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, land) values
  ('lamps_sunless', 'board', 'Keep the lamps burning', 'The lamplighters of Wickhaven are nine people, and there are ninety-four lamps. Take wood with you wherever you go on the coast, and feed whatever lamp you pass. Sixty logs are six hours of day for somebody.',
   70, 'do', 'lamp', 60, 70, public.quest_gold('land', 5, 74, false) * 2, public.quest_xp('land', 10, 70, false), true, 90, 'sl_wicks_end')
on conflict (id) do nothing;
-- The boards of the far lands: a wall of five hundred notices would only ever show the nearest. They hang out others every day, half of them for a land and half for its lord.
select pg_temp.patch('public.board_posts(integer, text, text)', $a$  return coalesce((select array_agg(o.id) from ($a$, $b$  if hr.continent in ('whalefall', 'sunless', 'worldsend') then
    return coalesce((select array_agg(o.id order by o.id) from (
      select q.id, row_number() over (partition by q.kind order by md5(q.id || (now() at time zone public.clime_tz())::date)) k
        from public.quests q join public.regions ql on ql.id = q.land and ql.continent = hr.continent
       where q.npc = 'board' and q.min_level <= p_level + 2) o where o.k <= 12), '{}');
  end if;
  return coalesce((select array_agg(o.id) from ($b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 6. The Frigate
-- ---------------------------------------------------------------------------------------------------------------
update public.ship_hulls set open = true where id = 'frigate' and not open;

-- ---------------------------------------------------------------------------------------------------------------
-- 7. Whalefall: eleven lords of level 80 were as strong as the Undying Heart, and had its pieces.
-- ---------------------------------------------------------------------------------------------------------------
update public.monsters m set hp = round(m.hp * 0.7)::int, phase2 = m.phase2 || '{"hp": 0.6}'
 where m.zone_id like 'wp\_%' and m.kind = 'boss' and m.level = 80 and m.zone_id <> 'wp_heart' and (m.phase2 ->> 'hp')::numeric = 0.8;
delete from public.monster_loot l using public.monsters m, public.item_templates i
 where m.id = l.monster_id and i.id = l.item_id and m.zone_id like 'wp\_%' and m.level = 80 and m.zone_id <> 'wp_heart' and i.id like 'wf\_%' and i.rarity = 'legendary';
insert into public.monster_loot (monster_id, item_id, chance)
select m.id, l.item_id, null from public.monsters m join public.zone_loot l on l.zone_id = m.zone_id
 where m.zone_id like 'wp\_%' and m.kind = 'boss' and m.level = 80 and m.zone_id <> 'wp_heart'
on conflict (monster_id, item_id) do nothing;

-- @placegen

select public.gloom_rebuild();
select public.war_refresh_lands();
select public.tr_content_sync();

-- What only the server may call.
do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace
     and p.proname in ('sunless', 'sun_phase', 'sun_night', 'hero_night', 'lamp_dark', 'lamp_json', 'dark_tries', 'giant_light', 'gi_flame', 'gi_keeps') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;
